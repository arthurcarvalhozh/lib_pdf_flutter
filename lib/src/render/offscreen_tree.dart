import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'async_content.dart';
import 'environment.dart';
import 'errors.dart';
import 'refresh_children.dart';
import 'scroll_expansion.dart';

/// Uma árvore de widgets montada e medida fora da tela.
///
/// A lib cria a própria `RenderView` e `PipelineOwner`, como o Flutter faz para
/// uma janela, mas nada é desenhado em pixels: depois do layout, a árvore é
/// pintada pelo `PdfPaintingContext`.
///
/// O `BuildOwner` é o do app, porque só nele um `GlobalKey` é encontrado, e
/// muitos widgets usam um por dentro (`ListTile`, `Ink`, `TextField`, `Form`).
/// Os elementos daqui têm um escopo de build próprio: os quadros do app não os
/// reconstroem.
class OffscreenTree {
  OffscreenTree._(
    this.root,
    this._view,
    this._pipelineOwner,
    this._buildOwner,
    this._element,
    this._errors,
    this._onScreen,
  );

  /// Raiz do conteúdo, já medida.
  final RenderRepaintBoundary root;
  final RenderView _view;
  final PipelineOwner _pipelineOwner;
  final BuildOwner _buildOwner;
  final RenderObjectToWidgetElement<RenderBox> _element;
  final PdfErrorCollector _errors;
  final Map<GlobalKey, (Element, Element)> _onScreen;

  /// Um widget da tela veio parar aqui: a tela o pega de volta. De quem, na
  /// tela, ele é filho.
  final List<Element> _toRefresh = [];

  /// As árvores que pegaram um widget da tela e ainda não o devolveram. Até lá,
  /// nenhuma outra do documento (a de um rodapé) fecha o quadro: o Flutter
  /// acusaria a falta do widget.
  static final Set<OffscreenTree> _holding = {};

  /// Monta [widget] com largura fixa [width] e altura livre, ou fixa em
  /// [height].
  ///
  /// [mediaSize] é o tamanho que os widgets veem em `MediaQuery` (a página).
  ///
  /// Só volta depois que [content] carregou as imagens e os desenhos. Lança
  /// [PdfBuildException] se o Flutter não conseguir medir o conteúdo.
  static Future<OffscreenTree> mount(
    Widget widget, {
    required double width,
    required Size mediaSize,
    required PdfEnvironment environment,
    required PdfAsyncContent content,
    double? height,
  }) async {
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    final view = dispatcher.implicitView ?? dispatcher.views.first;
    final boundary = RenderRepaintBoundary();
    final constraints = _constraints(width, height);
    final renderView = RenderView(
      view: view,
      child: boundary,
      configuration: ViewConfiguration(logicalConstraints: constraints, physicalConstraints: constraints),
    );
    final pipelineOwner = PipelineOwner()..rootNode = renderView;
    renderView.prepareInitialFrame();
    final buildOwner = WidgetsBinding.instance.buildOwner!;
    final errors = PdfErrorCollector();
    final onScreen = _globalKeysOnScreen();

    RenderObjectToWidgetAdapter<RenderBox> adapter(int generation) => RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
      child: KeyedSubtree(key: ValueKey(generation), child: environment.wrap(widget, mediaSize)),
    );

