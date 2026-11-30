import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart' show ScrollbarPainter;

import '../charts/line_graph.dart';
import '../text/text_lines.dart';
import '../widgets/flow_control.dart';

/// Um trecho vertical que a quebra de página não deve cortar.
class StripHold {
  const StripHold(this.top, this.bottom, this.level, {this.isLine = false});

  /// Linhas órfãs: as duas primeiras e as duas últimas de um parágrafo.
  static const orphan = 0;

  /// Título e o começo do conteúdo dele; as duas primeiras linhas da tabela.
  static const title = 1;

  /// A borda de uma caixa pintada e o primeiro (ou último) pedaço dela, e o
  /// `KeepWithNext`.
  static const edge = 2;

  /// `KeepTogether`, linha de tabela, cabeçalho repetido.
  static const block = 3;

  /// Linha de texto, imagem, desenho.
  static const ink = 4;

  final double top;
  final double bottom;

  /// Quanto resiste: os níveis menores cedem primeiro.
  final int level;
  final bool isLine;

  double get height => bottom - top;
}

/// Uma linha de texto.
class StripLine {
  const StripLine(this.top, this.bottom, this.center);
  final double top;
  final double bottom;

  /// Meio da linha. É ele que diz em que página ela é pintada.
  final double center;
}

/// Um pedaço ([region]) repetido no topo das páginas que começam depois dele
/// e antes de [scopeBottom].
class StripRepeat {
  const StripRepeat(this.region, this.scopeBottom, {required this.left, required this.right});
  final Rect region;

  /// Até onde vão, dos lados, as caixas pintadas em volta: o fundo e a borda
  /// delas acompanham o pedaço repetido.
  final double left;
  final double right;
  final double scopeBottom;
}

/// Linha entre duas linhas de tabela. O Flutter a pinta centrada na divisa:
/// numa quebra ali, metade dela ficaria fora de cada página.
class StripRule {
  const StripRule(this.y, this.left, this.right, this.halfWidth);
  final double y;
  final double left;
  final double right;
  final double halfWidth;
}

/// O conteúdo de um `MultiPage`, medido como uma faixa contínua: onde está
/// cada coisa e o que resiste a ser cortado.
class ContentStrip {
  ContentStrip._(this.height);

  /// Analisa a árvore já medida abaixo de [root].
  ///
  /// [colored] são os render objects dos `ColoredBox` (a classe deles é
  /// privada). [pageHeight] é a altura útil de uma página, e [baseFontSize] o
  /// tamanho do texto padrão, para reconhecer títulos; null não os procura.
  factory ContentStrip.measure(
    RenderBox root, {
    required Set<RenderObject> colored,
    required double pageHeight,
    double? baseFontSize,
  }) {
    final strip = ContentStrip._(root.size.height);
    _StripBuilder(strip, colored, pageHeight, baseFontSize).build(root);
    return strip;
  }

  /// Altura da faixa, com os espaços em branco do fim.
  final double height;

  /// Até onde há algo pintado.
  double inkBottom = 0;

  final List<StripHold> holds = [];
  final List<StripLine> lines = [];
  final List<StripRepeat> repeats = [];
  final List<StripRule> rules = [];

  /// Onde há `PageBreak`.
  final List<double> forcedBreaks = [];

  /// Área que cada render object e os descendentes dele ocupam, inclusive
  /// fora da caixa dele (um `Positioned` para fora do `Stack`, por exemplo).
  final Map<RenderObject, Rect> extents = Map.identity();

  /// Topo de tudo o que é pintado.
  final List<double> _inkTops = [];

  /// Caixas pintadas (com cor ou borda) que podem passar de uma página.
  final List<(double, double)> _boxes = [];

  static const _eps = 0.05;

  /// Onde começa a página depois de uma quebra em [y]: pula o espaço em branco
  /// até o próximo conteúdo, que no topo da página não separa nada. Null se
  /// não há mais nada.
  double? nextInk(double y) {
    final i = _firstAtLeast(_inkTops, y - _eps);
    if (i == _inkTops.length) return inkBottom > y + _eps ? y : null;
    final top = math.max(_inkTops[i], y);
    // O fim de uma caixa (o espaço interno e a borda de baixo) também é
    // conteúdo.
    for (final (t, b) in _boxes) {
      if (t < y - _eps && b > y + _eps && b < top) return y;
    }
    return top;
  }

