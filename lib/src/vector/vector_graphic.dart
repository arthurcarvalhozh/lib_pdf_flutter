import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../canvas/pdf_path.dart';
import '../canvas/pdf_shading.dart';

/// Motivo pelo qual um desenho não pode ser pintado em vetor.
class UnsupportedVectorGraphic implements Exception {
  const UnsupportedVectorGraphic(this.reason);
  final String reason;
}

/// Gradiente de um [VectorGraphic], com os parâmetros do `ui.Gradient`.
class VgGradient {
  VgGradient.linear(this.from, Offset this.to, this.colors, this.stops, this.tileMode)
    : radius = 0,
      focal = null,
      transform = null;

  VgGradient.radial(this.from, this.radius, this.focal, this.colors, this.stops, this.tileMode, this.transform)
    : to = null;

  /// Começo do linear ou centro do radial.
  final Offset from;

  /// Fim do linear; null no radial.
  final Offset? to;
  final double radius;
  final Offset? focal;
  final List<Color> colors;
  final List<double>? stops;
  final TileMode tileMode;
  final Float64List? transform;

  ui.Gradient shader(Color Function(Color) map) {
    final mapped = [for (final c in colors) map(c)];
    final end = to;
    return end != null
        ? ui.Gradient.linear(from, end, mapped, stops, tileMode)
        : ui.Gradient.radial(from, radius, mapped, stops, tileMode, transform, focal);
  }

  PdfShading? shading(Color Function(Color) map) {
    final mapped = [for (final c in colors) map(c)];
    final end = to;
    return end != null
        ? PdfShading.linear(from, end, mapped, stops, tileMode: tileMode)
        : PdfShading.radial(from, radius, mapped, stops, focal: focal, tileMode: tileMode, transform: transform);
  }
}

class VgPaint {
  VgPaint({
    required this.color,
    required this.blendMode,
    required this.gradient,
    this.stroke = false,
    this.cap = StrokeCap.butt,
    this.join = StrokeJoin.miter,
    this.miterLimit = 4,
    this.strokeWidth = 0,
  });

  final Color color;
  final BlendMode blendMode;
  final VgGradient? gradient;
  final bool stroke;
  final StrokeCap cap;
  final StrokeJoin join;
  final double miterLimit;
  final double strokeWidth;

  /// Desfoque (`feGaussianBlur`), em sigmas.
  double blurX = 0, blurY = 0;
  bool get hasBlur => blurX > 0 || blurY > 0;

  Paint toPaint(Color Function(Color) map) {
    final paint = Paint()
      ..color = map(color)
      ..blendMode = blendMode;
    if (gradient != null) paint.shader = gradient!.shader(map);
    if (hasBlur) paint.imageFilter = ui.ImageFilter.blur(sigmaX: blurX, sigmaY: blurY);
    if (stroke) {
      paint
        ..style = PaintingStyle.stroke
        ..strokeCap = cap
        ..strokeJoin = join
        ..strokeMiterLimit = miterLimit
        ..strokeWidth = strokeWidth;
    }
    return paint;
  }
}

/// Um comando do desenho.
sealed class VgNode {}

class VgDrawPath extends VgNode {
  VgDrawPath(this.path, this.paint);
  final PdfPath path;
  final VgPaint paint;
}

class VgClip extends VgNode {
  VgClip(this.path);
  final PdfPath path;
  final List<VgNode> children = [];
}

/// Uma camada, com a máscara que a recorta, se houver.
class VgLayer extends VgNode {
  VgLayer(this.paint);
  final VgPaint paint;
  final List<VgNode> children = [];
  List<VgNode>? mask;

  /// A máscara vale pela luminosidade (`<mask>`) ou pelo alfa
  /// (`mask-type: alpha`).
  bool luminosity = true;
}

class VgDrawImage extends VgNode {
  VgDrawImage(this.image, this.rect, this.transform);
  final int image;
  final Rect rect;
  final Float64List? transform;
}

class VgTextPosition extends VgNode {
  VgTextPosition(this.x, this.y, this.dx, this.dy, this.reset, this.transform);
  final double? x, y, dx, dy;
  final bool reset;
  final Float64List? transform;
}

