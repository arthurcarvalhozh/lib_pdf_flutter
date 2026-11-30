// Amostra dos gráficos no relatório (etapa 9): a página do Actuall e a do
// teste de NOx do diagnox, com dados inventados. O PDF fica em
// build/pdfs/amostra_dos_graficos.pdf.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/build.dart';
import 'support/test_fonts.dart';

const _gray = Color(0xFF9E9E9E), _band = Color(0xFFE3E3E3);

String _n(double? v, int decimals) => v == null ? '-' : v.toStringAsFixed(decimals);

Widget _section(String title, List<Widget> cards) => KeepTogether(
  child: Container(
    margin: const EdgeInsets.only(bottom: 12),
    decoration: BoxDecoration(
      border: Border.all(color: _gray, width: 0.5),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: _band,
          padding: const EdgeInsets.all(6),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              for (var i = 0; i < cards.length; i += 2)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                  child: Row(
                    children: [
                      Expanded(child: cards[i]),
                      const SizedBox(width: 12),
                      Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  ),
);

Widget _actuallCard(String title, List<double> values, String unit, GraphAxis axis, [GraphCardStyle? style]) {
  final series = LineSeries(values);
  return GraphCard(
    title: title,
    style: style ?? GraphCardStyle.grayscale,
    child: LineGraph(
      series: [series],
      axis: axis,
      footer: ['Mín. ${_n(series.min, 2)} $unit', 'Máx. ${_n(series.max, 2)} $unit'],
    ),
  );
}

Widget _noxCard(String title, List<double> values, String unit, GraphAxis axis, int decimals) {
  final series = LineSeries(values);
  return GraphCard(
    title: title,
    value: _n(series.last, decimals),
    unit: unit,
    child: LineGraph(
      series: [series],
      axis: axis,
      footer: [
        'Mín. ${_n(series.min, decimals)}',
        'Média ${_n(series.average, decimals)}',
        'Máx. ${_n(series.max, decimals)}',
      ],
    ),
  );
}

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  testWidgets('amostra dos gráficos', (tester) async {
    final random = math.Random(1);
    List<double> walk(int n, double low, double high, [double start = 0.5]) {
      var v = low + (high - low) * start;
      return [for (var i = 0; i < n; i++) v = (v + (random.nextDouble() - .5) * (high - low) / 10).clamp(low, high)];
    }

    final oscillating = [for (var i = 0; i < 180; i++) i.isEven ? 40.0 + (i * 7 % 3) : 57.0 + (i * 5 % 4)];
    final brake = walk(180, 0, 85);
    const fixed = GraphAxis(min: 0, max: 85, decimals: 2);
    final purple = GraphCardStyle.fromTheme(
      ThemeData(
        colorScheme: const ColorScheme.light(
          primary: Color(0xFF6B3FB0),
          secondary: Color(0xFF04253A),
          surface: Color(0xFFFEF7FF),
        ),
      ),
    );
    List<Widget> actuall(GraphCardStyle? style) => [
      _actuallCard('Posição do atuador', oscillating, 'mm', fixed, style),
      _actuallCard('Posição da haste', brake, 'mm', fixed, style),
      _actuallCard('Posição de referência', List.filled(80, 40), 'mm', fixed, style),
      _actuallCard('Fase força 1', List.filled(80, 0), 'mA', const GraphAxis(decimals: 2), style),
    ];
    Widget table(List<(String, String)> rows) => Table(
      border: TableBorder.all(width: 0.5),
      children: [
        for (final (a, b) in rows)
          TableRow(
            decoration: BoxDecoration(color: a == rows.first.$1 ? const Color(0xFFEEEEEE) : null),
            children: [
              Padding(padding: const EdgeInsets.all(4), child: Text(a)),
              Padding(padding: const EdgeInsets.all(4), child: Text(b)),
            ],
          ),
      ],
    );

    final nox = walk(300, 300, 2600, 0.6), o2 = walk(300, 4, 21, 0.3);
    final voltage = walk(300, 22, 28), current = walk(300, 0.4, 2.6);
    final (result, _) = await buildDocument(
      tester,
      () => PdfDocument(
        fonts: fonts,
        title: 'Amostra dos gráficos',
        textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 9, color: Color(0xFF000000)),
        pages: [
          MultiPage(
            margin: const EdgeInsets.all(30),
            children: [
              table([('Informações do sistema', ''), ('Produto', 'Atuador linear'), ('Versão', '2.3.1')]),
              const SizedBox(height: 12),
              _section('Gráficos', actuall(null)),
              _section('Gráficos (continuação 2/4)', actuall(purple)),
            ],
          ),
          MultiPage(
            margin: const EdgeInsets.all(30),
            children: [
              _section('Teste de NOx', [
                _noxCard('NOx', nox, 'ppm', const GraphAxis(min: 0, max: 3000, interval: 500), 1),
                _noxCard('Oxigênio', o2, '%', const GraphAxis(min: 0, max: 30, interval: 5), 1),
                GraphCard(
                  title: 'Tensão × corrente',
                  value: _n(voltage.last, 2),
                  unit: 'V',
                  child: LineGraph(
                    legend: true,
                    series: [
                      LineSeries(voltage, name: 'Tensão (V)'),
                      LineSeries(current, name: 'Corrente (A)', secondary: true),
                    ],
                    axis: const GraphAxis(min: 0, max: 30, interval: 5),
                    secondaryAxis: const GraphAxis(min: 0, max: 3, interval: 1),
                    footer: ['Média ${_n(LineSeries(voltage).average, 2)} V'],
                  ),
                ),
              ]),
              _section('Teste EBS', [
                _actuallCard('Pressão do eixo dianteiro', walk(300, 0, 9), 'bar', const GraphAxis(decimals: 1)),
                _actuallCard('Pressão do eixo traseiro', walk(300, 0, 9), 'bar', const GraphAxis(decimals: 1)),
              ]),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SizedBox(
                  height: 120,
                  child: LineGraph(
                    legend: true,
                    series: [
                      LineSeries(voltage, name: 'Tensão (V)'),
                      LineSeries(current, name: 'Corrente (A)', secondary: true),
                    ],
                    axis: const GraphAxis(min: 0, max: 30, interval: 5, unit: 'V'),
                    secondaryAxis: const GraphAxis(min: 0, max: 3, interval: 1, unit: 'A'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    expect(result.imageCount, 0);
    expect(result.rasterizedTextCount, 0);
    expect(result.warnings, isEmpty);
    expect(result.pageCount, 3);
  });
}