  /// O primeiro `PageBreak` depois de [y] que tem conteúdo depois dele.
  double? forcedBreakAfter(double y) {
    final i = _firstAtLeast(forcedBreaks, y + _eps);
    return i < forcedBreaks.length && forcedBreaks[i] < inkBottom - _eps ? forcedBreaks[i] : null;
  }

  /// Os pedaços a repetir no topo de uma página que começa em [y].
  List<StripRepeat> repeatsAt(double y) => [
    for (final r in repeats)
      if (r.region.bottom <= y + _eps && r.scopeBottom > y + _eps) r,
  ];

  static int _firstAtLeast(List<double> sorted, double value) {
    var low = 0, high = sorted.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (sorted[mid] < value) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }
}

/// O que há de pintado numa subárvore, do ponto de vista da quebra.
class _Ink {
  _Ink(this.top, this.firstBottom, this.lastTop, this.bottom, {this.keepFrom, this.title, this.neutral = false});

  _Ink.atom(double top, double bottom, {bool neutral = false}) : this(top, bottom, top, bottom, neutral: neutral);

  /// O conjunto de vários, na ordem em que aparecem ou lado a lado.
  factory _Ink.of(Iterable<_Ink> parts) {
    var result = _Ink(double.infinity, double.infinity, -double.infinity, -double.infinity, neutral: true);
    double? title;
    var titled = true;
    for (final p in parts) {
      result = _Ink(
        math.min(result.top, p.top),
        math.min(result.firstBottom, p.firstBottom),
        math.max(result.lastTop, p.lastTop),
        math.max(result.bottom, p.bottom),
        neutral: result.neutral && p.neutral,
      );
      if (p.neutral) continue;
      if (p.title == null) titled = false;
      title = math.max(title ?? 0, p.title ?? 0);
    }
    return result..title = titled ? title : null;
  }

  final double top;

  /// Fim do primeiro pedaço que não se corta, e começo do último.
  double firstBottom;
  double lastTop;
  final double bottom;

  /// Começo do que tem de ficar com o que vier depois (`KeepWithNext`).
  double? keepFrom;

  /// Se tudo nele é título, o tamanho da letra.
  double? title;

  /// Ícone ou desenho pequeno: não diz se é título ou não.
  final bool neutral;

  double get height => bottom - top;

  /// Passa a valer como um pedaço só.
  void seal(double top, double bottom) {
    firstBottom = math.max(firstBottom, bottom);
    lastTop = math.min(lastTop, top);
  }
}

/// Onde um `RepeatOnEachPage` vale: a `Column` ou a `Table` mais próxima.
class _Scope {
  _Scope.column() : table = false;
  _Scope.table() : table = true;

  final bool table;

  /// Linha da tabela sendo percorrida.
  int row = 0;
  final Set<int> headerRows = {};
  final List<Rect> regions = [];
}

class _StripBuilder {
  _StripBuilder(this.strip, this.colored, this.pageHeight, this.baseFontSize);

  final ContentStrip strip;
  final Set<RenderObject> colored;
  final double pageHeight;
  final double? baseFontSize;

  final List<_Scope> _scopes = [];

  /// Caixas pintadas em volta do que está sendo percorrido.
  final List<Rect> _around = [];
  final Set<double> _inkTops = {};

  static const _eps = ContentStrip._eps;

  /// Altura máxima de um título e de um desenho que pode acompanhá-lo.
  static const _titleHeight = 80.0;
  static const _iconHeight = 40.0;

  void build(RenderBox root) {
    final ink = _walk(root, Matrix4.identity(), Rect.largest);
    strip
      ..inkBottom = ink?.bottom ?? 0
      ..holds.sort((a, b) => a.top.compareTo(b.top))
      ..repeats.sort((a, b) => a.region.top.compareTo(b.region.top))
      ..forcedBreaks.sort()
      .._inkTops.addAll(_inkTops.toList()..sort());
  }

