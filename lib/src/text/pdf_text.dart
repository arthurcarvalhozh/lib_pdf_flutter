// O RenderParagraph é pintado à mão aqui; quando nenhuma fonte embutível tem
// algum caractere, ele é pintado pelo próprio Flutter num PaintingContext de
// verdade (construtor @protected) e entra como imagem.
// ignore_for_file: invalid_use_of_protected_member

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../canvas/pdf_canvas.dart';
import 'text_lines.dart';
import 'truetype.dart';

/// Fonte escolhida para um caractere, com o que o Flutter sintetiza quando a
/// família não tem a variante pedida.
class PdfFontChoice {
  const PdfFontChoice(this.font, {this.syntheticItalic = false});
  final PdfEmbeddedFont font;

  /// Itálico pedido, mas a face é reta: o Flutter inclina o glifo.
  final bool syntheticItalic;
}

/// Liga o nome da família do `TextStyle` aos bytes da fonte.
///
/// As fontes vêm de dois lugares: as registradas no `PdfDocument` e as
/// declaradas no `pubspec.yaml` do app (lidas do `FontManifest.json` quando
/// o texto pede uma família ainda não registrada).
class PdfFontRegistry {
  PdfFontRegistry(this.resources, this.log);

  final PdfResources resources;
  final PdfLog log;
  final Map<String, List<PdfEmbeddedFont>> _families = {};
  final List<PdfEmbeddedFont> _all = [];
  final Set<String> _lookedUp = {};
  Map<String, List<String>>? _manifest;

  /// Família do texto sem `fontFamily` (a do estilo padrão do documento).
  String? defaultFamily;

  bool get isEmpty => _all.isEmpty;

  /// Registra uma fonte, com o peso e o itálico gravados no arquivo. Devolve
  /// falso, com aviso, se ela não puder ser embutida (por exemplo, fonte
  /// variável CFF2).
  bool register(String family, Uint8List bytes, {int faceIndex = 0}) {
    final TrueTypeFont parsed;
    try {
      parsed = TrueTypeFont(bytes, faceIndex: faceIndex);
    } on FormatException catch (e) {
      log.add('fonte "$family" não embutida: ${e.message}');
      return false;
    } on RangeError {
      log.add('fonte "$family" não embutida: arquivo TrueType inválido');
      return false;
    }
    final font = PdfEmbeddedFont(
      parsed,
      'F${resources.fonts.length + 1}',
      weight: parsed.weightClass,
      italic: parsed.isItalic,
    );
    resources.fonts[font.resourceName] = font;
    (_families[family] ??= []).add(font);
    _all.add(font);
    return true;
  }