    final element = errors.guard(() => adapter(0).attachToRenderTree(buildOwner));
    final tree = OffscreenTree._(boundary, renderView, pipelineOwner, buildOwner, element, errors, onScreen);
    try {
      content.needsRemount = false;
      await tree._settle(content);
      if (content.needsRemount) {
        // De novo, com tudo já carregado. A subárvore antiga só sai no fim:
        // ela mantém vivo o que já carregou.
        errors.guard(() => adapter(1).attachToRenderTree(buildOwner, element));
        await tree._settle(content);
      }
      tree._report(content);
      content.reportErrors(errors.errors);
      pipelineOwner.flushCompositingBits();
      return tree;
    } on Object {
      tree.dispose();
      rethrow;
    }
  }

  Future<void> _settle(PdfAsyncContent content) async {
    _pump();
    await content.settle(_element, _pump);
    // O fim de uma animação pode começar outra, ou mostrar algo a carregar.
    for (var round = 0; round < _maxAnimationRounds && _finishAnimations(); round++) {
      _pump();
      await content.settle(_element, _pump);
    }
  }

  /// Uma animação que recomeça sozinha nunca acaba.
  static const _maxAnimationRounds = 20;

  /// Leva ao fim as animações implícitas (`TweenAnimationBuilder`,
  /// `AnimatedContainer`): no papel vale o estado final.
  bool _finishAnimations() {
    var changed = false;
    void visit(Element e) {
      if (e is StatefulElement && e.state is ImplicitlyAnimatedWidgetState) {
        final state = e.state as ImplicitlyAnimatedWidgetState;
        // ignore: invalid_use_of_protected_member
        final controller = state.controller;
        if (controller.isAnimating) {
          controller.value = controller.upperBound;
          changed = true;
        }
      }
      e.visitChildren(visit);
    }

    visit(_element);
    return changed;
  }

  /// Avisa do que a tela mostraria e o papel não: o resto de uma rolagem, e a
  /// animação que ainda não chegou ao fim.
  void _report(PdfAsyncContent content) {
    void reportAnimation(Animation<Object?> animation) {
      if (_isRunning(animation)) content.log.add('animação em andamento pintada no estado inicial');
    }

    void visit(Element e) {
      if (e is StatefulElement && e.state is ScrollableState) {
        final position = (e.state as ScrollableState).position;
        final expanded = _expandedScroll(e);
        if (expanded != null && expanded.isUnbounded) {
          content.log.add('rolagem sem fim (ou um PageView) sem altura definida: saiu com a altura de uma página');
        } else if (position.hasContentDimensions && position.maxScrollExtent - position.minScrollExtent > 0.5) {
          content.log.add('conteúdo com rolagem cortado: só sai a parte visível');
        }
      }
      final widget = e.widget;
      if (widget is AnimatedWidget) {
        final listenable = widget.listenable;
        if (listenable is Animation) reportAnimation(listenable);
      }
      if (e is RenderObjectElement) {
        final node = e.renderObject;
        if (node is RenderAnimatedOpacityMixin) reportAnimation(node.opacity);
      }
      e.visitChildren(visit);
    }

    visit(_element);
  }

  /// O [RenderExpandedScroll] que envolve o conteúdo de um `Scrollable`.
  static RenderExpandedScroll? _expandedScroll(Element scrollable) {
    RenderExpandedScroll? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is RenderObjectElement && e.renderObject is RenderExpandedScroll) {
        found = e.renderObject as RenderExpandedScroll;
      } else if (e is! StatefulElement || e.state is! ScrollableState) {
        e.visitChildren(visit);
      }
    }

    scrollable.visitChildren(visit);
    return found;
  }

  /// Se quem move a animação está andando. O `status` não serve: o de um
  /// `AnimationController` parado no meio do caminho é `forward`.
  static bool _isRunning(Animation<Object?> animation) {
    Animation<Object?>? at = animation;
    while (at != null && at is! AnimationController) {
      at = switch (at) {
        AnimationWithParentMixin(:final Animation<Object?> parent) => parent,
        ReverseAnimation(:final parent) => parent,
        ProxyAnimation(:final parent) => parent,
        _ => null,
      };
    }
    return at is AnimationController && at.isAnimating;
  }

  /// Os widgets com `GlobalKey` que estão na tela, e de quem são filhos.
  static Map<GlobalKey, (Element, Element)> _globalKeysOnScreen() {
    final found = <GlobalKey, (Element, Element)>{};
    void visit(Element parent) {
      parent.visitChildren((e) {
        if (e.widget.key case final GlobalKey key) found[key] = (e, parent);
        visit(e);
      });
    }

    if (WidgetsBinding.instance.rootElement case final root?) visit(root);
    return found;
  }

  /// Um widget com `GlobalKey` só pode estar num lugar: usado no PDF, o Flutter
  /// o tira da tela.
  void _checkGlobalKeys() {
    if (_onScreen.isEmpty) return;
    final stolen = <GlobalKey>[];
    void visit(Element e) {
      if (e.widget.key case final GlobalKey key when identical(_onScreen[key]?.$1, e)) stolen.add(key);
      e.visitChildren(visit);
    }

    _element.visitChildren(visit);
    if (stolen.isEmpty) return;
    // Devolve à tela: quem montou o widget lá precisa reconstruir, e pode ser
    // qualquer um dos que estão acima dele.
    for (final key in stolen) {
      final parent = _onScreen[key]!.$2;
      if (!parent.mounted) continue;
      parent.markNeedsBuild();
      parent.visitAncestorElements((e) {
        if (e is ComponentElement) e.markNeedsBuild();
        return true;
      });
      _toRefresh.add(parent);
      _holding.add(this);
    }
    throw PdfBuildException(
      'um widget do PDF usa o mesmo GlobalKey de um widget que está na tela (${stolen.first}). '
      'Crie o widget do PDF sem key, ou com outra.',
    );
  }

  static BoxConstraints _constraints(double width, double? height) =>
      BoxConstraints(minWidth: width, maxWidth: width, minHeight: height ?? 0, maxHeight: height ?? double.infinity);

  /// Mede de novo com a altura fixa em [height]. Devolve falso se já era a
  /// altura da árvore.
  bool resize({required double height}) {
    if ((root.size.height - height).abs() < 0.01) return false;
    final constraints = _constraints(root.size.width, height);
    _view.configuration = ViewConfiguration(logicalConstraints: constraints, physicalConstraints: constraints);
    _pump();
    _pipelineOwner.flushCompositingBits();
    return true;
  }

  /// Os render objects dos `ColoredBox` visíveis. A classe deles é privada,
  /// e só o widget diz o que são.
  Set<RenderObject> get coloredBoxes {
    final found = Set<RenderObject>.identity();
    void visit(Element e) {
      final widget = e.widget;
      if (widget is ColoredBox && widget.color.a > 0) found.add(e.renderObject!);
      e.visitChildElements(visit);
    }

    visit(_element);
    return found;
  }

  void _pump() {
    _errors.guard(() {
      _runLayoutCallbacks(root);
      _buildOwner.buildScope(_element);
      // Antes do `finalizeTree`, que acusaria a chave repetida.
      _checkGlobalKeys();
      _buildOwner.finalizeTree();
      _pipelineOwner.flushLayout();
      _checkGlobalKeys();
    });
    final broken = _errors.errors.where(PdfErrorCollector.brokeLayout).firstOrNull;
    if (broken == null) return;
    final summary = PdfErrorCollector.summary(broken);
    throw PdfBuildException(
      summary.contains('non-zero flex')
          ? 'um Expanded, Flexible ou Spacer vertical está onde a altura é livre, como os filhos de um MultiPage. '
                'Tire-o dali, ou dê uma altura ao Column (num SizedBox ou num SinglePage). Erro do Flutter: $summary'
          : 'o Flutter não conseguiu medir o conteúdo: $summary',
      broken,
    );
  }

  /// Um `setState` abaixo de um `LayoutBuilder` só vale quando ele refaz o
  /// layout, e o Flutter adia isso para o próximo quadro da tela. Fora da tela
  /// não há quadro: pede o callback aqui (sem mudança, ele não reconstrói
  /// nada).
  static void _runLayoutCallbacks(RenderObject root) {
    void visit(RenderObject child) {
      if (child is RenderObjectWithLayoutCallbackMixin) child.scheduleLayoutCallback();
      child.visitChildren(visit);
    }

    root.visitChildren(visit);
  }

  /// Desmonta a árvore, descartando States, controllers e tickers.
  void dispose() {
    final scheduler = SchedulerBinding.instance;
    if (scheduler.transientCallbackCount == 0) {
      _unmount();
      return;
    }
    // Se o sistema avisou troca de fontes durante a geração (um app que
    // carrega fontes com FontLoader, por exemplo), cada texto agendou um
    // callback para o próximo frame e não pode ser desmontado antes dele
    // rodar: o Flutter acusa o callback órfão. Os callbacks de frame rodam
    // antes dos pós-frame, então desmontar no pós-frame é seguro.
    scheduler.addPostFrameCallback((_) => _unmount(), debugLabel: 'lib_pdf.OffscreenTree.dispose');
    scheduler.ensureVisualUpdate();
  }

  void _unmount() {
    RenderObjectToWidgetAdapter<RenderBox>(container: root).attachToRenderTree(_buildOwner, _element);
    _buildOwner.buildScope(_element);
    if (_toRefresh.isNotEmpty) {
      _holding.remove(this);
      // A tela pega de volta o que é dela, e o próximo quadro descarta o resto.
      _buildOwner.buildScope(WidgetsBinding.instance.rootElement!, () {
        for (final parent in _toRefresh) {
          if (parent.mounted) refreshChildren(parent);
        }
      });
    } else if (_holding.isEmpty) {
      _buildOwner.finalizeTree();
    }
  }
}
