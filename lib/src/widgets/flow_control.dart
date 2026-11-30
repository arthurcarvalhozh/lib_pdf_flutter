import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Mantém o filho inteiro na mesma página, se ele couber numa página. Se não
/// couber, quebra como se o [KeepTogether] não existisse.
///
/// Na tela, não muda nada: é só uma marcação lida pela paginação.
class KeepTogether extends SingleChildRenderObjectWidget {
  const KeepTogether({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => RenderKeepTogether();
}

/// Render object do [KeepTogether].
class RenderKeepTogether extends RenderProxyBox {}

/// Não deixa a página quebrar entre o filho e o começo do que vem depois dele
/// na mesma `Column`.
///
/// Os títulos já são mantidos com o conteúdo seguinte sem marcação nenhuma
/// (`MultiPage.keepTitles`); isto serve para o que a lib não reconhece como
/// título.
///
/// Na tela, não muda nada.
class KeepWithNext extends SingleChildRenderObjectWidget {
  const KeepWithNext({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => RenderKeepWithNext();
}

/// Render object do [KeepWithNext].
class RenderKeepWithNext extends RenderProxyBox {}

/// Começa uma página nova. Na tela, não ocupa espaço.
///
/// No topo de uma página ou no fim do conteúdo, não faz nada: não gera página
/// em branco.
class PageBreak extends LeafRenderObjectWidget {
  const PageBreak({super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => RenderPageBreak();
}

/// Render object do [PageBreak].
class RenderPageBreak extends RenderBox {
  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.smallest;
}

/// Repete o filho no topo de cada página seguinte em que o conteúdo continua.
///
/// Numa `Table`, marca a linha inteira como cabeçalho; basta marcar uma célula
/// dela:
///
/// ```dart
/// Table(children: [
///   TableRow(children: [RepeatOnEachPage(child: Text('Parâmetro')), Text('Valor')]),
///   for (final p in parametros) TableRow(children: [Text(p.nome), Text(p.valor)]),
/// ])
/// ```
///
/// Numa `Column`, repete o filho enquanto a `Column` continuar, ou até o
/// próximo [RepeatOnEachPage] dela.
///
/// Na tela, não muda nada.
class RepeatOnEachPage extends SingleChildRenderObjectWidget {
  const RepeatOnEachPage({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => RenderRepeatOnEachPage();
}

/// Render object do [RepeatOnEachPage].
class RenderRepeatOnEachPage extends RenderProxyBox {}
