// Comparação visual dos gráficos (etapa 9): a mesma pintura pelo Flutter e
// pela lib. Para conferir:
//   flutter test test/graph_visual_test.dart && python3 tool/visual_diff.py
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/test_fonts.dart';
import 'support/visual.dart';

final _voltage = [for (var i = 0; i < 80; i++) 12 + 2 * math.sin(i / 9)];
final _current = [for (var i = 0; i < 80; i++) 1.5 + math.cos(i / 7)];

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  final cases = <String, (Size, Widget Function())>{
    'grafico_cartao': (
      const Size(290, 200),
      () => GraphCard(
        title: 'Posição do atuador',
        value: '42,5',
        unit: 'mm',
        child: LineGraph(
          series: [LineSeries(_voltage)],
          axis: const GraphAxis(min: 0, max: 20, decimals: 2),
          footer: const ['Mín. 10.00 mm', 'Média 12.00 mm', 'Máx. 14.00 mm'],
        ),
      ),
    ),
    'grafico_dois_eixos': (
      const Size(290, 200),
      () => GraphCard(
        title: 'Tensão e corrente da bomba de ARLA',
        child: LineGraph(
          legend: true,
          series: [
            LineSeries(_voltage, name: 'Tensão'),
            LineSeries(_current, name: 'Corrente', secondary: true),
          ],
          axis: const GraphAxis(min: 0, max: 15, interval: 5, unit: 'V'),
          secondaryAxis: const GraphAxis(min: 0, max: 3, interval: 1, unit: 'A'),
        ),
      ),
    ),
    'grafico_tema': (
      const Size(290, 200),
      () => GraphCard(
        title: 'Pressão',
        style: GraphCardStyle.fromTheme(
          ThemeData(
            colorScheme: const ColorScheme.light(primary: Color(0xFF6B3FB0), secondary: Color(0xFF04253A)),
          ),
        ),
        child: LineGraph(series: [LineSeries(_voltage)]),
      ),
    ),
    'grafico_claro': (
      const Size(320, 180),
      () => LineGraph(
        legend: true,
        series: [
          LineSeries(_voltage, name: 'área', fill: const Color(0x3382B1FF), color: const Color(0xFF1E88E5)),
          LineSeries(_current, name: 'reta', curved: false, width: 2, color: const Color(0xFFE53935)),
          LineSeries([for (var i = 0; i < 80; i++) 8 + i % 9 / 9], name: 'tracejada', dash: const [5, 3]),
        ],
        axis: const GraphAxis(min: 0, max: 16, interval: 4),
      ),
    ),
    'grafico_falhas': (
      const Size(320, 160),
      () => LineGraph(
        series: [
          LineSeries([
            ...[3, 5, 4, double.nan, 6, double.nan, 2, 7, double.nan, double.nan, 5, 5, 8, 3],
          ], width: 2),
        ],
        axis: const GraphAxis(min: 0, max: 10, interval: 2),
      ),
    ),
    'grafico_longo': (
      const Size(320, 160),
      () => LineGraph(
        series: [
          LineSeries(
            [for (var i = 0; i < 20000; i++) 50 + 30 * math.sin(i / 900) + (i == 7777 ? 18 : 0)],
            curved: true,
            lastPoint: false,
          ),
        ],
        axis: const GraphAxis(min: 0, max: 100),
      ),
    ),
    'grafico_cortado': (
      const Size(320, 160),
      () => LineGraph(
        series: [
          LineSeries([20, 60, 130, -20, 50, 200, 40], width: 3),
        ],
        axis: const GraphAxis(min: 0, max: 100, expand: false),
      ),
    ),
    'grafico_ampliado': (
      const Size(320, 240),
      () => FittedBox(
        child: SizedBox(
          width: 160,
          height: 120,
          child: GraphCard(
            title: 'Corrente',
            aspectRatio: 4 / 3,
            value: '1,50',
            unit: 'A',
            child: LineGraph(series: [LineSeries(_current)], footer: const ['Mín. 0,5', 'Máx. 2,5']),
          ),
        ),
      ),
    ),
  };

  for (final MapEntry(key: name, value: (size, build)) in cases.entries) {
    testWidgets('caso visual: $name', (tester) async {
      final result = await runVisualCase(tester, name: name, size: size, build: build, fonts: fonts);
      expect(result.imageCount, 0);
      expect(result.warnings, isEmpty);
    });
  }
}