  void _hold(double top, double bottom, int level, {bool isLine = false}) {
    if (bottom - top > 0.5) strip.holds.add(StripHold(top, bottom, level, isLine: isLine));
  }

  void _repeat(Rect region, double scopeBottom) {
    var left = region.left, right = region.right;
    for (final box in _around) {
      left = math.min(left, box.left);
      right = math.max(right, box.right);
    }
    strip.repeats.add(StripRepeat(region, scopeBottom, left: left, right: right));
  }

  _Ink _atom(Rect box) {
    _hold(box.top, box.bottom, StripHold.ink);
    _inkTops.add(box.top);
    return _Ink.atom(box.top, box.bottom, neutral: box.height <= _iconHeight);
  }

  _Ink? _walk(RenderObject node, Matrix4 m, Rect clip) {
    if (node is RenderOffstage && node.offstage) return null;
    var box = node is RenderBox && node.hasSize ? MatrixUtils.transformRect(m, Offset.zero & node.size) : null;
    var extent = box;
    if (box != null) box = _clipTo(box, clip);
    if (node is RenderPageBreak) {
      if (box != null) strip.forcedBreaks.add(box.top);
      return null;
    }

    final scope = node is RenderTable
        ? _Scope.table()
        : _isColumn(node)
        ? _Scope.column()
        : null;
    if (scope != null) _scopes.add(scope);
    final around = box != null && (node is RenderTable || _hasPainter(node) || _hasBackground(node));
    if (around) _around.add(box);

    var hasChildren = false;
    final children = <(RenderObject, _Ink)>[];
    node.visitChildren((child) {
      // Os de um campo de texto são o cursor e a seleção.
      if (node is RenderEditable) return;
      if (node is RenderIndexedStack && !_isShown(node, child)) return;
      hasChildren = true;
      final childMatrix = m.clone();
      node.applyPaintTransform(child, childMatrix);
      // Zerada: o Flutter não pinta o filho (um FittedBox vazio, por exemplo).
      if (childMatrix.storage[0] == 0 && childMatrix.storage[1] == 0) return;
      final childClip = node.describeApproximatePaintClip(child);
      if (scope != null && scope.table) scope.row = (child.parentData! as TableCellParentData).y ?? 0;
      final ink = _walk(
        child,
        childMatrix,
        childClip == null ? clip : clip.intersect(MatrixUtils.transformRect(m, childClip)),
      );
      if (ink != null) children.add((child, ink));
      if (strip.extents[child] case final rect?) extent = extent?.expandToInclude(rect) ?? rect;
    });

    if (extent != null) strip.extents[node] = _clipTo(extent!, clip) ?? Rect.zero;
    if (scope != null) _scopes.removeLast();
    if (around) _around.removeLast();
    // Fora do recorte: não aparece.
    if (node is RenderBox && box == null) return children.isEmpty ? null : _Ink.of(children.map((c) => c.$2));

    if (node is RenderParagraph) {
      return _text(
        node.text,
        node.getBoxesForSelection,
        m,
        clip,
        box!,
        clipped: node.overflow != TextOverflow.visible,
        title: (text) => _titleSize(text, node.textScaler),
      );
    }
    if (node is RenderEditable) {
      final text = node.text;
      if (text == null) return null;
      return _text(text, node.getBoxesForSelection, m, clip, box!, clipped: true, title: (_) => null);
    }
    if (node is RenderTable) return _table(node, m, scope!, children);
    if (scope != null) return _column(scope, children);

    final ink = children.isEmpty ? null : _Ink.of(children.map((c) => c.$2));
    if (children.isNotEmpty) {
      final keeps = [for (final (_, c) in children) ?c.keepFrom];
      if (keeps.isNotEmpty) ink!.keepFrom = keeps.reduce(math.min);
    }
    if (box == null || box.height < 0.01) return ink;

    if (_drawsItself(node, hasChildren)) {
      final atom = _atom(box);
      return ink == null ? atom : _Ink.of([ink, atom])
        ..keepFrom = ink?.keepFrom;
    }
    if (_hasBackground(node)) {
      if (ink == null) return _atom(box);
      // A caixa pode passar de uma página, mas não deixando só a borda dela
      // (e o espaço interno) de um lado da quebra.
      _hold(box.top, ink.firstBottom, StripHold.edge);
      _hold(ink.lastTop, box.bottom, StripHold.edge);
      _inkTops.add(box.top);
      strip._boxes.add((box.top, box.bottom));
      return _Ink(
        math.min(box.top, ink.top),
        ink.firstBottom,
        ink.lastTop,
        math.max(box.bottom, ink.bottom),
        keepFrom: ink.keepFrom,
        title: ink.title,
        neutral: ink.neutral,
      );
    }
    if (ink == null) return null;
    if (node is RenderKeepTogether) {
      _hold(box.top, box.bottom, StripHold.block);
      _inkTops.add(box.top);
      if (box.height <= pageHeight) ink.seal(box.top, box.bottom);
    } else if (node is RenderKeepWithNext) {
      ink.keepFrom = math.min(ink.keepFrom ?? double.infinity, ink.top);
    } else if (node is RenderRepeatOnEachPage && _scopes.isNotEmpty) {
      final target = _scopes.last;
      if (target.table) {
        target.headerRows.add(target.row);
      } else {
        target.regions.add(box);
      }
    }
    return ink;
  }