class VgDrawText extends VgNode {
  VgDrawText(this.text, this.families, this.anchor, this.weight, this.size, this.decoration, this.paint);
  final String text;
  final List<String> families;

  /// 0 (começo), 0,5 (meio) ou 1 (fim).
  final double anchor;
  final FontWeight weight;
  final double size;
  final TextDecoration decoration;
  final VgPaint paint;
}

/// Um desenho vetorial lido do formato binário do `vector_graphics`, o que o
/// `flutter_svg` gera ao compilar um SVG.
///
/// O `flutter_svg` pinta com `drawPicture`, que é opaco, mas o widget dele
/// sabe devolver os bytes compilados. A lib os lê aqui, sem depender do
/// pacote.
class VectorGraphic {
  VectorGraphic._(this.size, this.nodes, this.imageData, this.colors, this.families);

  final Size size;
  final List<VgNode> nodes;

  /// Imagens embutidas no SVG, em PNG, JPEG, WebP, GIF ou BMP.
  final Map<int, Uint8List> imageData;

  /// As mesmas imagens, decodificadas por quem carregou o desenho.
  final Map<int, ui.Image> images = {};

  /// Cores usadas, para aplicar o filtro de cor do widget.
  final Set<Color> colors;

  /// Famílias de fonte dos textos.
  final Set<String> families;

  static const _magic = 0x00882d62;
  static const _version = 1;

  /// Se [data] está no formato do `vector_graphics`.
  static bool isVectorGraphic(ByteData data) =>
      data.lengthInBytes >= 5 && data.getUint32(0, Endian.little) == _magic && data.getUint8(4) == _version;

  /// Lê [data]. Lança [UnsupportedVectorGraphic] se o desenho usa algo sem
  /// tradução em vetor: quem chama rasteriza.
  static VectorGraphic parse(ByteData data) {
    if (!isVectorGraphic(data)) throw const UnsupportedVectorGraphic('formato desconhecido');
    try {
      return _Parser(data).run();
    } on UnsupportedVectorGraphic {
      rethrow;
    } on Object {
      throw const UnsupportedVectorGraphic('arquivo inválido');
    }
  }

  void dispose() {
    for (final image in images.values) {
      image.dispose();
    }
    images.clear();
  }
}

class _Parser {
  static const _noId = 65535;

  _Parser(this._data) : _at = 5;

  final ByteData _data;
  int _at;

  var _size = Size.zero;
  final _gradients = <int, VgGradient>{};
  final _paints = <int, VgPaint>{};
  final _paths = <int, PdfPath>{};
  final _positions = <int, VgTextPosition>{};
  final _texts = <int, (String, List<String>, double, FontWeight, double, TextDecoration)>{};
  final _images = <int, Uint8List>{};
  final _colors = <Color>{};
  final _families = <String>{};
  final _root = <VgNode>[];

  /// Listas em que os comandos entram; o topo é a atual. A segunda parte diz
  /// de que camada é a máscara aberta.
  late final _open = <List<VgNode>>[_root];
  final _layers = <VgLayer?>[null];

  VectorGraphic run() {
    while (_at < _data.lengthInBytes) {
      final tag = _u8();
      switch (tag) {
        case 27:
          _path(half: false);
        case 28:
          _fill();
        case 29:
          _stroke();
        case 30:
          _drawPath();
        case 31:
          throw const UnsupportedVectorGraphic('vértices');
        case 37:
          _saveLayer();
        case 38:
          if (_open.length < 2) throw const UnsupportedVectorGraphic('restauração sem camada');
          _open.removeLast();
          _layers.removeLast();
        case 39:
          _linear();
        case 40:
          _radial();
        case 41:
          _size = Size(_f32(), _f32());
        case 42:
          final clip = VgClip(_paths[_u16()]!);
          _open.last.add(clip);
          _push(clip.children, null);
        case 43:
          _mask(luminosity: true);
        case 44:
          _drawText();
        case 45:
          _textConfig();
        case 46:
          _image();
        case 47:
          final id = _u16();
          final rect = Rect.fromLTWH(_f32(), _f32(), _f32(), _f32());
          _open.last.add(VgDrawImage(id, rect, _transform()));
        case 48:
          break; // Começo dos comandos.
        case 49:
          throw const UnsupportedVectorGraphic('preenchimento com padrão (pattern)');
        case 50:
          _position();
        case 51:
          _open.last.add(_positions[_u16()]!);
        case 52:
          _path(half: true);
        case 53:
          final paint = _paints[_u16()]!;
          paint
            ..blurX = _f32()
            ..blurY = _f32();
        default:
          throw UnsupportedVectorGraphic('comando $tag desconhecido');
      }
    }
    return VectorGraphic._(_size, _root, _images, _colors, _families);
  }