  /// Carrega do `FontManifest.json` de [bundle] as [families] que ainda não
  /// foram registradas. Famílias fora do manifesto ficam como estão.
  Future<void> loadFromManifest(Iterable<String> families, AssetBundle bundle) async {
    final missing = families.where((f) => !_families.containsKey(f) && _lookedUp.add(f)).toList();
    if (missing.isEmpty) return;
    final manifest = _manifest ??= await _readManifest(bundle);
    for (final family in missing) {
      for (final asset in manifest[family] ?? const <String>[]) {
        final data = await bundle.load(asset);
        register(family, data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      }
    }
  }

  static Future<Map<String, List<String>>> _readManifest(AssetBundle bundle) async {
    final Object? json;
    try {
      json = jsonDecode(await bundle.loadString('FontManifest.json'));
    } on Object {
      return const {};
    }
    return {
      if (json is List)
        for (final entry in json.whereType<Map<String, Object?>>())
          if (entry['family'] case final String family)
            family: [
              for (final font in (entry['fonts'] as List? ?? const []).whereType<Map<String, Object?>>())
                if (font['asset'] case final String asset) asset,
            ],
    };
  }

  /// A face da família que o Flutter escolheria: a regra de correspondência
  /// do CSS3, a mesma do Skia. Primeiro o estilo (itálico ou reto); depois o
  /// peso: de 400 a 500, o pedido e até 500, depois os mais leves, depois os
  /// mais pesados; abaixo de 400, os mais leves primeiro; acima de 500, os
  /// mais pesados primeiro.
  PdfEmbeddedFont? _match(String family, int weight, bool italic) {
    final faces = _families[family];
    if (faces == null || faces.isEmpty) return null;
    final sameStyle = faces.where((f) => f.italic == italic).toList();
    final candidates = sameStyle.isEmpty ? faces : sameStyle;
    int rank(PdfEmbeddedFont f) {
      final w = f.weight;
      if (w == weight) return 0;
      final bool preferHeavier;
      if (weight >= 400 && weight <= 500) {
        if (w > weight && w <= 500) return w - weight;
        preferHeavier = false;
      } else {
        preferHeavier = weight > 500;
      }
      final heavier = w > weight;
      return (heavier == preferHeavier ? 1000 : 2000) + (w - weight).abs();
    }

    return candidates.reduce((a, b) => rank(b) < rank(a) ? b : a);
  }

  final Set<String> _warnedFamilies = {};

  /// A fonte que desenha [codePoint] no estilo [style]: a família pedida,
  /// depois as de `fontFamilyFallback`, depois qualquer fonte registrada que
  /// tenha o glifo (como o Flutter faz com as fontes do sistema). Null se
  /// nenhuma tiver.
  PdfFontChoice? choose(TextStyle style, int codePoint) {
    final weight = style.fontWeight?.value ?? 400;
    final italic = style.fontStyle == FontStyle.italic;
    PdfFontChoice choice(PdfEmbeddedFont f) => PdfFontChoice(f, syntheticItalic: italic && !f.italic);

    final family = style.fontFamily ?? defaultFamily;
    final primary = family == null ? null : _match(family, weight, italic);
    if (primary == null && family != null && _warnedFamilies.add(family)) {
      log.add('família "$family" não registrada nem declarada no pubspec; usada a fonte padrão');
    }
    if (primary != null && primary.has(codePoint)) return choice(primary);
    for (final fallback in style.fontFamilyFallback ?? const <String>[]) {
      final f = _match(fallback, weight, italic);
      if (f != null && f.has(codePoint)) return choice(f);
    }
    final others = _all.where((f) => f.has(codePoint)).toList()
      ..sort(
        (a, b) => ((a.weight - weight).abs() + (a.italic == italic ? 0 : 1000)).compareTo(
          (b.weight - weight).abs() + (b.italic == italic ? 0 : 1000),
        ),
      );
    if (others.isNotEmpty) return choice(others.first);
    // Espaços e controles não precisam de glifo.
    if (_blank(codePoint)) {
      final any = primary ?? (_all.isEmpty ? null : _all.first);
      return any == null ? null : choice(any);
    }
    return null;
  }

  static bool _blank(int cp) => cp <= 0x20 || cp == 0xA0 || (cp >= 0x2000 && cp <= 0x200F) || cp == 0x3000;
}

class _Run {
  _Run(this.start, this.end, this.style);
  final int start;
  final int end;
  final TextStyle style;
}

/// Um caractere já posicionado pelo Flutter.
class _Glyph {
  _Glyph(this.index, this.codePoint, this.run, this.choice, this.box, this.line);
  final int index;
  final int codePoint;
  final _Run run;
  final PdfFontChoice choice;
  final TextBox box;
  final int line;
}

/// Escreve o texto de um [RenderParagraph] como texto real no PDF.
///
/// O `Paragraph` que o Flutter pinta é opaco, então o texto é lido do próprio
/// render object, medido de novo com os mesmos parâmetros, e cada caractere
/// vai para a posição que o Flutter calculou: as quebras de linha, o
/// alinhamento e o espaçamento são os da tela.
class PdfParagraphPainter {
  PdfParagraphPainter(this.fonts, this.log);

  final PdfFontRegistry fonts;
  final PdfLog log;

  /// Famílias usadas no texto de [root] e abaixo dele, para carregar do
  /// manifesto antes da pintura.
  static Set<String> familiesIn(RenderObject root) {
    final families = <String>{};
    void visit(RenderObject o) {
      final text = switch (o) {
        RenderParagraph() => o.text,
        RenderEditable() => o.text,
        _ => null,
      };
      if (text != null) {
        text.visitChildren((span) {
          final style = span.style;
          if (style?.fontFamily case final String f) families.add(f);
          families.addAll(style?.fontFamilyFallback ?? const []);
          return true;
        });
      }
      o.visitChildren(visit);
    }

    visit(root);
    return families;
  }

