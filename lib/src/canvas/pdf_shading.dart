import 'dart:typed_data';

import 'package:flutter/painting.dart';

import '../document/pdf_writer.dart';

/// O gradiente de uma decoração (`BoxDecoration`, `ShapeDecoration`), lido no
/// render object antes da pintura.
///
/// O shader que o Flutter entrega ao canvas (`ui.Gradient`) é opaco: não dá
/// para ler cores nem pontos dele. Por isso o `PdfPaintingContext` avisa o
/// canvas qual gradiente vem a seguir, e o canvas usa este aviso na primeira
/// pintura com shader.
class PdfGradientHint {
  const PdfGradientHint(this.gradient, this.rect, this.textDirection);

  final Gradient gradient;

  /// Retângulo que a decoração passa para `createShader`.
  final Rect rect;
  final TextDirection? textDirection;
}

/// Um gradiente traduzido para um shading do PDF (tipo 2, axial, ou tipo 3,
/// radial).
class PdfShading {
  const PdfShading._(this.dict, this.alpha, this.transform, {this.alphaDict});

  final Map<String, Object> dict;

  /// Opacidade comum a todas as cores (o shading do PDF não tem alfa por cor).
  final double alpha;

  /// Quando as cores têm opacidades diferentes: o mesmo gradiente, com a
  /// opacidade em tons de cinza, para usar como máscara.
  final Map<String, Object>? alphaDict;

  /// `GradientTransform` do Flutter, a aplicar antes do `sh`.
  final Float64List? transform;

  /// Traduz [hint], ou devolve null quando o PDF não tem equivalente direto:
  /// gradiente de varredura e repetição diferente de `clamp`. Nesses casos o
  /// canvas rasteriza.
  static PdfShading? from(PdfGradientHint hint) {
    final g = hint.gradient;
    final dir = hint.textDirection ?? TextDirection.ltr;
    final transform = g.transform?.transform(hint.rect, textDirection: dir)?.storage;
    switch (g) {
      case LinearGradient():
        return linear(
          g.begin.resolve(dir).withinRect(hint.rect),
          g.end.resolve(dir).withinRect(hint.rect),
          g.colors,
          g.stops,
          tileMode: g.tileMode,
          transform: transform,
        );
      case RadialGradient():
        return radial(
          g.center.resolve(dir).withinRect(hint.rect),
          g.radius * hint.rect.shortestSide,
          g.colors,
          g.stops,
          focal: g.focal?.resolve(dir).withinRect(hint.rect),
          focalRadius: g.focalRadius * hint.rect.shortestSide,
          tileMode: g.tileMode,
          transform: transform,
        );
      default:
        return null;
    }
  }

  /// O `ui.Gradient.linear` com os mesmos parâmetros.
  static PdfShading? linear(
    Offset from,
    Offset to,
    List<Color> colors,
    List<double>? stops, {
    TileMode tileMode = TileMode.clamp,
    Float64List? transform,
  }) => _build(2, [from.dx, from.dy, to.dx, to.dy], colors, stops, tileMode, transform);

  /// O `ui.Gradient.radial` com os mesmos parâmetros.
  ///
  /// Com foco, o Flutter usa um gradiente cônico de dois pontos: o círculo do
  /// foco é o começo (t = 0) e o círculo principal, o fim.
  static PdfShading? radial(
    Offset center,
    double radius,
    List<Color> colors,
    List<double>? stops, {
    Offset? focal,
    double focalRadius = 0,
    TileMode tileMode = TileMode.clamp,
    Float64List? transform,
  }) => _build(
    3,
    focal == null
        ? [center.dx, center.dy, 0, center.dx, center.dy, radius]
        : [focal.dx, focal.dy, focalRadius, center.dx, center.dy, radius],
    colors,
    stops,
    tileMode,
    transform,
  );

