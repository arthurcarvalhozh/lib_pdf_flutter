import 'package:flutter/widgets.dart';

/// Obriga [element] a refazer os filhos, mesmo com o widget dele igual.
///
/// Reconstruir quem está acima não basta se o widget foi criado fora de um
/// `build` (um campo `late final`, o argumento do `runApp`): é a mesma
/// instância, e o Flutter não desce por ela. O elemento recebe um widget que
/// se passa pelo dele e, em seguida, o dele de volta.
void refreshChildren(Element element) {
  final widget = element.widget;
  final Widget copy;
  if (element is MultiChildRenderObjectElement && widget is MultiChildRenderObjectWidget) {
    copy = _MultiChildCopy(widget);
  } else if (element is SingleChildRenderObjectElement && widget is SingleChildRenderObjectWidget) {
    copy = _SingleChildCopy(widget);
  } else {
    return; // Os outros refazem os filhos ao reconstruir.
  }
  element
    ..update(copy)
    ..update(widget)
    // O Flutter confere, no fim do quadro, que quem perdeu um filho com
    // GlobalKey foi reconstruído.
    ..markNeedsBuild();
}

class _MultiChildCopy extends MultiChildRenderObjectWidget {
  _MultiChildCopy(this.source) : super(key: source.key, children: source.children);

  final MultiChildRenderObjectWidget source;

  @override
  Type get runtimeType => source.runtimeType;

  @override
  RenderObject createRenderObject(BuildContext context) => source.createRenderObject(context);
}

class _SingleChildCopy extends SingleChildRenderObjectWidget {
  _SingleChildCopy(this.source) : super(key: source.key, child: source.child);

  final SingleChildRenderObjectWidget source;

  @override
  Type get runtimeType => source.runtimeType;

  @override
  RenderObject createRenderObject(BuildContext context) => source.createRenderObject(context);
}