  static Rect? _clipTo(Rect rect, Rect clip) {
    final r = rect.intersect(clip);
    return r.width < 0 || r.height < 0 ? null : r;
  }

  static bool _isShown(RenderIndexedStack stack, RenderObject child) {
    final index = stack.index;
    if (index == null) return false;
    var i = 0;
    RenderObject? shown;
    stack.visitChildren((c) {
      if (i++ == index) shown = c;
    });
    return identical(child, shown);
  }

  /// Filhos um embaixo do outro.
  static bool _isColumn(RenderObject node) => switch (node) {
    RenderFlex() => node.direction == Axis.vertical,
    RenderListBody() => axisDirectionToAxis(node.axisDirection) == Axis.vertical,
    RenderSliverMultiBoxAdaptor() => node.constraints.axis == Axis.vertical,
    _ => false,
  };

  /// O que pinta por conta própria, e que a lib não tem como dividir: imagem,
  /// `CustomPaint`, gráfico, SVG.
  static bool _drawsItself(RenderObject node, bool hasChildren) {
    if (node is RenderImage || node is RenderLineGraph) return true;
    if (node is RenderCustomPaint) return _hasPainter(node);
    if (hasChildren) return false;
    // Uma folha que não é só um espaço (SizedBox, Padding) desenha algo.
    return node is RenderBox && node is! RenderObjectWithChildMixin && node is! ContainerRenderObjectMixin;
  }

  /// Se o `CustomPaint` desenha algo. A borda de um `Material` (e do `Card`)
  /// não conta: é uma caixa, como a do `Container`. A barra de rolagem também
  /// não: no PDF não há o que rolar.
  static bool _hasPainter(RenderObject node) =>
      node is RenderCustomPaint &&
      [node.painter, node.foregroundPainter].any((p) => p != null && p is! ScrollbarPainter && _shapeOf(p) == null);

  /// A forma que o `Material` manda um `CustomPaint` contornar. A classe do
  /// pintor é privada: reconhece pelo que ele oferece (o `--obfuscate` troca o
  /// nome dos dois lados).
  static ShapeBorder? _shapeOf(CustomPainter painter) {
    if (_notShape.contains(painter.runtimeType)) return null;
    try {
      final Object? border = (painter as dynamic).border;
      if (border is ShapeBorder) return border;
    } on NoSuchMethodError {
      // Um pintor qualquer.
    }
    _notShape.add(painter.runtimeType);
    return null;
  }

  static final Set<Type> _notShape = {};

  static bool _hasOutline(RenderCustomPaint node) => [node.painter, node.foregroundPainter].any((p) {
    final shape = p == null ? null : _shapeOf(p);
    if (shape == null) return false;
    return shape is! OutlinedBorder || shape.side.style != BorderStyle.none;
  });

