import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../canvas/pdf_canvas.dart';
import '../text/pdf_text.dart';
import 'vector_graphic.dart';

/// Um [VectorGraphic] como um widget o mostra: com o filtro de cor e a
/// opacidade do widget.
class PdfVectorGraphic {
  const PdfVectorGraphic(
    this.graphic, {
    this.colorFilter,
    this.filteredColors = const {},
    this.opacity = 1,
    this.clip = true,
  });

  final VectorGraphic graphic;

  /// Filtro de cor do widget, só para as imagens embutidas.
  final ColorFilter? colorFilter;

  /// Cada cor do desenho depois do filtro (o `ColorFilter` é opaco, então
  /// quem carregou o desenho o aplicou a cada cor).
  final Map<Color, Color> filteredColors;
  final double opacity;

  /// Cortar no viewBox (`clipViewbox`).
  final bool clip;
}

/// Pinta um [VectorGraphic] no [PdfCanvas], com os segmentos exatos.
class VectorGraphicPainter {
  VectorGraphicPainter(this._canvas, this._paragraphs, this._context, this._vector);

  final PdfCanvas _canvas;
  final PdfParagraphPainter _paragraphs;
  final PaintingContext _context;
  final PdfVectorGraphic _vector;

  /// Dentro de uma máscara o filtro não vale: ele age no resultado, e a
  /// máscara só define onde o resultado aparece.
  var _inMask = false;

  Color _map(Color c) => _inMask ? c : _vector.filteredColors[c] ?? c;

  // Posição do texto, como a caneta do SVG. Os trechos de uma mesma linha
  // ancorada são pintados juntos, quando se conhece a largura total.
  double? _penX;
  double _penY = 0;
  Float64List? _textTransform;
  final List<(TextPainter, double, double, Float64List?)> _chunk = [];
  double _chunkOrigin = 0, _chunkAdvance = 0, _chunkAnchor = 0;

  void paint(Offset offset) {
    if (_vector.opacity <= 0) return;
    final size = _vector.graphic.size;
    _canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    if (_vector.clip) _canvas.clipRect(Offset.zero & size);
    if (_vector.opacity < 1) _canvas.beginGroup(alpha: _vector.opacity);
    _nodes(_vector.graphic.nodes);
    _flushText();
    if (_vector.opacity < 1) _canvas.endGroup();
    _canvas.restore();
  }

  void _nodes(List<VgNode> nodes) {
    for (final node in nodes) {
      switch (node) {
        case VgDrawPath():
          _canvas.drawVectorPath(node.path, node.paint.toPaint(_map), shading: node.paint.gradient?.shading(_map));
        case VgClip():
          _canvas
            ..save()
            ..clipVectorPath(node.path);
          _nodes(node.children);
          _canvas.restore();
        case VgLayer():
          _layer(node);
        case VgDrawImage():
          _image(node);
        case VgTextPosition():
          _position(node);
        case VgDrawText():
          _text(node);
      }
    }
  }

  void _layer(VgLayer layer) {
    final mask = layer.mask;
    if (mask == null) {
      _canvas.saveLayer(
        null,
        Paint()
          ..color = layer.paint.color
          ..blendMode = layer.paint.blendMode,
      );
      _nodes(layer.children);
      _canvas.restore();
      return;
    }
    _canvas.drawMasked(
      alpha: layer.paint.color.a,
      blendMode: layer.paint.blendMode,
      luminosity: layer.luminosity,
      content: () => _nodes(layer.children),
      mask: () {
        final outer = _inMask;
        _inMask = true;
        _nodes(mask);
        _inMask = outer;
      },
    );
  }

  void _image(VgDrawImage node) {
    final image = _vector.graphic.images[node.image];
    if (image == null) return;
    final paint = Paint()..filterQuality = FilterQuality.medium;
    if (!_inMask) paint.colorFilter = _vector.colorFilter;
    _canvas.save();
    if (node.transform != null) _canvas.transform(node.transform!);
    _canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      node.rect,
      paint,
    );
    _canvas.restore();
  }

  void _position(VgTextPosition p) {
    if (p.reset || p.x != null || p.y != null) _flushText();
    if (p.reset) {
      _penX = 0;
      _penY = 0;
    }
    _penX = p.x ?? _penX;
    _penY = p.y ?? _penY;
    if (p.dx != null) _penX = (_penX ?? 0) + p.dx!;
    if (p.dy != null) _penY += p.dy!;
    _textTransform = p.transform;
  }

  void _text(VgDrawText node) {
    final x = _penX ?? 0;
    if (_chunk.isNotEmpty && node.anchor != _chunkAnchor) _flushText();
    if (_chunk.isEmpty) {
      _chunkOrigin = x;
      _chunkAnchor = node.anchor;
      _chunkAdvance = 0;
    } else {
      _chunkAdvance = x - _chunkOrigin;
    }
    final painter = TextPainter(
      text: TextSpan(
        text: node.text,
        style: TextStyle(
          fontFamily: node.families.firstOrNull ?? _paragraphs.fonts.defaultFamily,
          fontFamilyFallback: node.families.length > 1 ? node.families.sublist(1) : null,
          fontSize: node.size,
          fontWeight: node.weight,
          color: _map(node.paint.color),
          decoration: node.decoration,
        ),
      ),
      textAlign: TextAlign.left,
      textDirection: ui.TextDirection.ltr,
    )..layout();
    _chunk.add((painter, _chunkAdvance, _penY, _textTransform));
    _chunkAdvance += painter.width;
    _penX = x + painter.width;
  }

  void _flushText() {
    final start = _chunkOrigin - _chunkAdvance * _chunkAnchor;
    for (final (painter, advance, y, transform) in _chunk) {
      final baseline = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      final paragraph = RenderParagraph(
        painter.text!,
        textAlign: TextAlign.left,
        textDirection: ui.TextDirection.ltr,
        softWrap: false,
        overflow: TextOverflow.visible,
      )..layout(const BoxConstraints());
      if (transform != null) {
        _canvas
          ..save()
          ..transform(transform);
      }
      _paragraphs.paint(paragraph, Offset(start + advance, y - baseline), _canvas, _context);
      if (transform != null) _canvas.restore();
      paragraph.dispose();
      painter.dispose();
    }
    _chunk.clear();
    _chunkAdvance = 0;
    _chunkAnchor = 0;
  }
}
