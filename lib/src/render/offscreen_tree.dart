import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import 'async_content.dart';

/// Uma árvore de widgets montada e medida fora da tela.
///
/// A lib cria a própria `RenderView`, `PipelineOwner` e `BuildOwner`, como o
/// Flutter faz para uma janela, mas nada é desenhado em pixels: depois do
/// layout, a árvore é pintada pelo `PdfPaintingContext`.
class OffscreenTree {
  OffscreenTree._(this.root, this._view, this._pipelineOwner, this._buildOwner, this._focusManager, this._element);

  static const _imageDensity = 3.0;

  /// Raiz do conteúdo, já medida.
  final RenderRepaintBoundary root;
  final RenderView _view;
  final PipelineOwner _pipelineOwner;
  final BuildOwner _buildOwner;
  final FocusManager _focusManager;
  final RenderObjectToWidgetElement<RenderBox> _element;

  /// Monta [widget] com largura fixa [width] e altura livre, ou fixa em
  /// [height].
  ///
  /// [mediaSize] é o tamanho que os widgets veem em `MediaQuery` (a página).
  ///
  /// Só volta depois que [content] carregou as imagens e os desenhos.
  static Future<OffscreenTree> mount(
    Widget widget, {
    required double width,
    required Size mediaSize,
    required PdfAsyncContent content,
    double? height,
  }) async {
    content.needsRemount = false;
    final tree = await _mount(widget, width: width, height: height, mediaSize: mediaSize, content: content);
    if (!content.needsRemount) return tree;
    // A árvore antiga só sai depois: ela mantém vivo o que já carregou.
    final again = await _mount(widget, width: width, height: height, mediaSize: mediaSize, content: content);
    tree.dispose();
    return again;
  }

  static Future<OffscreenTree> _mount(
    Widget widget, {
    required double width,
    required double? height,
    required Size mediaSize,
    required PdfAsyncContent content,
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
    final focusManager = FocusManager();
    final buildOwner = BuildOwner(focusManager: focusManager);
    final wrapped = MediaQuery(
      // A densidade escolhe a variante das imagens (2.0x, 3.0x): no papel,
      // a de maior resolução.
      data: MediaQueryData(size: mediaSize, devicePixelRatio: _imageDensity),
      child: Directionality(textDirection: TextDirection.ltr, child: widget),
    );
    final element = RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
      child: wrapped,
    ).attachToRenderTree(buildOwner);
    final tree = OffscreenTree._(boundary, renderView, pipelineOwner, buildOwner, focusManager, element);
    tree._pump();
    await content.settle(element, tree._pump);
    pipelineOwner.flushCompositingBits();
    return tree;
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
    _runLayoutCallbacks(root);
    _buildOwner.buildScope(_element);
    _buildOwner.finalizeTree();
    _pipelineOwner.flushLayout();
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
    _buildOwner.finalizeTree();
    _focusManager.dispose();
  }
}
