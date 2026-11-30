// Gráficos da lib (etapa 9): a escala, as séries e o que sai no PDF.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';
import 'package:lib_pdf/src/charts/graph_axis.dart' show GraphScale;
import 'package:lib_pdf/src/charts/line_graph.dart' show RenderLineGraph;
import 'package:lib_pdf/src/charts/line_series.dart' show SeriesTrace;

import 'support/build.dart';
import 'support/pdf_inspector.dart';
import 'support/pdf_words.dart';
import 'support/test_fonts.dart';

GraphScale scale(GraphAxis axis, double? min, double? max, {double headroom = 0}) =>
    GraphScale.resolve(axis, min, max, headroom: headroom);

SeriesTrace trace(LineSeries series, {double resolution = 0}) => SeriesTrace(series, (p) => p, resolution: resolution);

/// Onde o gráfico ficou na tela, e os números dos eixos que aparecem.
(RenderLineGraph, List<String>) shown(WidgetTester tester) {
  final graph = tester.renderObject<RenderLineGraph>(
    find.byWidgetPredicate((w) => w.runtimeType.toString() == '_LineGraphBody'),
  );
  final texts = <String>[];
  void walk(RenderObject node) {
    if (node is RenderParagraph) {
      // O que não coube tem a transformação zerada.
      if (node.getTransformTo(graph).storage[0] != 0) texts.add(node.text.toPlainText());
    } else {
      node.visitChildren(walk);
    }
  }

  graph.visitChildren(walk);
  return (graph, texts);
}

Future<void> pumpGraph(WidgetTester tester, Widget graph, {Size size = const Size(300, 180)}) => tester.pumpWidget(
  Directionality(
    textDirection: TextDirection.ltr,
    child: DefaultTextStyle(
      style: const TextStyle(fontFamily: 'Montserrat', fontSize: 10, color: Color(0xFF000000)),
      child: Center(
        child: SizedBox.fromSize(size: size, child: graph),
      ),
    ),
  ),
);

/// O que [widget] pinta na tela: a cor de cada ponto, um pixel por ponto.
Future<Color Function(double x, double y)> pixels(
  WidgetTester tester,
  Widget widget, {
  Size size = const Size(300, 180),
}) async {
  await pumpGraph(tester, RepaintBoundary(child: widget), size: size);
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byType(RepaintBoundary).first);
  final Uint8List bytes = (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    return data!.buffer.asUint8List();
  }))!;
  return (double x, double y) {
    final i = (y.floor() * size.width.toInt() + x.floor()) * 4;
    return Color.fromARGB(bytes[i + 3], bytes[i], bytes[i + 1], bytes[i + 2]);
  };
}