  void paint(RenderParagraph p, Offset offset, PdfCanvas canvas, PaintingContext context) {
    final tp = TextPainter(
      text: p.text,
      textAlign: p.textAlign,
      textDirection: p.textDirection,
      textScaler: p.textScaler,
      maxLines: p.maxLines,
      ellipsis: p.overflow == TextOverflow.ellipsis ? '…' : null,
      locale: p.locale,
      strutStyle: p.strutStyle,
      textWidthBasis: p.textWidthBasis,
      textHeightBehavior: p.textHeightBehavior,
    );
    try {
      _paint(p, tp, offset, canvas, context);
    } finally {
      tp.dispose();
    }
  }

  /// Escreve o texto de um campo de texto ([RenderEditable]), medido de novo
  /// com os mesmos parâmetros. Devolve falso se alguma letra não tem fonte.
  bool paintEditable(RenderEditable e, Offset offset, PdfCanvas canvas) {
    final text = e.text;
    if (text == null) return false;
    final tp = TextPainter(
      text: text,
      textAlign: e.textAlign,
      textDirection: e.textDirection,
      textScaler: e.textScaler,
      maxLines: e.maxLines == 1 ? 1 : null,
      locale: e.locale,
      strutStyle: e.strutStyle,
      textWidthBasis: e.textWidthBasis,
      textHeightBehavior: e.textHeightBehavior,
    );
    try {
      // Um ponto a mais que o cursor, como no Flutter.
      final available = math.max(0.0, e.constraints.maxWidth - e.cursorWidth - 1);
      tp.layout(
        minWidth: e.forceLine ? available : math.min(e.constraints.minWidth, available),
        maxWidth: e.maxLines == 1 ? double.infinity : available,
      );
      final (glyphs, missing, _) = _layOut(text, tp);
      if (missing.isNotEmpty) return false;
      _write(glyphs, tp, offset, canvas, truncated: false);
      return true;
    } finally {
      tp.dispose();
    }
  }

  /// Os caracteres de [text], na ordem, com a fonte e a posição de cada um; os
  /// que não têm fonte; e se algum foi cortado.
  (List<_Glyph>, Set<int>, bool) _layOut(InlineSpan text, TextPainter tp) {
    // Trechos de estilo, na ordem do texto.
    final runs = <_Run>[];
    var cursor = 0;
    void walk(InlineSpan span, TextStyle? parent) {
      final style = parent == null ? span.style : (span.style == null ? parent : parent.merge(span.style));
      if (span is TextSpan) {
        final text = span.text;
        if (text != null && text.isNotEmpty) {
          runs.add(_Run(cursor, cursor + text.length, style ?? const TextStyle()));
          cursor += text.length;
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          walk(child, style);
        }
      } else {
        cursor += 1; // WidgetSpan: um caractere de substituição (U+FFFC).
      }
    }

    walk(text, null);
    final plain = text.toPlainText(includeSemanticsLabels: false);
    final lines = tp.computeLineMetrics();

    // Cada caractere com a sua fonte e a posição que o Flutter deu.
    final glyphs = <_Glyph>[];
    final missing = <int>{};
    var truncated = false;
    for (final run in runs) {
      var i = run.start;
      while (i < run.end && i < plain.length) {
        final unit = plain.codeUnitAt(i);
        final wide = unit >= 0xD800 && unit < 0xDC00 && i + 1 < plain.length;
        final cp = wide ? 0x10000 + ((unit - 0xD800) << 10) + (plain.codeUnitAt(i + 1) - 0xDC00) : unit;
        final len = wide ? 2 : 1;
        if (cp == 0x0A || cp == 0xFFFC) {
          i += len;
          continue;
        }
        final boxes = tp.getBoxesForSelection(TextSelection(baseOffset: i, extentOffset: i + len));
        if (boxes.isEmpty) {
          // Cortado pelas reticências ou por maxLines.
          if (cp > 0x20) truncated = true;
          i += len;
          continue;
        }
        final choice = fonts.choose(run.style, cp);
        if (choice == null) {
          missing.add(cp);
          i += len;
          continue;
        }
        final box = boxes.first;
        glyphs.add(_Glyph(i, cp, run, choice, box, _lineOf(lines, box)));
        i += len;
      }
    }
    return (glyphs, missing, truncated);
  }

