import 'package:flutter/rendering.dart';

import '../canvas/pdf_canvas.dart';
import '../canvas/pdf_path.dart';
import '../pagination/section_layout.dart';
import '../text/pdf_text.dart';
import '../vector/vector_graphic_painter.dart';
import 'pdf_painting_context.dart';

/// Pinta uma página: cabeçalho, pedaços repetidos, conteúdo e rodapé.
class PagePainter {
  PagePainter(this.canvas, this.paragraphs, this.log, this.vectorGraphics);

  final PdfCanvas canvas;
  final PdfParagraphPainter paragraphs;
  final PdfLog log;
  final Map<RenderObject, PdfVectorGraphic> vectorGraphics;

  void paint(SectionLayout layout, int page) {
    final section = layout.section;
    final margin = section.margin;
    final slice = layout.slices[page];
    final pageSize = section.format.size;

    if (layout.header(page) case final header?) _frame(header, Offset(margin.left, margin.top));

    var y = margin.top + layout.headerHeight(page);
    for (final repeat in slice.repeats) {
      final region = repeat.region;
      _window(
        layout,
        area: region,
        lines: (region.top, region.bottom),
        origin: Offset(margin.left, y - region.top),
        clip: Rect.fromLTRB(repeat.left, region.top, repeat.right, region.bottom),
      );
      y += region.height;
    }

    // O começo e o fim do conteúdo não são quebras: o que passa da caixa ali
    // (uma sombra, por exemplo) aparece.
    final first = page == 0, last = page == layout.slices.length - 1;
    final origin = Offset(margin.left, y - slice.start);
    _window(
      layout,
      area: Rect.fromLTRB(
        double.negativeInfinity,
        first ? double.negativeInfinity : slice.start,
        double.infinity,
        last ? double.infinity : slice.end,
      ),
      lines: (slice.lineFrom, slice.lineTo),
      origin: origin,
      clip: Rect.fromLTRB(
        -margin.left,
        first ? -origin.dy : slice.start,
        pageSize.width - margin.left,
        last ? pageSize.height - origin.dy : slice.end,
      ),
    );

    if (layout.footer(page) case final footer?) {
      _frame(footer, Offset(margin.left, section.format.height - margin.bottom - layout.footerHeight(page)));
    }
  }

  void _frame(RenderBox box, Offset offset) {
    canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    PdfPaintingContext(canvas, paragraphs, log, Offset.zero & box.size, vectorGraphics: vectorGraphics)
      ..paintChild(box, Offset.zero)
      ..dispose();
    canvas.restore();
  }

  /// Pinta a [area] do conteúdo, recortada em [clip], com a origem dele em
  /// [origin].
  void _window(
    SectionLayout layout, {
    required Rect area,
    required (double, double) lines,
    required Offset origin,
    required Rect clip,
  }) {
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..clipVectorPath(_clipPath(layout, clip));
    canvas.lineBand = (lines.$1 + origin.dy, lines.$2 + origin.dy);
    PdfPaintingContext(
        canvas,
        paragraphs,
        log,
        Offset.zero & layout.root.size,
        vectorGraphics: vectorGraphics,
        window: PdfPaintWindow(area, layout.strip.extents),
      )
      ..paintChild(layout.root, Offset.zero)
      ..dispose();
    canvas
      ..lineBand = null
      ..restore();
  }

  /// [clip] mais a metade de fora das linhas de tabela que caem na quebra: a
  /// linha sai inteira nas duas páginas.
  PdfPath _clipPath(SectionLayout layout, Rect clip) {
    final path = PdfPath();
    void add(Rect r) => path
      ..moveTo(r.left, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..close();

    add(clip);
    for (final rule in layout.strip.rules) {
      if ((rule.y - clip.top).abs() > 0.05 && (rule.y - clip.bottom).abs() > 0.05) continue;
      final r = Rect.fromLTRB(rule.left, rule.y - rule.halfWidth, rule.right, rule.y + rule.halfWidth);
      if (r.right > clip.left && r.left < clip.right) add(r);
    }
    return path;
  }
}