  static PdfShading? _build(
    int type,
    List<double> coords,
    List<Color> colors,
    List<double>? stops,
    TileMode tileMode,
    Float64List? transform,
  ) {
    if (tileMode != TileMode.clamp || colors.isEmpty) return null;
    final points = _points(colors, stops);
    final alpha = colors.first.a;
    final uniform = colors.every((c) => (c.a - alpha).abs() <= 0.002);
    final function = _function(uniform ? points : _premultiplied(points), (c) => [c.r, c.g, c.b]);
    if (function == null) return null;
    Map<String, Object> dict(String space, Map<String, Object> f) => {
      'ShadingType': type,
      'ColorSpace': PdfName(space),
      'Coords': coords,
      'Function': f,
      'Extend': [true, true],
    };
    return PdfShading._(
      dict('DeviceRGB', function),
      uniform ? alpha : 1,
      transform,
      alphaDict: uniform ? null : dict('DeviceGray', _function(points, (c) => [c.a])!),
    );
  }

  static List<(double, Color)> _points(List<Color> colors, List<double>? stops) {
    final n = colors.length;
    final points = <(double, Color)>[
      for (var i = 0; i < n; i++) ((stops?[i] ?? (n == 1 ? 0.0 : i / (n - 1))).clamp(0.0, 1.0), colors[i]),
    ];
    if (points.first.$1 > 0) points.insert(0, (0, points.first.$2));
    if (points.last.$1 < 1) points.add((1, points.last.$2));
    return points;
  }

  /// O Flutter interpola as cores já multiplicadas pelo alfa: de vermelho
  /// opaco a branco transparente, a cor continua vermelha até sumir. No PDF
  /// cor e opacidade variam em separado, então cada trecho em que as duas
  /// mudam ganha paradas no meio, com a cor que o Flutter daria.
  static List<(double, Color)> _premultiplied(List<(double, Color)> points) {
    const steps = 8;
    final out = <(double, Color)>[];
    for (var i = 0; i + 1 < points.length; i++) {
      final (start, c0) = points[i];
      final (end, c1) = points[i + 1];
      Color at(double t) {
        final a0 = c0.a * (1 - t), a1 = c1.a * t;
        final a = a0 + a1;
        if (a <= 0) return c0.a > 0 ? c0 : c1;
        return Color.from(
          alpha: a,
          red: (c0.r * a0 + c1.r * a1) / a,
          green: (c0.g * a0 + c1.g * a1) / a,
          blue: (c0.b * a0 + c1.b * a1) / a,
        );
      }

      // Nas pontas, o limite da cor: a ponta transparente fica com a cor da
      // outra.
      out.add((start, c0.a <= 0 ? c1 : c0));
      if ((c0.a - c1.a).abs() > 0.002 && c0.a > 0 && c1.a > 0) {
        for (var k = 1; k < steps; k++) {
          out.add((start + (end - start) * k / steps, at(k / steps)));
        }
      }
      out.add((end, c1.a <= 0 ? c0 : c1));
    }
    return out;
  }

  /// Função de cor do shading: uma interpolação linear (tipo 2) por trecho
  /// entre paradas, costuradas por uma função tipo 3. Trechos de largura zero
  /// (troca seca de cor) são descartados: a fronteira entre os vizinhos já
  /// faz a troca.
  static Map<String, Object>? _function(List<(double, Color)> points, List<double> Function(Color c) components) {
    final segments = <(double, Map<String, Object>)>[];
    for (var i = 0; i + 1 < points.length; i++) {
      final (start, c0) = points[i];
      final (end, c1) = points[i + 1];
      if (end - start <= 1e-6) continue;
      segments.add((
        start,
        {
          'FunctionType': 2,
          'Domain': [0, 1],
          'C0': components(c0),
          'C1': components(c1),
          'N': 1,
        },
      ));
    }
    if (segments.isEmpty) return null;
    if (segments.length == 1) return segments.single.$2;
    return {
      'FunctionType': 3,
      'Domain': [0, 1],
      'Functions': [for (final s in segments) s.$2],
      'Bounds': [for (final s in segments.skip(1)) s.$1],
      'Encode': [
        for (final _ in segments) ...[0, 1],
      ],
    };
  }
}
