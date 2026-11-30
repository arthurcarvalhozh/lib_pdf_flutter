import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Como os widgets com rolagem se comportam no papel: sem barra nem efeito de
/// fim de curso, e, quando a altura é livre, do tamanho do conteúdo todo.
class PdfScrollBehavior extends ScrollBehavior {
  const PdfScrollBehavior(this.pageHeight);

  final double pageHeight;

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      _ExpandedScroll(pageHeight: pageHeight, axis: axisDirectionToAxis(details.direction), child: child);

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const NeverScrollableScrollPhysics();
}

class _ExpandedScroll extends SingleChildRenderObjectWidget {
  const _ExpandedScroll({required this.pageHeight, required this.axis, super.child});

  final double pageHeight;
  final Axis axis;

  @override
  RenderExpandedScroll createRenderObject(BuildContext context) => RenderExpandedScroll(axis, pageHeight);

  @override
  void updateRenderObject(BuildContext context, RenderExpandedScroll renderObject) => renderObject
    ..axis = axis
    ..pageHeight = pageHeight;
}

/// Um widget com rolagem. Na tela, um `ListView` com altura livre é um erro:
/// ele não saberia que pedaço mostrar. No papel não há o que rolar, e ele fica
/// da altura do conteúdo.
class RenderExpandedScroll extends RenderProxyBox {
  RenderExpandedScroll(this._axis, this._pageHeight);

  Axis _axis;
  set axis(Axis value) {
    if (_axis == value) return;
    _axis = value;
    markNeedsLayout();
  }

  double _pageHeight;
  set pageHeight(double value) {
    if (_pageHeight == value) return;
    _pageHeight = value;
    markNeedsLayout();
  }

  /// O conteúdo não tem fim (um `ListView.builder` sem `itemCount`) ou cresce
  /// junto com a altura (um `PageView`): ficou com a altura de uma página.
  bool get isUnbounded => _isUnbounded;
  bool _isUnbounded = false;

  static const _maxHeight = 1e6;

  @override
  void performLayout() {
    final child = this.child;
    _isUnbounded = false;
    final viewport = _axis == Axis.horizontal || constraints.hasBoundedHeight ? null : _viewport(this);
    if (child == null || viewport == null) return super.performLayout();

    // Começa baixo e cresce do quanto faltou mostrar, até nada ficar de fora.
    // Uma lista que monta os itens aos poucos só estima o que falta: por isso
    // mais de uma vez.
    var height = 1.0;
    for (var round = 0; round < 60; round++) {
      _rewind(viewport.offset);
      child.layout(constraints.tighten(height: height), parentUsesSize: true);
      final missing = _extentAfter(viewport.offset);
      if (missing < 0.01) {
        size = child.size;
        return;
      }
      height += missing;
      if (!height.isFinite || height > _maxHeight) break;
    }
    _isUnbounded = true;
    child.layout(constraints.tighten(height: _pageHeight), parentUsesSize: true);
    size = child.size;
  }

  static void _rewind(ViewportOffset offset) {
    if (offset.hasPixels && offset.pixels != 0) offset.correctBy(-offset.pixels);
  }

  static double _extentAfter(ViewportOffset offset) =>
      offset is ScrollPosition && offset.hasContentDimensions ? offset.maxScrollExtent - offset.minScrollExtent : 0;

  /// O viewport deste widget. Os que já ficam do tamanho do conteúdo
  /// (`shrinkWrap`, `SingleChildScrollView`) não contam.
  static RenderViewport? _viewport(RenderObject node) {
    RenderViewport? found;
    void visit(RenderObject child) {
      if (found != null || child is RenderExpandedScroll) return;
      if (child is RenderViewport) {
        found = child;
      } else if (child is! RenderAbstractViewport) {
        child.visitChildren(visit);
      }
    }

    node.visitChildren(visit);
    return found;
  }
}