  void _push(List<VgNode> children, VgLayer? layer) {
    _open.add(children);
    _layers.add(layer);
  }

  Color _color(int argb) {
    final color = Color(argb);
    _colors.add(color);
    return color;
  }

  void _fill() {
    final color = _color(_u32());
    final blend = BlendMode.values[_u8()];
    final id = _u16(), shader = _u16();
    _paints[id] = VgPaint(color: color, blendMode: blend, gradient: _gradients[shader]);
  }

  void _stroke() {
    final color = _color(_u32());
    final cap = StrokeCap.values[_u8()];
    final join = StrokeJoin.values[_u8()];
    final blend = BlendMode.values[_u8()];
    final miter = _f32(), width = _f32();
    final id = _u16(), shader = _u16();
    _paints[id] = VgPaint(
      color: color,
      blendMode: blend,
      gradient: _gradients[shader],
      stroke: true,
      cap: cap,
      join: join,
      miterLimit: miter,
      strokeWidth: width,
    );
  }

  (List<Color>, List<double>?) _stops() {
    final n = _u16();
    _align(4);
    final colors = [for (var i = 0; i < n; i++) _color(_u32())];
    final m = _u16();
    _align(4);
    final stops = [for (var i = 0; i < m; i++) _f32()];
    return (colors, stops.isEmpty ? null : stops);
  }

  void _linear() {
    final id = _u16();
    final from = Offset(_f32(), _f32()), to = Offset(_f32(), _f32());
    final (colors, stops) = _stops();
    _gradients[id] = VgGradient.linear(from, to, colors, stops, TileMode.values[_u8()]);
  }

  void _radial() {
    final id = _u16();
    final center = Offset(_f32(), _f32());
    final radius = _f32();
    final focal = _u8() == 1 ? Offset(_f32(), _f32()) : null;
    final (colors, stops) = _stops();
    final transform = _transform();
    _gradients[id] = VgGradient.radial(
      center,
      radius,
      // O vector_graphics ignora o foco que coincide com o centro.
      focal == center ? null : focal,
      colors,
      stops,
      TileMode.values[_u8()],
      transform,
    );
  }

  void _path({required bool half}) {
    final path = PdfPath(fillType: PathFillType.values[_u8()]);
    final id = _u16();
    final tags = _bytes(_u32());
    final count = _u32();
    final points = Float64List(count);
    _align(half ? 2 : 4);
    for (var i = 0; i < count; i++) {
      points[i] = half ? _f16() : _f32();
    }
    var j = 0;
    for (final tag in tags) {
      switch (tag) {
        case 0:
          path.moveTo(points[j], points[j + 1]);
          j += 2;
        case 1:
          path.lineTo(points[j], points[j + 1]);
          j += 2;
        case 2:
          path.cubicTo(points[j], points[j + 1], points[j + 2], points[j + 3], points[j + 4], points[j + 5]);
          j += 6;
        case 3:
          path.close();
      }
    }
    _paths[id] = path;
  }

  void _drawPath() {
    final path = _paths[_u16()]!;
    final paint = _paints[_u16()];
    final pattern = _u16();
    if (pattern != _noId) throw const UnsupportedVectorGraphic('preenchimento com padrão (pattern)');
    if (paint != null) _open.last.add(VgDrawPath(path, paint));
  }

