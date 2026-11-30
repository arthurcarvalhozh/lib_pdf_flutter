import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Um caminho com os segmentos conhecidos.
///
/// O [Path] do Flutter não deixa ler os segmentos, e o `PdfCanvas` precisa
/// amostrá-lo. Aqui os segmentos ficam guardados e vão para o PDF como são,
/// com as curvas exatas; [flutter] é o mesmo caminho para quando é preciso
/// rasterizar.
class PdfPath {
  PdfPath({PathFillType fillType = PathFillType.nonZero}) : flutter = Path()..fillType = fillType;

  final Path flutter;

  /// Operadores do PDF: `x y m`, `x y l`, `... c` e `h`.
  final List<(String, List<double>)> segments = [];

  double _left = double.infinity, _top = double.infinity;
  double _right = double.negativeInfinity, _bottom = double.negativeInfinity;

  bool get evenOdd => flutter.fillType == PathFillType.evenOdd;

  /// Caixa dos pontos de controle: contém o caminho, às vezes com folga.
  Rect get bounds => segments.isEmpty ? Rect.zero : Rect.fromLTRB(_left, _top, _right, _bottom);

  void moveTo(double x, double y) {
    flutter.moveTo(x, y);
    _add('m', [x, y]);
  }

  void lineTo(double x, double y) {
    flutter.lineTo(x, y);
    _add('l', [x, y]);
  }

  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) {
    flutter.cubicTo(x1, y1, x2, y2, x3, y3);
    _add('c', [x1, y1, x2, y2, x3, y3]);
  }

  void close() {
    flutter.close();
    segments.add(('h', const []));
  }

  void _add(String op, List<double> p) {
    // Um caminho que não começa com `m` é inválido em PDF; no Flutter, começa
    // na origem.
    if (segments.isEmpty && op != 'm') _add('m', [0, 0]);
    segments.add((op, p));
    for (var i = 0; i + 1 < p.length; i += 2) {
      _left = math.min(_left, p[i]);
      _right = math.max(_right, p[i]);
      _top = math.min(_top, p[i + 1]);
      _bottom = math.max(_bottom, p[i + 1]);
    }
  }
}