/// Operadores de curva, reta e início de caminho do conteúdo.
int ops(PdfInspector pdf, String op) => RegExp('(^| )$op\$', multiLine: true).allMatches(pdf.allContents).length;

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  group('escala', () {
    test('min e max dados se dividem em partes iguais', () {
      final s = scale(const GraphAxis(min: 0, max: 85, decimals: 2), 40, 60);
      expect(s.ticks, [0, 21.25, 42.5, 63.75, 85]);
      expect(s.labels, ['0.00', '21.25', '42.50', '63.75', '85.00']);
    });

    test('o intervalo dado manda', () {
      expect(scale(const GraphAxis(min: 0, max: 30, interval: 5), 4, 21).labels, [
        for (var i = 0; i <= 30; i += 5) '$i',
      ]);
    });

    test('um intervalo que não fecha no máximo para antes dele', () {
      final s = scale(const GraphAxis(min: 0, max: 10, interval: 4), 0, 1);
      expect(s.ticks, [0, 4, 8]);
      expect(s.max, 10);
    });

    test('sem nada, os limites são redondos e começam em zero', () {
      expect(scale(const GraphAxis(), 3, 57).ticks, [0, 20, 40, 60]);
      expect(scale(const GraphAxis(), 0, 0.9).labels, ['0.00', '0.25', '0.50', '0.75', '1.00']);
      expect(scale(const GraphAxis(), 0, 2800).ticks, [0, 1000, 2000, 3000]);
    });

    test('valores negativos entram', () {
      final s = scale(const GraphAxis(), -12, 7);
      expect(s.ticks, [-15, -10, -5, 0, 5, 10]);
      expect(s.labels.first, '-15');
    });

    test('um valor fora dos limites alarga o eixo', () {
      final s = scale(const GraphAxis(min: 0, max: 30, interval: 5), -3, 33);
      expect((s.min, s.max), (-5, 35));
      expect(s.ticks.length, 9);
    });

    test('com expand: false, não', () {
      final s = scale(const GraphAxis(min: 0, max: 30, interval: 5, expand: false), -3, 33);
      expect((s.min, s.max), (0, 30));
    });

    test('tudo zero vai de 0 a 1', () {
      expect(scale(const GraphAxis(decimals: 2), 0, 0).labels, ['0.00', '0.25', '0.50', '0.75', '1.00']);
    });

    test('tudo igual, sem nenhum valor e limites iguais não quebram', () {
      for (final s in [
        scale(const GraphAxis(), 40, 40),
        scale(const GraphAxis(), -40, -40),
        scale(const GraphAxis(), null, null),
        scale(const GraphAxis(min: 5, max: 5), 5, 5),
        scale(const GraphAxis(min: 5), null, null),
        scale(const GraphAxis(max: -3), null, null),
      ]) {
        expect(s.max, greaterThan(s.min), reason: '${s.ticks}');
        expect(s.ticks.length, inInclusiveRange(2, 12), reason: '${s.ticks}');
        expect(s.ticks.every((t) => t.isFinite), isTrue);
      }
    });

    test('um intervalo pequeno demais é trocado', () {
      expect(scale(const GraphAxis(min: 0, max: 1000, interval: 1), 0, 900).ticks, [0, 250, 500, 750, 1000]);
      expect(scale(const GraphAxis(min: 0, max: 10, interval: 0), 0, 9).ticks.length, 5);
    });

    test('as casas decimais são as que o intervalo precisa', () {
      expect(scale(const GraphAxis(min: 0, max: 2, interval: 0.5), 0, 1).labels.last, '2.0');
      expect(scale(const GraphAxis(min: 0.25, max: 3.25, interval: 1), 1, 2).labels.first, '0.25');
      expect(scale(const GraphAxis(min: 0, max: 1, interval: 0.1), 0, 1).labels[3], '0.3');
    });

    test('o zero não leva sinal', () {
      expect(scale(const GraphAxis(min: -1, max: 1, interval: 0.1), 0, 0).labels[10], '0.0');
      expect(scale(const GraphAxis(min: -0.004, max: 4, decimals: 2), 0, 0).labels.first, '0.00');
      expect(scale(const GraphAxis(min: -1, max: 1, interval: 0.5), 0, 0).labels.first, '-1.0');
    });

    test('format escreve o número', () {
      final axis = GraphAxis(min: 0, max: 10, interval: 5, format: (v) => '${v.toInt()}%');
      expect(scale(axis, 0, 1).labels, ['0%', '5%', '10%']);
    });

    test('showLabels: false tira os números', () {
      expect(scale(const GraphAxis(showLabels: false), 0, 1).labels, isEmpty);
    });

    test('a folga é em intervalos, e a do eixo vence a do estilo', () {
      expect(scale(const GraphAxis(min: 0, max: 30, interval: 5), 0, 1, headroom: 0.4).top, 32);
      expect(scale(const GraphAxis(min: 0, max: 30, interval: 5, headroom: 1), 0, 1, headroom: 0.4).top, 35);
    });

    test('a folga fica acima da última marca, e o zero na base', () {
      final s = scale(const GraphAxis(min: 10, max: 30, interval: 5), 12, 20, headroom: 1);
      expect((s.fraction(10), s.fraction(30), s.fraction(35)), (0, 0.8, 1));
    });

    test('a última marca do eixo secundário fica na altura da do principal', () {
      final left = scale(const GraphAxis(min: 0, max: 30, interval: 5), 0, 1, headroom: 0.35);
      final right = GraphScale.resolve(
        const GraphAxis(min: 0, max: 3, interval: 1),
        0,
        1,
        headroom: 0.35,
        alignTo: left,
      );
      expect(right.fraction(3), closeTo(left.fraction(30), 1e-9));
    });

    test('limites ao acaso: todo valor cabe e as marcas são crescentes', () {
      final random = math.Random(9);
      for (var i = 0; i < 2000; i++) {
        double value() => (random.nextDouble() - 0.4) * math.pow(10, random.nextInt(9) - 3);
        final a = value(), b = value();
        final low = math.min(a, b), high = math.max(a, b);
        double? maybe() => random.nextBool() ? value() : null;
        final axis = GraphAxis(
          min: maybe(),
          max: maybe(),
          interval: random.nextBool() ? random.nextDouble() * 10 : null,
        );
        final s = scale(axis, low, high, headroom: random.nextDouble());
        final reason = 'dados $low..$high, eixo ${axis.min}..${axis.max} de ${axis.interval}: ${s.ticks}';
        final slack = (s.max - s.min) * 1e-6;
        expect(s.min, lessThanOrEqualTo(low + slack), reason: reason);
        expect(s.max, greaterThanOrEqualTo(high - slack), reason: reason);
        expect(s.top, greaterThanOrEqualTo(s.max), reason: reason);
        expect(s.ticks.length, inInclusiveRange(1, 102), reason: reason);
        expect(s.ticks.last, lessThanOrEqualTo(s.max + slack), reason: reason);
        expect(s.labels.length, s.ticks.length);
      }
    });
  });

  group('série', () {
    test('mínimo, máximo, média e último ignoram as falhas', () {
      final s = LineSeries([double.nan, 2, 8, double.nan, 5, double.infinity]);
      expect((s.min, s.max, s.average, s.last), (2, 8, 5, 5));
    });

    test('sem nenhum valor, são nulos', () {
      final s = LineSeries([double.nan]);
      expect((s.min, s.max, s.average, s.last), (null, null, null, null));
    });

    test('a falha interrompe a linha, e um ponto entre duas fica isolado', () {
      final t = trace(LineSeries([1, 2, double.nan, 3, double.nan, 4, 5]));
      expect(t.runs.map((r) => r.length), [2, 1, 2]);
      expect(t.isolated, [const Offset(3, 3)]);
      expect(t.line().segments.where((s) => s.$1 == 'm').length, 2);
      expect(t.last, const Offset(6, 5));
    });

    test('a curva passa por todos os pontos, com a inclinação dos vizinhos', () {
      final t = trace(LineSeries([0, 10, 0]));
      expect([for (final s in t.line().segments) s.$1], ['m', 'c', 'c']);
      // Na ponta, a direção é a da reta; no meio, a do anterior ao seguinte.
      expect(t.line().segments[1].$2, [0, 0, 1 - 2 * 0.15, 10, 1, 10].map(closeToNumber).toList());
      expect(t.line().segments[2].$2, [1.3, 10, 2 - 0.15, 1.5, 2, 0].map(closeToNumber).toList());
    });

    test('curved: false liga com retas', () {
      expect(
        [
          for (final s in trace(LineSeries([0, 10, 0], curved: false)).line().segments) s.$1,
        ],
        ['m', 'l', 'l'],
      );
    });

    test('a área fecha na base, e a de um ponto só não existe', () {
      final area = trace(LineSeries([3, 4, 5, double.nan, 7], curved: false)).area(9);
      expect([for (final s in area.segments) s.$1], ['m', 'l', 'l', 'l', 'l', 'h']);
      expect(area.segments.first.$2, [0, 9]);
      expect(area.segments[4].$2, [2, 9]);
    });

    test('poucos pontos vão todos', () {
      final points = [for (var i = 0; i < 1000; i++) Offset(i.toDouble(), 0)];
      expect(SeriesTrace.reduce(points, 3.9), same(points));
      expect(SeriesTrace.reduce(points, 10), isNot(same(points)));
    });

    test('a redução guarda o primeiro, o último e os picos de cada coluna', () {
      final random = math.Random(3);
      final points = [for (var i = 0; i < 50000; i++) Offset(i / 1000, random.nextDouble())];
      points[12345] = Offset(points[12345].dx, 99);
      points[12346] = Offset(points[12346].dx, -99);
      final reduced = SeriesTrace.reduce(points, 0.1);
      expect(reduced.length, lessThanOrEqualTo(501 * 4));
      expect(reduced, containsAllInOrder([points[12345], points[12346]]));
      expect((reduced.first, reduced.last), (points.first, points.last));
      int column(Offset p) => (p.dx / 0.1).floor();
      double extreme(Iterable<Offset> list, int c, double Function(double, double) pick) =>
          list.where((p) => column(p) == c).map((p) => p.dy).reduce(pick);
      for (final c in [0, 1, 77, 123, 250, 499]) {
        expect(extreme(reduced, c, math.max), extreme(points, c, math.max));
        expect(extreme(reduced, c, math.min), extreme(points, c, math.min));
      }
      for (var i = 1; i < reduced.length; i++) {
        expect(reduced[i].dx, greaterThanOrEqualTo(reduced[i - 1].dx));
      }
    });

    test('pontos que voltam no X não são reduzidos', () {
      final points = [for (var i = 0; i < 5000; i++) Offset((i % 7).toDouble(), i.toDouble())];
      expect(SeriesTrace.reduce(points, 1), same(points));
    });

    test('uma série de 100 mil pontos no mesmo X não quebra', () {
      final t = trace(LineSeries.points([for (var i = 0; i < 100000; i++) Offset(5, i.toDouble())]), resolution: 0.1);
      expect(t.runs.single.length, 2);
    });

    test('a redução entre duas falhas não junta os trechos', () {
      final values = [for (var i = 0; i < 20000; i++) i == 10000 ? double.nan : i.toDouble()];
      final t = trace(LineSeries(values), resolution: 100);
      expect(t.runs.length, 2);
      expect((t.runs[0].last.dx, t.runs[1].first.dx), (9999, 10001));
    });
  });

  group('na tela', () {
    testWidgets('números, unidades, rodapé e legenda aparecem', (tester) async {
      await pumpGraph(
        tester,
        LineGraph(
          series: [
            LineSeries([20, 25, 22], name: 'Tensão'),
            LineSeries([1, 2, 1.5], name: 'Corrente', secondary: true),
            LineSeries([3, 4, 5]),
          ],
          axis: const GraphAxis(min: 0, max: 30, interval: 10, unit: 'V'),
          secondaryAxis: const GraphAxis(min: 0, max: 3, interval: 1, unit: 'A'),
          footer: const ['Mín. 20', 'Máx. 25'],
          legend: true,
        ),
      );
      final (_, texts) = shown(tester);
      expect(texts, [
        ...['0', '10', '20', '30'],
        ...['0', '1', '2', '3'],
        ...['Mín. 20', 'Máx. 25'],
        ...['V', 'A'],
        ...['Tensão', 'Corrente'],
      ]);
    });

    testWidgets('sem legend, os nomes não aparecem', (tester) async {
      await pumpGraph(
        tester,
        LineGraph(
          series: [
            LineSeries([1, 2], name: 'Tensão'),
          ],
        ),
      );
      expect(find.text('Tensão'), findsNothing);
    });

    testWidgets('só com séries da direita, o eixo da esquerda some', (tester) async {
      await pumpGraph(
        tester,
        LineGraph(
          series: [
            LineSeries([1, 2], secondary: true),
          ],
          axis: const GraphAxis(unit: 'V'),
          secondaryAxis: const GraphAxis(min: 0, max: 2, interval: 1, unit: 'A'),
        ),
      );
      expect(shown(tester).$2, ['0', '1', '2', 'A']);
    });

    testWidgets('o rodapé fica entre as bordas do gráfico e o número, na altura da marca', (tester) async {
      await pumpGraph(
        tester,
        LineGraph(
          series: [
            LineSeries([1, 2]),
          ],
          axis: const GraphAxis(min: 0, max: 100, interval: 50),
          footer: const ['esquerda', 'meio', 'direita'],
        ),
      );
      final box = tester.getRect(find.byType(LineGraph));
      Rect rect(String t) => tester.getRect(find.text(t));
      final right = rect('direita').right;
      // O último ponto, que tem 1,2 × 1,6 de raio, cabe à direita.
      expect(right, closeTo(box.right - 1.92, 0.01));
      expect(rect('esquerda').left, closeTo(rect('100').right + 4, 0.01));
      expect(rect('meio').left, greaterThan(rect('esquerda').right));
      expect(rect('meio').right, lessThan(rect('direita').left));
      expect(rect('esquerda').bottom, closeTo(box.bottom, 0.01));
      // Igualmente espaçados, e alinhados pela direita.
      expect(rect('100').center.dy - rect('50').center.dy, closeTo(rect('50').center.dy - rect('0').center.dy, 0.01));
      expect(rect('0').right, closeTo(rect('100').right, 0.01));
      // O número do alto cabe inteiro.
      expect(rect('100').top, greaterThanOrEqualTo(box.top - 0.01));
    });

    testWidgets('com pouca altura, aparece um número a cada tantos', (tester) async {
      await pumpGraph(
        tester,
        LineGraph(
          series: [
            LineSeries([1, 2]),
          ],
          axis: const GraphAxis(min: 0, max: 20, interval: 1),
        ),
        size: const Size(300, 100),
      );
      final (_, texts) = shown(tester);
      expect(texts.length, inInclusiveRange(4, 12));
      expect(texts.first, '0');
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('1'), findsNothing);
      semantics.dispose();
    });

    testWidgets('num espaço mínimo não quebra', (tester) async {
      for (final size in [Size.zero, const Size(1, 1), const Size(20, 200), const Size(200, 8)]) {
        await pumpGraph(
          tester,
          LineGraph(
            series: [
              LineSeries([1, 2], name: 'a'),
              LineSeries([1, 2], secondary: true),
            ],
            axis: const GraphAxis(unit: 'unidade longa'),
            footer: const ['Mín. 1000,00', 'Máx. 2000,00'],
            legend: true,
          ),
          size: size,
        );
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });

    testWidgets('sem séries, sem pontos e com um ponto só', (tester) async {
      for (final series in [
        <LineSeries>[],
        [LineSeries([])],
        [
          LineSeries([double.nan]),
        ],
        [
          LineSeries([7]),
        ],
        [
          LineSeries.points(const [Offset(3, 1), Offset(3, 5)]),
        ],
      ]) {
        await pumpGraph(tester, LineGraph(series: series));
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('as unidades ficam no alto, do lado dos números de cada eixo', (tester) async {
      await pumpGraph(
        tester,
        LineGraph(
          series: [
            LineSeries([1, 2]),
            LineSeries([1, 2], secondary: true),
          ],
          axis: const GraphAxis(min: 0, max: 4000, interval: 2000, unit: 'V'),
          secondaryAxis: const GraphAxis(min: 0, max: 30, interval: 10, unit: 'A'),
        ),
      );
      final box = tester.getRect(find.byType(LineGraph));
      Rect rect(String t) => tester.getRect(find.text(t));
      expect(rect('V').right, closeTo(rect('4000').right, 0.01));
      expect(rect('A').left, closeTo(rect('30').left, 0.01));
      for (final unit in ['V', 'A']) {
        expect(rect(unit).top, closeTo(box.top, 0.01));
        expect(rect(unit).bottom, lessThanOrEqualTo(rect('4000').top + 0.01));
      }
    });

    testWidgets('as últimas marcas dos dois eixos ficam na mesma altura, com folga ou sem', (tester) async {
      for (final headroom in [0.0, 0.5]) {
        await pumpGraph(
          tester,
          LineGraph(
            style: LineGraphStyle(headroom: headroom),
            series: [
              LineSeries([1, 2]),
              LineSeries([1, 2], secondary: true),
            ],
            axis: const GraphAxis(min: 0, max: 40, interval: 5),
            secondaryAxis: const GraphAxis(min: 0, max: 3, interval: 1),
          ),
        );
        expect(tester.getRect(find.text('3')).center.dy, closeTo(tester.getRect(find.text('40')).center.dy, 0.01));
      }
    });

    testWidgets('a legenda fica embaixo do rodapé, no meio', (tester) async {
      await pumpGraph(
        tester,
        LineGraph(
          legend: true,
          series: [
            LineSeries([1, 2], name: 'Tensão'),
          ],
          footer: const ['rodapé'],
        ),
      );
      final box = tester.getRect(find.byType(LineGraph));
      final legend = tester.getRect(find.byType(Wrap));
      expect(legend.bottom, closeTo(box.bottom, 0.01));
      expect(legend.center.dx, closeTo(box.center.dx, 0.01));
      expect(legend.top, greaterThanOrEqualTo(tester.getRect(find.text('rodapé')).bottom));
    });

    testWidgets('com a altura limitada, ocupa a que há', (tester) async {
      await pumpGraph(
        tester,
        Center(
          child: LineGraph(
            aspectRatio: 10,
            series: [
              LineSeries([1, 2]),
            ],
          ),
        ),
      );
      expect(tester.getSize(find.byType(LineGraph)), const Size(300, 180));
    });

    testWidgets('o tracejado tem vãos', (tester) async {
      final at = await pixels(
        tester,
        ColoredBox(
          color: const Color(0xFFFFFFFF),
          child: LineGraph(
            series: [
              LineSeries([5, 5], width: 8, color: const Color(0xFF000000), dash: const [20, 20], lastPoint: false),
            ],
            axis: const GraphAxis(min: 0, max: 10, showLabels: false),
            style: const LineGraphStyle(gridColor: Color(0x00000000), axisColor: Color(0x00000000)),
          ),
        ),
      );
      expect(
        [
          for (final x in [10.0, 30.0, 50.0, 70.0]) at(x, 90).r > 0.5,
        ],
        [false, true, false, true],
      );
    });

    testWidgets('sem altura, usa a largura dividida pela proporção', (tester) async {
      Widget graph(double aspect) => SingleChildScrollView(
        child: Column(
          children: [
            LineGraph(
              aspectRatio: aspect,
              series: [
                LineSeries([1, 2]),
              ],
            ),
          ],
        ),
      );
      await pumpGraph(tester, graph(2));
      expect(tester.getSize(find.byType(LineGraph)), const Size(300, 150));
      await pumpGraph(tester, graph(3));
      expect(tester.getSize(find.byType(LineGraph)), const Size(300, 100));
    });

    testWidgets('na altura intrínseca vale a mesma conta', (tester) async {
      await pumpGraph(
        tester,
        Center(
          child: IntrinsicHeight(
            child: LineGraph(
              aspectRatio: 2,
              series: [
                LineSeries([1, 2]),
              ],
            ),
          ),
        ),
      );
      expect(tester.getSize(find.byType(LineGraph)), const Size(300, 150));
    });

    testWidgets('novos dados redesenham', (tester) async {
      Widget graph(double v) => LineGraph(
        series: [
          LineSeries([1, v]),
        ],
        axis: const GraphAxis(),
      );
      await pumpGraph(tester, graph(2));
      expect(find.text('2.0'), findsOneWidget);
      await pumpGraph(tester, graph(2000));
      expect(find.text('2000'), findsOneWidget);
      expect(find.text('2.0'), findsNothing);
    });

    testWidgets('a cor do eixo e a da série secundária chegam aos números', (tester) async {
      await pumpGraph(
        tester,
        LineGraph(
          series: [
            LineSeries([1, 2]),
            LineSeries([1, 2], secondary: true, color: const Color(0xFF00FF00)),
          ],
          axis: const GraphAxis(min: 0, max: 8, interval: 4, color: Color(0xFFFF0000)),
          secondaryAxis: const GraphAxis(min: 0, max: 6, interval: 3),
        ),
      );
      Color? color(String t) => tester.widget<Text>(find.text(t)).style?.color;
      expect(color('8'), const Color(0xFFFF0000));
      expect(color('6'), const Color(0xFF00FF00));
    });

    testWidgets('o último ponto é marcado por inteiro, e só se for pedido', (tester) async {
      Future<int> white(bool lastPoint) async {
        final at = await pixels(
          tester,
          ColoredBox(
            color: const Color(0xFF000000),
            child: LineGraph(
              series: [
                LineSeries([5, 5], width: 10, color: const Color(0xFFFFFFFF), lastPoint: lastPoint),
              ],
              axis: const GraphAxis(min: 0, max: 10, showLabels: false),
            ),
          ),
        );
        var count = 0;
        for (var y = 0; y < 180; y++) {
          for (var x = 0; x < 300; x++) {
            if (at(x + 0.5, y + 0.5).r > 0.98) count++;
          }
        }
        return count;
      }

      expect(await white(true) - await white(false), greaterThan(60));
    });
  });

  group('cartão', () {
    testWidgets('tem título, valor, unidade, média e o gráfico no estilo dele', (tester) async {
      await pumpGraph(
        tester,
        GraphCard(
          title: 'NOx',
          value: '348,6',
          unit: 'ppm',
          child: LineGraph(
            series: [
              LineSeries([1, 2]),
            ],
            footer: const ['Média 1,5'],
          ),
        ),
      );
      expect(find.text('NOx'), findsOneWidget);
      expect(find.text('348,6 ppm', findRichText: true), findsOneWidget);
      final average = tester.widget<Text>(find.text('Média 1,5'));
      expect(average.style?.color, GraphCardStyle.grayscale.graph.footerStyle.color);
    });

    testWidgets('a altura é a largura dividida pela proporção', (tester) async {
      await pumpGraph(
        tester,
        const Center(
          child: GraphCard(title: 'a', aspectRatio: 2, child: SizedBox()),
        ),
        size: const Size(290, 400),
      );
      expect(tester.getSize(find.byType(GraphCard)).height, 145);
    });

    testWidgets('um título longo encolhe em vez de passar da aba', (tester) async {
      await pumpGraph(
        tester,
        const GraphCard(title: 'Pressão do reservatório de ar do eixo dianteiro direito da carreta', child: SizedBox()),
        size: const Size(145, 100),
      );
      expect(tester.takeException(), isNull);
      final text = tester.getRect(find.textContaining('Pressão'));
      final card = tester.getRect(find.byType(GraphCard));
      expect(text.right, lessThan(card.left + card.width * 0.5));
      expect(text.bottom, lessThan(card.top + card.height * 0.17));
    });

    testWidgets('o corpo, a aba e o canto arredondado', (tester) async {
      const style = GraphCardStyle.grayscale;
      final at = await pixels(
        tester,
        const GraphCard(title: '', aspectRatio: 1.5, child: SizedBox()),
        size: const Size(300, 200),
      );
      expect(at(60, 10), style.tab);
      expect(at(280, 20), style.body);
      expect(at(150, 150), style.body);
      // Nem o corpo nem a aba passam do canto.
      for (final (x, y) in [(0.5, 0.5), (299.5, 0.5), (0.5, 199.5), (299.5, 199.5)]) {
        expect(at(x, y).a, 0, reason: '$x, $y');
      }
    });

    test('as linhas sem cor se revezam entre as do estilo', () {
      const style = LineGraphStyle.light;
      expect([for (var i = 0; i < 5; i++) style.strokeOf(i)], [...style.strokes, style.strokes.first]);
      expect(const LineGraphStyle(strokes: []).strokeOf(3).dash, isEmpty);
    });

    test('as cores do tema', () {
      const colors = ColorScheme.light(primary: Color(0xFF6B3FB0), secondary: Color(0xFF04253A));
      final style = GraphCardStyle.fromTheme(ThemeData(colorScheme: colors));
      expect((style.body, style.tab, style.divider), (colors.primary, colors.secondary, colors.surface));
    });

    test('ampliar o estilo amplia letras, linhas e tracejado, e não as cores', () {
      const style = GraphCardStyle.grayscale;
      final big = style.scaled(2);
      expect(big.titleStyle.fontSize, style.titleStyle.fontSize! * 2);
      expect(big.graph.labelStyle.fontSize, style.graph.labelStyle.fontSize! * 2);
      expect(big.graph.lineWidth, style.graph.lineWidth * 2);
      expect(big.graph.gap, style.graph.gap * 2);
      expect(big.graph.gridWidth, style.graph.gridWidth * 2);
      expect(big.graph.axisWidth, style.graph.axisWidth * 2);
      expect(big.graph.strokes[1].dash, [for (final d in style.graph.strokes[1].dash) d * 2]);
      expect((big.radius, big.dividerWidth), (style.radius * 2, style.dividerWidth * 2));
      expect((big.body, big.graph.headroom), (style.body, style.graph.headroom));
    });
  });

  group('no PDF', () {
    final wave = [for (var i = 0; i < 60; i++) 50 + 10 * math.sin(i / 4)];

    testWidgets('o cartão sai sem imagem, com o texto e as curvas', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [
        GraphCard(
          title: 'Posição do atuador',
          value: '42,5',
          unit: 'mm',
          child: LineGraph(
            series: [LineSeries(wave)],
            axis: const GraphAxis(min: 0, max: 85, decimals: 2),
            footer: const ['Mín. 40.00 mm', 'Média 50.00 mm', 'Máx. 60.00 mm'],
          ),
        ),
      ]);
      expect(result.imageCount, 0);
      expect(result.rasterizedTextCount, 0);
      expect(result.warnings, isEmpty);
      // Uma curva por intervalo, mais as quatro da aba e as dos cantos.
      expect(ops(pdf, 'c'), greaterThanOrEqualTo(59 + 4));
      final words = pdfWords(result.bytes).map((w) => w.text).toList();
      expect(words, containsAll(['Posição', 'atuador', '42,5', 'mm', '85.00', '21.25', '0.00', 'Mín.', 'Média']));
    });

    /// Um gráfico que ocupa a página inteira: o ponto (0, 0) dele é o da página.
    Future<PdfInspector> fullPage(WidgetTester tester, Size size, LineGraph graph) async {
      final (result, pdf) = await buildDocument(
        tester,
        () => PdfDocument(
          fonts: fonts,
          pages: [
            MultiPage(
              format: PdfPageFormat(size.width, size.height),
              margin: EdgeInsets.zero,
              children: [SizedBox.fromSize(size: size, child: graph)],
            ),
          ],
        ),
      );
      expect((result.pageCount, result.imageCount), (1, 0));
      expect(result.warnings, isEmpty);
      return pdf;
    }

    testWidgets('as curvas são as da tela, ponto a ponto', (tester) async {
      final values = [10.0, 40.0, 20.0, 30.0];
      final pdf = await fullPage(
        tester,
        const Size(300, 100),
        LineGraph(
          series: [LineSeries(values, lastPoint: false)],
          axis: const GraphAxis(min: 0, max: 50, showLabels: false),
        ),
      );
      final curves = RegExp(r'^([-\d. ]+) c$', multiLine: true).allMatches(pdf.allContents).toList();
      expect(curves.length, 3);
      for (var i = 1; i < 4; i++) {
        final n = curves[i - 1].group(1)!.trim().split(' ').map(double.parse).toList();
        expect(n[4], closeTo(100.0 * i, 0.01));
        expect(n[5], closeTo(100 - values[i] / 50 * 100, 0.01));
      }
    });

    /// As retas de um traço só (grade e eixos): de onde a onde vão.
    List<List<double>> strokes(PdfInspector pdf) => [
      for (final m in RegExp(
        r'^([-\d.]+) ([-\d.]+) m\n([-\d.]+) ([-\d.]+) l\nS$',
        multiLine: true,
      ).allMatches(pdf.allContents))
        [for (var i = 1; i <= 4; i++) double.parse(m.group(i)!)],
    ];

    testWidgets('a grade e os eixos: uma linha por marca, e a de baixo é o eixo', (tester) async {
      final pdf = await fullPage(
        tester,
        const Size(300, 100),
        LineGraph(
          series: [
            LineSeries([1, 2, 3], lastPoint: false),
          ],
          axis: const GraphAxis(min: 0, max: 50, interval: 10, showLabels: false),
        ),
      );
      expect(strokes(pdf), [
        for (final y in [80.0, 60.0, 40.0, 20.0, 0.0]) [0, y, 300, y],
        [0, 0, 0, 100],
        [0, 100, 300, 100],
      ]);
    });

    testWidgets('a série da direita usa a escala, a grade e o eixo da direita', (tester) async {
      final pdf = await fullPage(
        tester,
        const Size(300, 100),
        LineGraph(
          series: [
            LineSeries([0, 2, 4], secondary: true, curved: false, lastPoint: false),
          ],
          secondaryAxis: const GraphAxis(min: 0, max: 4, interval: 2, showLabels: false),
        ),
      );
      expect(pdf.allContents, contains('0 100 m\n150 50 l\n300 0 l\nS'));
      expect(strokes(pdf), [
        for (final y in [50.0, 0.0]) [0, y, 300, y],
        [0, 0, 0, 100],
        [0, 100, 300, 100],
        [300, 0, 300, 100],
      ]);
    });

    testWidgets('cada série usa o eixo dela', (tester) async {
      final pdf = await fullPage(
        tester,
        const Size(300, 100),
        LineGraph(
          series: [
            LineSeries([0, 10], curved: false, lastPoint: false),
            LineSeries([0, 10], curved: false, lastPoint: false, secondary: true),
          ],
          axis: const GraphAxis(min: 0, max: 20, showLabels: false),
          secondaryAxis: const GraphAxis(min: 0, max: 40, showLabels: false),
        ),
      );
      expect(pdf.allContents, contains('0 100 m\n300 50 l\nS'));
      expect(pdf.allContents, contains('0 100 m\n300 75 l\nS'));
    });

    testWidgets('o que passa do gráfico é recortado, com folga para a linha da borda', (tester) async {
      final pdf = await fullPage(
        tester,
        const Size(300, 100),
        LineGraph(
          series: [
            LineSeries([20, 130, 50], lastPoint: false, width: 2),
          ],
          axis: const GraphAxis(min: 0, max: 100, expand: false, showLabels: false),
        ),
      );
      expect(pdf.allContents, contains('-1 -1 302 102 re\nW n'));
    });

    testWidgets('os números que não cabem não vão para o PDF', (tester) async {
      final (result, _) = await buildPdf(tester, fonts, [
        SizedBox(
          height: 60,
          child: LineGraph(
            series: [
              LineSeries([1, 2]),
            ],
            axis: GraphAxis(min: 0, max: 20, interval: 1, format: (v) => 'n${v.toInt()}'),
          ),
        ),
      ]);
      final numbers = pdfWords(result.bytes).map((w) => w.text).where((t) => t.startsWith('n')).toList();
      expect(numbers.length, inInclusiveRange(3, 8));
      expect(numbers, contains('n0'));
      expect(numbers, isNot(contains('n1')));
    });

    testWidgets('o tracejado é do PDF, e não muitas linhas', (tester) async {
      final (_, pdf) = await buildPdf(tester, fonts, [
        SizedBox(
          height: 100,
          child: LineGraph(
            series: [
              LineSeries(wave, dash: const [4, 2]),
            ],
          ),
        ),
      ]);
      expect(pdf.allContents, contains('[4.000 2.000] 0 d'));
      expect(ops(pdf, 'c'), lessThan(80));
    });

    testWidgets('a série cheia não herda o tracejado da anterior', (tester) async {
      final (_, pdf) = await buildPdf(tester, fonts, [
        SizedBox(
          height: 100,
          child: LineGraph(
            series: [
              LineSeries(wave, dash: const [4, 2], lastPoint: false),
              LineSeries(wave, color: const Color(0xFFFF0000), lastPoint: false),
            ],
          ),
        ),
      ]);
      // Depois do tracejado há um Q antes do traço da série vermelha.
      final content = pdf.allContents;
      final dashAt = content.indexOf(' d\n');
      final redAt = content.indexOf('1 0 0 RG', dashAt);
      expect(dashAt, greaterThan(0));
      expect(redAt, greaterThan(dashAt));
      final between = content.substring(dashAt, redAt);
      expect(RegExp(r'^Q$', multiLine: true).allMatches(between), isNotEmpty);
    });

    testWidgets('um tracejado inválido vira linha cheia', (tester) async {
      for (final dash in [
        const <double>[0, 0],
        const <double>[-1, 2],
      ]) {
        final (_, pdf) = await buildPdf(tester, fonts, [
          SizedBox(
            height: 100,
            child: LineGraph(series: [LineSeries(wave, dash: dash)]),
          ),
        ]);
        expect(pdf.allContents, isNot(contains('] 0 d')));
      }
    });

    testWidgets('uma série longa vai inteira até a resolução do papel, e guarda os picos', (tester) async {
      final values = [for (var i = 0; i < 30000; i++) 10.0];
      values[17771] = 90;
      final pdf = await fullPage(
        tester,
        const Size(540, 200),
        LineGraph(
          series: [LineSeries(values, lastPoint: false)],
          axis: const GraphAxis(min: 0, max: 100, showLabels: false),
        ),
      );
      final ys = RegExp(
        r'^([-\d.]+) ([-\d.]+) l$',
        multiLine: true,
      ).allMatches(pdf.allContents).map((m) => double.parse(m.group(2)!)).toList();
      expect(ys.length, greaterThan(5000), reason: 'bem mais que 160 pontos');
      expect(ys.length, lessThan(30000));
      // O pico de 90 fica a 10% do alto, e é um só.
      expect(ys.where((y) => (y - 20).abs() < 0.01).length, 1);
      expect(ys.where((y) => (y - 180).abs() < 0.01).length, greaterThan(5000));
    });

    testWidgets('um gráfico ampliado é reduzido pela escala do papel', (tester) async {
      Future<int> lines(double scale) async {
        final values = [for (var i = 0; i < 20000; i++) (i % 11).toDouble()];
        final (_, pdf) = await buildPdf(tester, fonts, [
          SizedBox(
            width: 480,
            height: 200,
            child: FittedBox(
              child: SizedBox(
                width: 480 / scale,
                height: 200 / scale,
                child: LineGraph(
                  series: [LineSeries(values, lastPoint: false)],
                  axis: const GraphAxis(showLabels: false),
                ),
              ),
            ),
          ),
        ]);
        return ops(pdf, 'l');
      }

      final normal = await lines(1), doubled = await lines(2);
      expect(doubled, closeTo(normal, normal * 0.05));
    });

    testWidgets('a página não corta o gráfico nem o cartão', (tester) async {
      for (final graph in [
        GraphCard(
          title: 'a',
          child: LineGraph(series: [LineSeries(wave)]),
        ),
        LineGraph(series: [LineSeries(wave)], footer: const ['Mín. 1', 'Máx. 2'], legend: true),
      ]) {
        final (result, _) = await buildPdf(tester, fonts, [const SizedBox(height: 600), graph]);
        expect(result.pageCount, 2);
        final words = pdfWords(result.bytes);
        expect(words, isNotEmpty);
        expect(words.map((w) => w.page).toSet(), {2});
      }
    });

    testWidgets('muitos cartões em linhas de dois se distribuem pelas páginas', (tester) async {
      final (result, _) = await buildPdf(tester, fonts, [
        for (var i = 0; i < 12; i++)
          Row(
            children: [
              for (var k = 0; k < 2; k++)
                Expanded(
                  child: GraphCard(
                    title: 'cartao${i * 2 + k}',
                    child: LineGraph(series: [LineSeries(wave)], footer: ['pe${i * 2 + k}']),
                  ),
                ),
            ],
          ),
      ]);
      expect(result.imageCount, 0);
      final page = {for (final w in pdfWords(result.bytes)) w.text: w.page};
      for (var i = 0; i < 24; i++) {
        expect(page['cartao$i'], isNotNull, reason: '$i');
        // O título e o rodapé do mesmo cartão na mesma página.
        expect(page['pe$i'], page['cartao$i'], reason: '$i');
      }
      expect(result.pageCount, greaterThan(2));
    });

    testWidgets('o mesmo widget serve à tela e ao PDF', (tester) async {
      final graph = GraphCard(
        title: 'Corrente',
        value: '1,5',
        unit: 'A',
        child: LineGraph(series: [LineSeries(wave)], legend: true),
      );
      await pumpGraph(tester, graph);
      expect(tester.takeException(), isNull);
      final (result, _) = await buildPdf(tester, fonts, [graph]);
      expect(result.imageCount, 0);
    });

    testWidgets('o gráfico aceita a área preenchida, com transparência', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [
        LineGraph(
          series: [LineSeries(wave, fill: const Color(0x3300FF00), curved: false)],
          axis: const GraphAxis(min: 0, max: 100),
        ),
      ]);
      expect(result.imageCount, 0);
      expect(pdf.allContents, contains('0 1 0 rg'));
      expect(pdf.text, contains('/ca 0.2'));
    });
  });
}

Matcher closeToNumber(num v) => closeTo(v, 1e-9);