  bool _hasBackground(RenderObject node) => switch (node) {
    RenderCustomPaint() => _hasOutline(node),
    RenderDecoratedBox(:final decoration) => switch (decoration) {
      BoxDecoration(:final color, :final image, :final border, :final gradient, :final boxShadow) =>
        (color != null && color.a > 0) ||
            image != null ||
            (border != null && !_noBorder(border)) ||
            gradient != null ||
            (boxShadow?.isNotEmpty ?? false),
      _ => true,
    },
    RenderPhysicalModel(:final color, :final elevation) => color.a > 0 || elevation > 0,
    RenderPhysicalShape(:final color, :final elevation) => color.a > 0 || elevation > 0,
    _ => colored.contains(node),
  };

  static bool _noBorder(BoxBorder border) =>
      border is Border &&
      [border.top, border.right, border.bottom, border.left].every((s) => s.style == BorderStyle.none);

  // ------------------------------------------------------------------ coluna

  _Ink? _column(_Scope scope, List<(RenderObject, _Ink)> children) {
    if (children.isEmpty) return null;
    final inks = [for (final (_, ink) in children) ink]..sort((a, b) => a.top.compareTo(b.top));
    for (var i = 0; i + 1 < inks.length; i++) {
      final ink = inks[i], next = inks[i + 1];
      if (ink.keepFrom case final from?) _hold(from, next.firstBottom, StripHold.edge);
      // Um título seguido de outro do mesmo tamanho é uma lista, ou a última
      // linha de uma seção.
      final title = ink.title, nextTitle = next.title;
      if (title != null && ink.height <= _titleHeight && (nextTitle == null || title > nextTitle + 0.1)) {
        _hold(ink.top, next.firstBottom, StripHold.title);
      }
    }
    final all = _Ink.of(inks)..keepFrom = inks.last.keepFrom;
    final regions = scope.regions..sort((a, b) => a.top.compareTo(b.top));
    for (var i = 0; i < regions.length; i++) {
      final region = regions[i];
      // Vale até o próximo, se ele não vier logo abaixo.
      var bottom = all.bottom;
      var edge = region.bottom;
      for (final other in regions.skip(i + 1)) {
        if (other.top > edge + _eps) {
          bottom = other.top;
          break;
        }
        edge = other.bottom;
      }
      _repeat(region, bottom);
      for (final next in inks) {
        if (next.top < region.bottom - _eps) continue;
        _hold(region.top, next.firstBottom, StripHold.block);
        break;
      }
    }
    return all;
  }

  // ------------------------------------------------------------------ tabela

  _Ink? _table(RenderTable table, Matrix4 m, _Scope scope, List<(RenderObject, _Ink)> cells) {
    if (table.rows == 0 || table.columns == 0) return null;
    final byRow = List.generate(table.rows, (_) => <_Ink>[]);
    for (final (cell, ink) in cells) {
      final y = (cell.parentData! as TableCellParentData).y;
      if (y != null && y < byRow.length) byRow[y].add(ink);
    }
    final rects = [for (var r = 0; r < table.rows; r++) MatrixUtils.transformRect(m, table.getRowBox(r))];
    final rows = <_Ink>[];
    for (var r = 0; r < table.rows; r++) {
      final rect = rects[r];
      _inkTops.add(rect.top);
      _hold(rect.top, rect.bottom, StripHold.block);
      final inside = byRow[r].isEmpty ? null : _Ink.of(byRow[r]);
      final row = inside == null
          ? _Ink.atom(rect.top, rect.bottom)
          : _Ink(rect.top, inside.firstBottom, inside.lastTop, math.max(rect.bottom, inside.bottom));
      if (inside != null) {
        _hold(rect.top, inside.firstBottom, StripHold.edge);
        _hold(inside.lastTop, rect.bottom, StripHold.edge);
      }
      if (rect.height <= pageHeight) row.seal(rect.top, rect.bottom);
      rows.add(row);
    }
    if (rows.length > 1) _hold(rows[0].top, rows[1].firstBottom, StripHold.title);

    final headers = scope.headerRows.where((r) => r < rows.length).toList()..sort();
    // As linhas de cabeçalho do começo valem para a tabela toda; as do meio,
    // até a próxima do meio.
    var leading = 0;
    while (headers.contains(leading)) {
      leading++;
    }
    for (final r in headers) {
      var bottom = rects.last.bottom;
      if (r >= leading) {
        for (final other in headers) {
          if (other > r && !headers.contains(other - 1)) {
            bottom = rects[other].top;
            break;
          }
        }
      }
      _repeat(rects[r], bottom);
      if (r + 1 < rows.length) _hold(rects[r].top, rows[r + 1].firstBottom, StripHold.block);
    }

    final rule = table.border?.horizontalInside;
    if (rule != null && rule.style != BorderStyle.none) {
      final half = math.max(rule.width, 0.1) / 2 * m.storage[5].abs();
      for (var r = 1; r < rects.length; r++) {
        strip.rules.add(StripRule(rects[r].top, rects[r].left, rects[r].right, half));
      }
    }
    return _Ink.of(rows);
  }

