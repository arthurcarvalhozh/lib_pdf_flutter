import 'dart:ui';

/// Junta as caixas de um texto (na ordem do texto) por linha.
///
/// A paginação e a pintura decidem em que página cada linha sai: as duas têm
/// de medir as linhas do mesmo jeito.
List<Rect> textLines(Iterable<TextBox> boxes) {
  final lines = <Rect>[];
  for (final box in boxes) {
    final r = box.toRect();
    if (lines.isNotEmpty && _sameLine(lines.last, r)) {
      lines.last = lines.last.expandToInclude(r);
    } else {
      lines.add(r);
    }
  }
  return lines;
}

bool _sameLine(Rect a, Rect b) =>
    (b.center.dy > a.top && b.center.dy < a.bottom) || (a.center.dy > b.top && a.center.dy < b.bottom);
