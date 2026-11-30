import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../canvas/pdf_canvas.dart';
import '../canvas/pdf_path.dart';

/// O menor detalhe que [canvas] mostra, na medida em que se está desenhando:
/// no PDF, o ponto de uma impressora de 600 por polegada, também se o gráfico
/// está ampliado; na tela, [pixel].
double graphResolution(Canvas canvas, double pixel) {
  if (canvas is! PdfCanvas) return pixel;
  final m = canvas.getTransform();
  final scale = math.sqrt(m[0] * m[0] + m[1] * m[1]);
  return scale > 0 ? 72 / 600 / scale : 0;
}

/// Desenha [path] com as curvas exatas no PDF, e como um `Path` comum na tela.
void drawGraphPath(Canvas canvas, PdfPath path, Paint paint, {List<double> dash = const []}) {
  // Um traço de tamanho zero não anda, e o leitor de PDF o recusa.
  final dashed = dash.isNotEmpty && dash.every((d) => d >= 0) && dash.any((d) => d > 0);
  if (canvas is PdfCanvas) {
    if (!dashed) return canvas.drawVectorPath(path, paint);
    canvas
      ..save()
      ..writeRaw('[${dash.map((d) => d.toStringAsFixed(3)).join(' ')}] 0 d\n')
      ..drawVectorPath(path, paint)
      ..restore();
    return;
  }
  canvas.drawPath(dashed ? _dashed(path.flutter, dash) : path.flutter, paint);
}

Path _dashed(Path path, List<double> dash) {
  final out = Path();
  for (final metric in path.computeMetrics()) {
    var at = 0.0;
    for (var i = 0; at < metric.length; i++) {
      final length = dash[i % dash.length];
      if (i.isEven) out.addPath(metric.extractPath(at, at + length), Offset.zero);
      at += length;
    }
  }
  return out;
}