  // ------------------------------------------------------------------- texto

  /// As linhas de um texto: um parágrafo ou um campo de texto.
  _Ink? _text(
    InlineSpan text,
    List<TextBox> Function(TextSelection) boxesFor,
    Matrix4 m,
    Rect clip,
    Rect box, {
    required bool clipped,
    required double? Function(InlineSpan text) title,
  }) {
    final s = m.storage;
    // Girado ou espelhado: as linhas não ficam uma embaixo da outra.
    if (s[1].abs() > 1e-6 || s[4].abs() > 1e-6 || s[5] <= 0) return box.height < 0.01 ? null : _atom(box);
    final length = text.toPlainText(includeSemanticsLabels: false).length;
    final boxes = textLines(boxesFor(TextSelection(baseOffset: 0, extentOffset: length)));
    // O meio é o da linha inteira, mesmo que ela apareça só em parte: é por
    // ele que o pintor decide.
    final rects = <Rect>[];
    final centers = <double>[];
    for (final line in boxes) {
      final whole = MatrixUtils.transformRect(m, line);
      var r = _clipTo(whole, clip);
      if (r != null && clipped) r = _clipTo(r, box);
      if (r == null || r.height < 0.01) continue;
      rects.add(r);
      centers.add(whole.center.dy);
    }
    if (rects.isEmpty) return null;

    // Entrelinha apertada: as caixas se sobrepõem, e a divisa é o meio.
    final tops = [for (final r in rects) r.top];
    final bottoms = [for (final r in rects) r.bottom];
    for (var i = 1; i < rects.length; i++) {
      if (tops[i] < bottoms[i - 1]) tops[i] = bottoms[i - 1] = (tops[i] + bottoms[i - 1]) / 2;
    }
    for (var i = 0; i < rects.length; i++) {
      strip.lines.add(StripLine(tops[i], bottoms[i], centers[i]));
      _hold(tops[i], bottoms[i], StripHold.ink, isLine: true);
      _inkTops.add(tops[i]);
    }
    final last = rects.length - 1;
    if (last > 0) {
      _hold(tops[0], bottoms[1], StripHold.orphan, isLine: true);
      _hold(tops[last - 1], bottoms[last], StripHold.orphan, isLine: true);
    }
    final plain = text.toPlainText(includeSemanticsLabels: false, includePlaceholders: false).trim();
    return _Ink(
      tops[0],
      bottoms[0],
      tops[last],
      bottoms[last],
      title: rects.length <= 2 ? title(text) : null,
      neutral: plain.isNotEmpty && plain.runes.every((c) => (c >= 0xE000 && c <= 0xF8FF) || c >= 0xF0000),
    );
  }

  /// O tamanho da letra, se o texto inteiro é título.
  double? _titleSize(InlineSpan text, TextScaler scaler) {
    final base = baseFontSize;
    if (base == null) return null;
    double? size;
    var title = true;
    void visit(InlineSpan span, TextStyle inherited) {
      final style = inherited.merge(span.style);
      if (span is! TextSpan) return;
      if (span.text?.trim().isNotEmpty ?? false) {
        final fontSize = scaler.scale(style.fontSize ?? 14);
        if ((style.fontWeight?.value ?? 400) < 600 && fontSize < base * 1.2) title = false;
        size = math.max(size ?? 0, fontSize);
      }
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child, style);
      }
    }

    visit(text, const TextStyle());
    return title ? size : null;
  }
}