  void _write(List<_Glyph> glyphs, TextPainter tp, Offset offset, PdfCanvas canvas, {required bool truncated}) {
    final lines = tp.computeLineMetrics();
    final painted = _paintedLines(tp, lines);
    _checkWidths(glyphs, tp.textScaler, truncated);
    _keepOwnLines(glyphs, tp, offset, canvas);
    _paintBackgrounds(glyphs, offset, canvas);
    _paintShadows(glyphs, painted, offset, canvas, tp.textScaler);
    _paintGlyphs(glyphs, painted, offset, canvas, tp.textScaler);
    _paintDecorations(glyphs, lines, offset, canvas, tp.textScaler);
  }

  void _paint(RenderParagraph p, TextPainter tp, Offset offset, PdfCanvas canvas, PaintingContext context) {
    final placeholders = <PlaceholderDimensions>[];
    p.visitChildren((child) {
      final box = child as RenderBox;
      final data = box.parentData! as TextParentData;
      final span = data.span;
      placeholders.add(
        span == null
            ? PlaceholderDimensions.empty
            : PlaceholderDimensions(
                size: box.size,
                alignment: span.alignment,
                baseline: span.baseline,
                baselineOffset: span.alignment == PlaceholderAlignment.baseline
                    ? _baselineOf(box, span.baseline!)
                    : null,
              ),
      );
    });
    if (placeholders.isNotEmpty) tp.setPlaceholderDimensions(placeholders);
    _layoutLike(p, tp);

    final (glyphs, missing, truncated) = _layOut(p.text, tp);
    if (missing.isNotEmpty) {
      final sample = (missing.toList()..sort()).take(3).map((c) => 'U+${c.toRadixString(16).toUpperCase()}').join(', ');
      log.add('texto com caractere sem fonte embutível ($sample) rasterizado');
      _rasterize(p, tp, offset, canvas);
      return;
    }

    final clip =
        p.overflow != TextOverflow.visible && (tp.width > p.size.width + 0.5 || tp.height > p.size.height + 0.5);
    if (clip) {
      canvas.save();
      canvas.clipRect(offset & p.size);
    }

    final lastGlyph = glyphs.lastOrNull;
    _write(glyphs, tp, offset, canvas, truncated: truncated);
    if (truncated && p.overflow == TextOverflow.ellipsis && lastGlyph != null && glyphs.contains(lastGlyph)) {
      _paintEllipsis(lastGlyph, _paintedLines(tp, tp.computeLineMetrics()), offset, canvas, tp.textScaler);
    }
    if (p.overflow == TextOverflow.fade && clip) log.add('TextOverflow.fade pintado como corte');

    if (clip) canvas.restore();
    p.paintInlineChildren(context, offset);
  }

  static void _layoutLike(RenderParagraph p, TextPainter tp) {
    final widthMatters = p.softWrap || p.overflow == TextOverflow.ellipsis;
    tp.layout(minWidth: p.constraints.minWidth, maxWidth: widthMatters ? p.constraints.maxWidth : double.infinity);
  }

