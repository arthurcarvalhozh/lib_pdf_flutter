import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../canvas/pdf_path.dart';

/// Uma linha do gráfico.
///
/// Um valor `double.nan` é uma falha na coleta: a linha se interrompe ali.
class LineSeries {
  /// Um valor por amostra; o X é a posição na lista.
  LineSeries(
    List<double> values, {
    this.name,
    this.color,
    this.width,
    this.dash,
    this.curved = true,
    this.smoothness = 0.3,
    this.fill,
    this.lastPoint = true,
    this.secondary = false,
  }) : points = [for (var i = 0; i < values.length; i++) Offset(i.toDouble(), values[i])];

  /// Pontos com X próprio, na ordem em que a linha os liga.
  const LineSeries.points(
    this.points, {
    this.name,
    this.color,
    this.width,
    this.dash,
    this.curved = true,
    this.smoothness = 0.3,
    this.fill,
    this.lastPoint = true,
    this.secondary = false,
  });

  final List<Offset> points;

  /// Nome na legenda.
  final String? name;

  /// Cor, espessura e tracejado (tamanho do traço e do vão). Sem eles, os do
  /// estilo.
  final Color? color;
  final double? width;
  final List<double>? dash;

  /// Curva suave entre os pontos, ou retas. [smoothness] vai de 0 (reta) a 1.
  final bool curved;
  final double smoothness;

  /// Cor da área entre a linha e a base do gráfico.
  final Color? fill;

  /// Marca o último ponto.
  final bool lastPoint;

  /// Usa o eixo da direita.
  final bool secondary;

  /// Menor e maior valor, média e último valor. Null se não há nenhum.
  double? get min => _values.fold(null, (a, v) => a == null ? v : math.min(a, v));
  double? get max => _values.fold(null, (a, v) => a == null ? v : math.max(a, v));
  double? get last => _values.lastOrNull;
  double? get average {
    final values = _values.toList();
    return values.isEmpty ? null : values.reduce((a, b) => a + b) / values.length;
  }

  Iterable<double> get _values => valid.map((p) => p.dy);

  Iterable<Offset> get valid => points.where(isValid);

  static bool isValid(Offset p) => p.dx.isFinite && p.dy.isFinite;
}

/// Os pontos de uma série já no lugar em que são desenhados.
class SeriesTrace {
  /// [place] leva um ponto da série ao lugar dele, e [resolution] é a menor
  /// distância que se distingue no papel ou na tela.
  SeriesTrace(this.series, Offset Function(Offset) place, {required double resolution}) {
    var run = <Offset>[];
    for (final p in series.points) {
      if (LineSeries.isValid(p)) {
        run.add(place(p));
      } else if (run.isNotEmpty) {
        runs.add(run);
        run = [];
      }
    }
    if (run.isNotEmpty) runs.add(run);
    for (var i = 0; i < runs.length; i++) {
      final reduced = reduce(runs[i], resolution);
      if (_step(runs[i]) < resolution * 4) _dense.add(i);
      runs[i] = reduced;
    }
  }

  final LineSeries series;

  /// Trechos sem interrupção.
  final List<List<Offset>> runs = [];

  /// Trechos de pontos tão juntos que uma curva entre eles não se distingue de
  /// uma reta.
  final Set<int> _dense = {};

  static double _step(List<Offset> run) =>
      run.length < 2 ? double.infinity : (run.last.dx - run.first.dx).abs() / (run.length - 1);

  Offset? get last => runs.isEmpty ? null : runs.last.last;

  /// De cada coluna da largura de [resolution] ficam o primeiro ponto, o
  /// último, o mais alto e o mais baixo: o desenho é o mesmo, e nenhum pico se
  /// perde. Só se há pontos demais, e se eles vão da esquerda para a direita.
  static List<Offset> reduce(List<Offset> points, double resolution) {
    if (resolution <= 0 || points.length < 8) return points;
    final columns = (points.last.dx - points.first.dx) / resolution;
    if (points.length <= columns * 4) return points;
    for (var i = 1; i < points.length; i++) {
      if (points[i].dx < points[i - 1].dx) return points;
    }
    final out = <Offset>[];
    var i = 0;
    while (i < points.length) {
      final column = ((points[i].dx - points.first.dx) / resolution).floor();
      final first = i;
      var low = i, high = i;
      while (i < points.length && ((points[i].dx - points.first.dx) / resolution).floor() == column) {
        if (points[i].dy < points[low].dy) low = i;
        if (points[i].dy > points[high].dy) high = i;
        i++;
      }
      final kept = {first, math.min(low, high), math.max(low, high), i - 1};
      out.addAll([for (final k in kept) points[k]]);
    }
    return out;
  }

  PdfPath line() {
    final path = PdfPath();
    for (var i = 0; i < runs.length; i++) {
      if (runs[i].length < 2) continue;
      path.moveTo(runs[i].first.dx, runs[i].first.dy);
      _extend(path, i);
    }
    return path;
  }

  /// Os pontos entre duas falhas, que nenhuma linha liga a outro.
  Iterable<Offset> get isolated => runs.where((run) => run.length == 1).map((run) => run.single);

  /// A área entre a linha e a altura [base].
  PdfPath area(double base) {
    final path = PdfPath();
    for (var i = 0; i < runs.length; i++) {
      if (runs[i].length < 2) continue;
      path
        ..moveTo(runs[i].first.dx, base)
        ..lineTo(runs[i].first.dx, runs[i].first.dy);
      _extend(path, i);
      path
        ..lineTo(runs[i].last.dx, base)
        ..close();
    }
    return path;
  }

  void _extend(PdfPath path, int index) {
    final points = runs[index];
    final smoothness = series.curved && !_dense.contains(index) ? series.smoothness : 0.0;
    var tangent = Offset.zero;
    for (var i = 1; i < points.length; i++) {
      final from = points[i - 1], to = points[i];
      if (smoothness == 0) {
        path.lineTo(to.dx, to.dy);
        continue;
      }
      // Em cada ponto, a curva segue a direção que vai do vizinho anterior ao
      // seguinte.
      final next = points[math.min(i + 1, points.length - 1)];
      final c1 = from + tangent;
      tangent = (next - from) / 2 * smoothness;
      final c2 = to - tangent;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, to.dx, to.dy);
    }
  }
}