  void _saveLayer() {
    final paint = _paints[_u16()]!;
    if (paint.hasBlur) throw const UnsupportedVectorGraphic('filtro numa camada');
    // Máscara por alfa (mask-type: alpha): uma camada dstIn dentro da camada
    // do conteúdo.
    if (paint.blendMode == BlendMode.dstIn && _layers.last != null) {
      _mask(luminosity: false);
      return;
    }
    final layer = VgLayer(paint);
    _open.last.add(layer);
    _push(layer.children, layer);
  }

  void _mask({required bool luminosity}) {
    final layer = _layers.last;
    if (layer == null || layer.mask != null) throw const UnsupportedVectorGraphic('máscara fora de camada');
    layer
      ..mask = []
      ..luminosity = luminosity;
    _push(layer.mask!, null);
  }

  void _image() {
    final id = _u16();
    _u8(); // Formato: o decodificador reconhece sozinho.
    _images[id] = _bytes(_u32());
  }

  void _position() {
    final id = _u16();
    double? value() {
      final v = _f32();
      return v.isNaN ? null : v;
    }

    final x = value(), y = value(), dx = value(), dy = value();
    final reset = _u8() != 0;
    _positions[id] = VgTextPosition(x, y, dx, dy, reset, _transform());
  }

  void _textConfig() {
    final id = _u16();
    final anchor = _f32(), size = _f32();
    final weight = FontWeight.values[_u8()];
    final mask = _u8();
    _u8(); // Estilo da decoração.
    _color(_u32()); // Cor da decoração.
    final family = utf8.decode(_bytes(_u16()));
    final text = utf8.decode(_bytes(_u16()));
    final families = [
      for (final part in family.split(','))
        if (part.trim().replaceAll(RegExp('^["\']|["\']\$'), '').trim() case final f when f.isNotEmpty) f,
    ];
    _families.addAll(families);
    _texts[id] = (
      text,
      families,
      anchor,
      weight,
      size,
      TextDecoration.combine([
        if (mask & 1 != 0) TextDecoration.underline,
        if (mask & 2 != 0) TextDecoration.overline,
        if (mask & 4 != 0) TextDecoration.lineThrough,
      ]),
    );
  }

  void _drawText() {
    final (text, families, anchor, weight, size, decoration) = _texts[_u16()]!;
    final fill = _u16(), stroke = _u16(), pattern = _u16();
    final paint = _paints[fill];
    if (stroke != _noId || pattern != _noId || paint == null || paint.gradient != null) {
      throw const UnsupportedVectorGraphic('texto com contorno, gradiente ou padrão');
    }
    _open.last.add(VgDrawText(text, families, anchor, weight, size, decoration, paint));
  }

  // ------------------------------------------------------------- leitura

  int _u8() => _data.getUint8(_at++);

  int _u16() {
    _at += 2;
    return _data.getUint16(_at - 2, Endian.little);
  }

  int _u32() {
    _at += 4;
    return _data.getUint32(_at - 4, Endian.little);
  }

  double _f32() {
    _at += 4;
    return _data.getFloat32(_at - 4, Endian.little);
  }

  /// Meia precisão (IEEE 754 de 16 bits).
  double _f16() {
    final bits = _u16();
    final sign = bits & 0x8000 == 0 ? 1.0 : -1.0;
    final exponent = bits >> 10 & 0x1F, fraction = bits & 0x3FF;
    if (exponent == 0) return sign * fraction / 16777216; // 2^-24
    final scale = exponent >= 15 ? (1 << (exponent - 15)).toDouble() : 1 / (1 << (15 - exponent));
    return sign * (1 + fraction / 1024) * scale;
  }

  Uint8List _bytes(int length) {
    final list = Uint8List.sublistView(_data, _at, _at + length);
    _at += length;
    return list;
  }

  Float64List? _transform() {
    final n = _u8();
    if (n == 0) return null;
    _align(8);
    final out = Float64List(n);
    for (var i = 0; i < n; i++) {
      out[i] = _data.getFloat64(_at, Endian.little);
      _at += 8;
    }
    return out;
  }

  void _align(int n) {
    final mod = _at % n;
    if (mod != 0) _at += n - mod;
  }
}