  /// Deixa só as linhas que são desta página. O parágrafo que passa de uma
  /// página é pintado nas duas, e sem isto o texto sairia repetido (fora da
  /// área visível, mas copiável).
  static void _keepOwnLines(List<_Glyph> glyphs, TextPainter tp, Offset offset, PdfCanvas canvas) {
    if (canvas.lineBand == null) return;
    final length = tp.plainText.length;
    final lines = textLines(tp.getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: length)));
    final owned = [for (final line in lines) canvas.ownsLine(line.shift(offset))];
    glyphs.removeWhere((g) {
      final y = (g.box.top + g.box.bottom) / 2;
      final line = lines.indexWhere((l) => y > l.top - 0.5 && y < l.bottom + 0.5);
      return line >= 0 && !owned[line];
    });
  }

  /// A linha de base do filho de um `WidgetSpan`, a mesma que o Flutter
  /// mediu no layout (fica no cache do render object). Fora do layout e da
  /// pintura do pai, o Flutter recusa a consulta em modo debug; a marca de
  /// verificação de intrínsecos libera, só durante a leitura.
  static double? _baselineOf(RenderBox box, TextBaseline baseline) {
    final previous = RenderObject.debugCheckingIntrinsics;
    RenderObject.debugCheckingIntrinsics = true;
    try {
      return box.getDistanceToBaseline(baseline);
    } finally {
      RenderObject.debugCheckingIntrinsics = previous;
    }
  }

  /// As linhas, com a base na altura em que o Flutter escreve.
  ///
  /// O `baseline` do `computeLineMetrics` é outra conta: a altura da linha,
  /// arredondada, menos a descida. O Skia escreve a uma distância inteira, em
  /// pontos, do topo da linha (a ascensão arredondada), e a diferença entre os
  /// dois passa de meio ponto. As decorações, sim, usam o primeiro.
  static List<LineMetrics> _paintedLines(TextPainter tp, List<LineMetrics> lines) {
    if (lines.isEmpty) return lines;
    final strut = _strutMetrics(tp);
    final force = tp.strutStyle?.forceStrutHeight ?? false;
    double ascentOf(LineMetrics l) {
      if (strut == null) return l.ascent;
      return force ? strut.ascent : math.max(l.ascent, strut.ascent);
    }

    double descentOf(LineMetrics l) {
      if (strut == null) return l.descent;
      return force ? strut.descent : math.max(l.descent, strut.descent + strut.halfLeading);
    }

    // A da primeira linha o Flutter informa: é a única que o
    // `TextHeightBehavior` muda. Sem ele, a diferença é o espaço entre linhas
    // que a fonte pede (`lineGap`).
    final first = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final gap = tp.textHeightBehavior == null ? math.max(0.0, first - ascentOf(lines.first)) : 0.0;
    final result = <LineMetrics>[];
    var top = 0.0;
    for (final (k, line) in lines.indexed) {
      final ascent = k == 0 ? first : ascentOf(line) + gap;
      result.add(
        LineMetrics(
          hardBreak: line.hardBreak,
          ascent: line.ascent,
          descent: line.descent,
          unscaledAscent: line.unscaledAscent,
          height: line.height,
          width: line.width,
          left: line.left,
          baseline: top + (ascent + 0.5).floorToDouble(),
          lineNumber: line.lineNumber,
        ),
      );
      top = line.baseline + descentOf(line);
    }
    return result;
  }

  /// As medidas do `StrutStyle`, que o Flutter não informa: as de uma linha só
  /// com ele.
  static ({double ascent, double descent, double halfLeading})? _strutMetrics(TextPainter tp) {
    final strut = tp.strutStyle;
    if (strut == null || strut == StrutStyle.disabled) return null;
    final probe = TextPainter(
      text: const TextSpan(text: 'x'),
      textDirection: TextDirection.ltr,
      textScaler: tp.textScaler,
      strutStyle: StrutStyle(
        fontFamily: strut.fontFamily,
        fontFamilyFallback: strut.fontFamilyFallback,
        fontSize: strut.fontSize,
        height: strut.height,
        leadingDistribution: strut.leadingDistribution,
        leading: strut.leading,
        fontWeight: strut.fontWeight,
        fontStyle: strut.fontStyle,
        forceStrutHeight: true,
      ),
    )..layout();
    try {
      final line = probe.computeLineMetrics().single;
      return (
        ascent: probe.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        descent: probe.height - line.baseline,
        halfLeading: (strut.leading ?? 0) * tp.textScaler.scale(strut.fontSize ?? 14) / 2,
      );
    } finally {
      probe.dispose();
    }
  }

  static int _lineOf(List<LineMetrics> lines, TextBox box) {
    final centerY = (box.top + box.bottom) / 2;
    for (var k = 0; k < lines.length; k++) {
      final l = lines[k];
      if (centerY >= l.baseline - l.ascent - 0.5 && centerY <= l.baseline + l.descent + 0.5) return k;
    }
    return lines.isEmpty ? 0 : lines.length - 1;
  }

  static double _fontSize(TextStyle style, TextScaler scaler) => scaler.scale(style.fontSize ?? 14);

  static Color _color(TextStyle style) => style.color ?? style.foreground?.color ?? const Color(0xFF000000);

  /// Engrossamento do negrito sintético do Skia (pedido de 600 ou mais numa
  /// face 200 ou mais abaixo): de 1/24 do tamanho (em 9 pt) a 1/32 (em 36 pt).
  static double _fakeBoldWidth(double size) {
    final t = ((size - 9) / 27).clamp(0.0, 1.0);
    return size * (1 / 24 + (1 / 32 - 1 / 24) * t);
  }

  final Set<PdfEmbeddedFont> _mismatchWarned = {};

  /// Avisa quando a largura dos glifos na fonte embutida não bate com a que
  /// o Flutter mediu: sinal de que o Flutter mediu com outra fonte (a do PDF
  /// não está carregada no Flutter), e o texto vai sair encavalado ou
  /// espaçado demais. Espaços (que a justificação estica) e o último
  /// caractere de um texto cortado (cuja caixa inclui as reticências) ficam
  /// de fora.
  void _checkWidths(List<_Glyph> glyphs, TextScaler scaler, bool truncated) {
    final checked = <PdfEmbeddedFont, int>{};
    final wrong = <PdfEmbeddedFont, int>{};
    for (var i = 0; i < glyphs.length; i++) {
      final g = glyphs[i];
      if (g.codePoint <= 0x20 || g.codePoint == 0xA0 || g.codePoint == 0x3000) continue;
      if (truncated && i == glyphs.length - 1) continue;
      final font = g.choice.font;
      final style = g.run.style;
      final advance = font.advance1000(font.font.glyphFor(g.codePoint)) * _fontSize(style, scaler) / 1000;
      final measured = g.box.right - g.box.left - (style.letterSpacing ?? 0);
      checked[font] = (checked[font] ?? 0) + 1;
      if ((measured - advance).abs() > math.max(0.5, advance * 0.25)) wrong[font] = (wrong[font] ?? 0) + 1;
    }
    for (final MapEntry(key: font, value: n) in wrong.entries) {
      if (n * 3 >= checked[font]! && _mismatchWarned.add(font)) {
        log.add(
          'fonte "${font.font.postScriptName}" com larguras diferentes das medidas pelo Flutter: '
          'carregue no Flutter a mesma fonte registrada no PDF',
        );
      }
    }
  }

  /// Trechos contínuos da mesma linha, fonte e estilo, desenhados juntos.
  void _paintGlyphs(List<_Glyph> glyphs, List<LineMetrics> lines, Offset offset, PdfCanvas canvas, TextScaler scaler) {
    var start = 0;
    while (start < glyphs.length) {
      final first = glyphs[start];
      var end = start + 1;
      while (end < glyphs.length &&
          glyphs[end].line == first.line &&
          glyphs[end].run == first.run &&
          glyphs[end].choice.font == first.choice.font &&
          glyphs[end].choice.syntheticItalic == first.choice.syntheticItalic) {
        end++;
      }
      final style = first.run.style;
      if (style.foreground?.shader != null) log.add('texto com shader (gradiente) pintado em cor sólida');
      final size = _fontSize(style, scaler);
      final font = first.choice.font;
      final weight = style.fontWeight?.value ?? 400;
      canvas.drawGlyphRun(
        font: font,
        fontSize: size,
        color: _color(style),
        baseline: offset.dy + (lines.isEmpty ? first.box.bottom : lines[first.line].baseline),
        glyphs: [for (var k = start; k < end; k++) font.glyph(glyphs[k].codePoint)],
        xs: [for (var k = start; k < end; k++) offset.dx + glyphs[k].box.left],
        skew: first.choice.syntheticItalic ? 0.25 : 0,
        strokeWidth: weight >= 600 && weight - font.weight >= 200 ? _fakeBoldWidth(size) : 0,
      );
      start = end;
    }
  }

  /// Fundo do trecho (`backgroundColor` ou `background`), linha a linha.
  void _paintBackgrounds(List<_Glyph> glyphs, Offset offset, PdfCanvas canvas) {
    for (final (run, _, items) in _spans(glyphs)) {
      final background = run.style.background;
      final color = run.style.backgroundColor;
      final Paint paint;
      if (background != null) {
        paint = background;
      } else if (color != null) {
        paint = Paint()..color = color;
      } else {
        continue;
      }
      var rect = items.first.box.toRect();
      for (final g in items) {
        rect = rect.expandToInclude(g.box.toRect());
      }
      canvas.drawRect(rect.shift(offset), paint);
    }
  }

  /// Sombras sem desfoque saem em vetor (o texto de novo, deslocado); com
  /// desfoque, só o aviso.
  void _paintShadows(List<_Glyph> glyphs, List<LineMetrics> lines, Offset offset, PdfCanvas canvas, TextScaler s) {
    for (final (run, line, items) in _spans(glyphs)) {
      for (final shadow in run.style.shadows ?? const <Shadow>[]) {
        if (shadow.blurRadius > 0) {
          log.add('sombra de texto com desfoque ignorada');
          continue;
        }
        final font = items.first.choice.font;
        canvas.drawGlyphRun(
          font: font,
          fontSize: _fontSize(run.style, s),
          color: shadow.color,
          baseline: offset.dy + lines[line].baseline + shadow.offset.dy,
          glyphs: [for (final g in items) g.choice.font == font ? font.glyph(g.codePoint) : 0],
          xs: [for (final g in items) offset.dx + g.box.left + shadow.offset.dx],
          skew: items.first.choice.syntheticItalic ? 0.25 : 0,
        );
      }
    }
  }

  /// Sublinhado, sobrelinha e tachado com as medidas que o Skia usa: a
  /// posição e a espessura vêm da fonte, multiplicadas por
  /// `decorationThickness`.
  void _paintDecorations(List<_Glyph> glyphs, List<LineMetrics> lines, Offset offset, PdfCanvas canvas, TextScaler s) {
    for (final (run, line, items) in _spans(glyphs)) {
      final style = run.style;
      final decoration = style.decoration;
      if (decoration == null || decoration == TextDecoration.none) continue;
      // Espaços no fim da linha não são sublinhados.
      var last = items.length - 1;
      while (last > 0 && items[last].codePoint <= 0x20) {
        last--;
      }
      final left = offset.dx + items.first.box.left;
      final right = offset.dx + items[last].box.right;
      final font = items.first.choice.font.font;
      final size = _fontSize(style, s);
      final scale = size / font.unitsPerEm;
      final baseline = offset.dy + lines[line].baseline;
      final ascent = font.ascender * scale;
      final color = style.decorationColor ?? _color(style);
      final multiplier = style.decorationThickness ?? 1;

      for (final kind in [TextDecoration.underline, TextDecoration.overline, TextDecoration.lineThrough]) {
        if (!decoration.contains(kind)) continue;
        // Como o Skia: a espessura do tachado só vale quando ele é a única
        // decoração do trecho.
        var thickness = size / 14;
        if (font.underlineThickness > 0) thickness = font.underlineThickness * scale;
        if (decoration == TextDecoration.lineThrough && font.strikeoutSize > 0) thickness = font.strikeoutSize * scale;
        thickness *= multiplier;
        final double y;
        if (kind == TextDecoration.underline) {
          // O Skia centra o traço na posição que a fonte dá.
          final position = -font.underlinePosition * scale;
          y = baseline + (position > 0 ? position : thickness);
        } else if (kind == TextDecoration.overline) {
          y = baseline - ascent;
        } else {
          y = baseline - (font.strikeoutPosition != 0 ? font.strikeoutPosition * scale : size * 0.25);
        }
        _decorationLine(
          canvas,
          left,
          right,
          y,
          thickness,
          color,
          style.decorationStyle ?? TextDecorationStyle.solid,
          size,
        );
      }
    }
  }

  void _decorationLine(
    PdfCanvas canvas,
    double left,
    double right,
    double y,
    double thickness,
    Color color,
    TextDecorationStyle style,
    double fontSize,
  ) {
    if (right <= left) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = thickness;
    final unit = fontSize / 14;
    switch (style) {
      case TextDecorationStyle.solid:
        canvas.drawLine(Offset(left, y), Offset(right, y), paint);
      case TextDecorationStyle.double:
        // O Skia separa as duas linhas por 3 pontos, qualquer que seja a
        // espessura.
        canvas.drawLine(Offset(left, y), Offset(right, y), paint);
        canvas.drawLine(Offset(left, y + 3), Offset(right, y + 3), paint);
      case TextDecorationStyle.dotted || TextDecorationStyle.dashed:
        final (on, off) = style == TextDecorationStyle.dotted ? (1.0 * unit, 1.5 * unit) : (4.0 * unit, 2.0 * unit);
        final path = Path();
        for (var x = left; x < right; x += on + off) {
          path
            ..moveTo(x, y)
            ..lineTo(math.min(x + on, right), y);
        }
        canvas.drawPath(path, paint);
      case TextDecorationStyle.wavy:
        final quarter = thickness;
        final path = Path()..moveTo(left, y);
        var x = left;
        var k = 0;
        while (x + quarter * 2 < right) {
          path.quadraticBezierTo(x + quarter, y + (k.isOdd ? quarter : -quarter), x + quarter * 2, y);
          x += quarter * 2;
          k++;
        }
        // O pedaço que sobra, com a mesma conta do Skia.
        final rest = right - x;
        if (rest > 0) {
          final sign = k.isEven ? -1 : 1;
          path.quadraticBezierTo(
            x + rest / 2,
            y + rest / 2 * sign,
            x + rest,
            y + (rest - rest * rest / (quarter * 2)) * sign,
          );
        }
        canvas.drawPath(path, paint);
    }
  }

  /// As reticências depois do último caractere que coube, no estilo dele.
  /// O Flutter estende a caixa desse caractere por cima delas; o lugar certo
  /// é o fim da linha medida (que não as inclui).
  void _paintEllipsis(_Glyph last, List<LineMetrics> lines, Offset offset, PdfCanvas canvas, TextScaler scaler) {
    final style = last.run.style;
    final choice = fonts.choose(style, 0x2026);
    if (choice == null) return;
    final size = _fontSize(style, scaler);
    canvas.drawGlyphRun(
      font: choice.font,
      fontSize: size,
      color: _color(style),
      baseline: offset.dy + lines[last.line].baseline,
      glyphs: [choice.font.glyph(0x2026)],
      xs: [offset.dx + lines[last.line].left + lines[last.line].width],
      skew: choice.syntheticItalic ? 0.25 : 0,
    );
  }

  /// Agrupa os caracteres por trecho de estilo e linha.
  static Iterable<(_Run, int, List<_Glyph>)> _spans(List<_Glyph> glyphs) sync* {
    var start = 0;
    while (start < glyphs.length) {
      var end = start + 1;
      while (end < glyphs.length && glyphs[end].run == glyphs[start].run && glyphs[end].line == glyphs[start].line) {
        end++;
      }
      yield (glyphs[start].run, glyphs[start].line, glyphs.sublist(start, end));
      start = end;
    }
  }

  /// Pinta o parágrafo pelo próprio Flutter e põe como imagem: o caminho
  /// para caracteres que nenhuma fonte embutível tem (ícones de fonte CFF,
  /// escritas sem fonte registrada).
  void _rasterize(RenderParagraph p, TextPainter tp, Offset offset, PdfCanvas canvas) {
    final area = (offset & p.size).inflate(2).intersect(canvas.getLocalClipBounds());
    if (area.width <= 0 || area.height <= 0) return;
    final layer = OffsetLayer();
    final context = PaintingContext(layer, area);
    final style = p.text.style;
    if (style?.color == null && style?.foreground == null) {
      _paintBlack(p, tp, offset, context);
    } else {
      p.paint(context, offset);
    }
    context.stopRecordingIfNeeded();
    final scale = canvas.rasterScale(area, density: 4);
    final image = layer.toImageSync(area, pixelRatio: scale);
    layer
      ..removeAllChildren()
      ..dispose();
    canvas.drawRasterImage(
      image,
      Rect.fromLTWH(area.left, area.top, image.width / scale, image.height / scale),
      isTextFallback: true,
    );
  }

  /// O que não diz a cor o Flutter pinta de branco, e no papel sumiria: sai
  /// preto, como o texto em vetor.
  static void _paintBlack(RenderParagraph p, TextPainter tp, Offset offset, PaintingContext context) {
    final canvas = context.canvas..save();
    if (p.overflow != TextOverflow.visible) canvas.clipRect(offset & p.size);
    tp.text = TextSpan(
      style: const TextStyle(color: Color(0xFF000000)),
      children: [p.text],
    );
    _layoutLike(p, tp);
    tp.paint(canvas, offset);
    canvas.restore();
    p.paintInlineChildren(context, offset);
  }
}
