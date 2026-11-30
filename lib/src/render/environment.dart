import 'package:flutter/cupertino.dart' show DefaultCupertinoLocalizations;
import 'package:flutter/material.dart';

import 'scroll_expansion.dart';

/// O que os widgets do documento encontram acima deles: o tema, os textos
/// traduzidos e o resto que, na tela, vem do `MaterialApp` e do `Scaffold`.
class PdfEnvironment {
  PdfEnvironment({this.theme, this.textStyle, this.fallbackFamily, this.builder, BuildContext? context})
    : assert(
        context == null || context.mounted,
        'O context do PdfDocument já foi desmontado: gere o PDF antes de sair da tela.',
      ),
      _inherits = context != null,
      _themes = context == null ? null : InheritedTheme.capture(from: context, to: null),
      _localizations = context == null ? null : _localizationsOf(context);

  final ThemeData? theme;
  final TextStyle? textStyle;

  /// Família do texto quando nem o tema nem o estilo dizem.
  final String? fallbackFamily;

  final TransitionBuilder? builder;

  final bool _inherits;
  final CapturedThemes? _themes;
  final InheritedWidget? _localizations;

  /// Estilo do texto do documento. Conhecido depois da primeira montagem.
  TextStyle style = const TextStyle();

  /// O tema veio do app, e é escuro.
  bool inheritedDarkTheme = false;

  /// Quantos pixels por ponto os widgets veem: escolhe a variante das imagens
  /// (2.0x, 3.0x). No papel, a de maior resolução.
  static const _imageDensity = 3.0;

  /// Os textos traduzidos que valem em [context]. A classe é privada do
  /// Flutter: é o último `InheritedWidget` antes do `Localizations`, de baixo
  /// para cima.
  static InheritedWidget? _localizationsOf(BuildContext context) {
    InheritedWidget? last;
    InheritedWidget? found;
    context.visitAncestorElements((ancestor) {
      switch (ancestor.widget) {
        case final InheritedWidget widget:
          last = widget;
        case Localizations():
          found = last;
          return false;
      }
      return true;
    });
    return found;
  }

  /// Põe [child] no ambiente do documento. [mediaSize] é o tamanho que os
  /// widgets veem em `MediaQuery` (a página).
  Widget wrap(Widget child, Size mediaSize) {
    // De dentro para fora.
    var tree = child;
    tree = Builder(
      builder: (context) {
        style = _resolveStyle(context);
        return DefaultTextStyle(style: style, child: child);
      },
    );
    if (builder case final builder?) {
      final inner = tree;
      tree = Builder(builder: (context) => builder(context, inner));
    }
    // Na tela, o Scaffold dá o Material, e o Navigator, o Overlay: sem eles,
    // TextField, ListTile, InkWell, Tooltip e outros não funcionam.
    tree = Material(type: MaterialType.transparency, child: tree);
    tree = Overlay.wrap(clipBehavior: Clip.none, child: tree);
    if (theme case final theme?) {
      tree = Theme(data: theme, child: tree);
    } else if (!_inherits) {
      final family = textStyle?.fontFamily ?? fallbackFamily;
      tree = Theme(
        data: ThemeData(
          fontFamily: family,
          fontFamilyFallback: textStyle?.fontFamilyFallback,
          // Como o texto: sem tema, preto (o do Material é 87 % preto).
          iconTheme: const IconThemeData(color: Color(0xFF000000)),
        ),
        child: tree,
      );
    } else {
      final inner = tree;
      tree = Builder(
        builder: (context) {
          inheritedDarkTheme = Theme.of(context).brightness == Brightness.dark;
          return inner;
        },
      );
    }
    tree = _themes?.wrap(tree) ?? tree;
    // Nada recebe foco: um campo com autofocus abriria o teclado.
    tree = ExcludeFocus(child: tree);
    tree = PrimaryScrollController.none(child: tree);
    tree = ScrollConfiguration(behavior: PdfScrollBehavior(mediaSize.height), child: tree);
    // As animações não andam: só há um quadro.
    tree = TickerMode(enabled: false, child: tree);
    if (_localizations case final localizations?) tree = _InheritedCopy(localizations, child: tree);
    tree = Localizations(
      locale: const Locale('en', 'US'),
      delegates: const [
        DefaultMaterialLocalizations.delegate,
        DefaultCupertinoLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      child: tree,
    );
    return MediaQuery(
      data: MediaQueryData(size: mediaSize, devicePixelRatio: _imageDensity, disableAnimations: true),
      child: tree,
    );
  }

  TextStyle _resolveStyle(BuildContext context) {
    final base = theme != null || _inherits
        ? (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).merge(textStyle)
        : textStyle?.fontFamily != null
        ? textStyle!
        : const TextStyle(fontSize: 10, color: Color(0xFF000000)).merge(textStyle);
    return base.fontFamily == null ? base.copyWith(fontFamily: fallbackFamily) : base;
  }
}

/// O mesmo [InheritedWidget] de outra árvore, para os widgets daqui.
///
/// O original pode ter um `GlobalKey`, que só vale uma vez na árvore do app.
/// Por isso a cópia é outro widget, sem chave, que se passa pelo original: o
/// elemento se registra com o tipo dele e, montado, o mostra a quem procura.
class _InheritedCopy extends InheritedWidget {
  const _InheritedCopy(this.source, {required super.child});

  final InheritedWidget source;

  @override
  Type get runtimeType => source.runtimeType;

  @override
  InheritedElement createElement() => _InheritedCopyElement(this);

  @override
  bool updateShouldNotify(_InheritedCopy oldWidget) => false;
}

class _InheritedCopyElement extends InheritedElement {
  _InheritedCopyElement(_InheritedCopy super.widget);

  bool _mounted = false;

  _InheritedCopy get _copy => super.widget as _InheritedCopy;

  @override
  Widget get widget => _mounted ? _copy.source : super.widget;

  @override
  Widget build() {
    _mounted = true;
    return _copy.child;
  }
}
