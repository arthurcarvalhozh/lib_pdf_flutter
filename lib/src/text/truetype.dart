import 'dart:typed_data';

import '../document/pdf_writer.dart';

/// Leitura de um arquivo TrueType (contornos `glyf`): métricas, mapa de
/// caracteres e o subset com só os glifos usados.
class TrueTypeFont {
  TrueTypeFont(this.bytes) : _data = ByteData.sublistView(bytes) {
    _readTables();
    if (!_tables.containsKey('glyf')) {
      throw FormatException(
        _tables.containsKey('CFF ') || _tables.containsKey('CFF2')
            ? 'Fonte OpenType com contornos CFF; a lib embute só TrueType (glyf)'
            : 'Fonte sem a tabela glyf',
      );
    }
    _readHead();
    _readHhea();
    _readMaxp();
    _readHmtx();
    _readCmap();
    _readOs2();
    _readPost();
    _readName();
  }

  final Uint8List bytes;
  final ByteData _data;
  final Map<String, int> _tables = {};
  final Map<String, int> _lengths = {};

  late final int unitsPerEm;
  late final List<int> bbox;
  late final int ascender;
  late final int descender;
  late final int numGlyphs;
  late final int _numberOfHMetrics;
  late final List<int> advances;
  final Map<int, int> _cmap = {};
  late final int _indexToLocFormat;
  int capHeight = 0;
  int weightClass = 400;
  double italicAngle = 0;
  bool fixedPitch = false;
  bool isItalic = false;
  String postScriptName = 'Font';

  /// Sublinhado e tachado, em unidades da fonte (Y para cima, como no
  /// arquivo). Zero quando a fonte não informa.
  int underlinePosition = 0;
  int underlineThickness = 0;
  int strikeoutPosition = 0;
  int strikeoutSize = 0;

  /// Code points que a fonte cobre.
  Iterable<int> get codePoints => _cmap.keys;

  int glyphFor(int codePoint) => _cmap[codePoint] ?? 0;

  int advanceOf(int glyph) => glyph < advances.length ? advances[glyph] : advances.last;

  int _u16(int o) => _data.getUint16(o);
  int _i16(int o) => _data.getInt16(o);
  int _u32(int o) => _data.getUint32(o);

  int _table(String tag) {
    final o = _tables[tag];
    if (o == null) throw FormatException('Tabela $tag ausente na fonte');
    return o;
  }

  void _readTables() {
    final n = _u16(4);
    for (var i = 0; i < n; i++) {
      final r = 12 + i * 16;
      final tag = String.fromCharCodes(bytes.sublist(r, r + 4));
      _tables[tag] = _u32(r + 8);
      _lengths[tag] = _u32(r + 12);
    }
  }

  void _readHead() {
    final o = _table('head');
    unitsPerEm = _u16(o + 18);
    bbox = [_i16(o + 36), _i16(o + 38), _i16(o + 40), _i16(o + 42)];
    isItalic = _u16(o + 44) & 2 != 0;
    _indexToLocFormat = _i16(o + 50);
  }

  void _readHhea() {
    final o = _table('hhea');
    ascender = _i16(o + 4);
    descender = _i16(o + 6);
    _numberOfHMetrics = _u16(o + 34);
  }

  void _readMaxp() => numGlyphs = _u16(_table('maxp') + 4);

  void _readHmtx() {
    final o = _table('hmtx');
    final list = List<int>.filled(numGlyphs, 0);
    var last = 0;
    for (var g = 0; g < numGlyphs; g++) {
      if (g < _numberOfHMetrics) last = _u16(o + g * 4);
      list[g] = last;
    }
    advances = list;
  }

  void _readCmap() {
    final o = _table('cmap');
    final n = _u16(o + 2);
    int? fmt12;
    int? fmt4;
    for (var i = 0; i < n; i++) {
      final r = o + 4 + i * 8;
      final platform = _u16(r);
      final encoding = _u16(r + 2);
      final sub = o + _u32(r + 4);
      final format = _u16(sub);
      if (format == 12 && (platform == 3 && encoding == 10 || platform == 0)) fmt12 ??= sub;
      if (format == 4 && (platform == 3 && encoding == 1 || platform == 0)) fmt4 ??= sub;
    }
    if (fmt12 != null) {
      final groups = _u32(fmt12 + 12);
      for (var i = 0; i < groups; i++) {
        final g = fmt12 + 16 + i * 12;
        final start = _u32(g);
        final end = _u32(g + 4);
        final glyph = _u32(g + 8);
        for (var c = start; c <= end; c++) {
          _cmap[c] = glyph + (c - start);
        }
      }
    } else if (fmt4 != null) {
      final segX2 = _u16(fmt4 + 6);
      final ends = fmt4 + 14;
      final starts = ends + segX2 + 2;
      final deltas = starts + segX2;
      final ranges = deltas + segX2;
      for (var s = 0; s < segX2 ~/ 2; s++) {
        final end = _u16(ends + s * 2);
        final start = _u16(starts + s * 2);
        final delta = _i16(deltas + s * 2);
        final rangeOffsetPos = ranges + s * 2;
        final rangeOffset = _u16(rangeOffsetPos);
        for (var c = start; c <= end && c != 0xFFFF; c++) {
          int glyph;
          if (rangeOffset == 0) {
            glyph = (c + delta) & 0xFFFF;
          } else {
            final p = rangeOffsetPos + rangeOffset + (c - start) * 2;
            glyph = _u16(p);
            if (glyph != 0) glyph = (glyph + delta) & 0xFFFF;
          }
          if (glyph != 0) _cmap[c] = glyph;
        }
      }
    }
  }

  void _readOs2() {
    final o = _tables['OS/2'];
    if (o == null) return;
    weightClass = _u16(o + 4);
    strikeoutSize = _i16(o + 26);
    strikeoutPosition = _i16(o + 28);
    if (_u16(o + 62) & 1 != 0) isItalic = true;
    final version = _u16(o);
    if (version >= 2) capHeight = _i16(o + 88);
  }

  void _readPost() {
    final o = _tables['post'];
    if (o == null) return;
    italicAngle = _data.getInt32(o + 4) / 65536.0;
    underlinePosition = _i16(o + 8);
    underlineThickness = _i16(o + 10);
    fixedPitch = _u32(o + 12) != 0;
  }

  void _readName() {
    final o = _tables['name'];
    if (o == null) return;
    final count = _u16(o + 2);
    final strings = o + _u16(o + 4);
    for (var i = 0; i < count; i++) {
      final r = o + 6 + i * 12;
      final platform = _u16(r);
      final nameId = _u16(r + 6);
      if (nameId != 6) continue;
      final length = _u16(r + 8);
      final start = strings + _u16(r + 10);
      final raw = bytes.sublist(start, start + length);
      final name = platform == 3 || platform == 0
          ? String.fromCharCodes([for (var j = 0; j + 1 < raw.length; j += 2) (raw[j] << 8) | raw[j + 1]])
          : String.fromCharCodes(raw);
      postScriptName = name.replaceAll(RegExp(r'[^A-Za-z0-9\-]'), '');
      return;
    }
  }

  // ---------------------------------------------------------------- subset

  /// Trecho de `glyf` do glifo [glyph] (início e fim, relativos à tabela).
  (int, int) _glyphRange(int glyph) {
    final loca = _table('loca');
    if (_indexToLocFormat == 0) return (_u16(loca + glyph * 2) * 2, _u16(loca + glyph * 2 + 2) * 2);
    return (_u32(loca + glyph * 4), _u32(loca + glyph * 4 + 4));
  }

  /// Glifos que um glifo composto usa (acentos montados sobre a letra).
  List<int> _components(int glyph) {
    final (start, end) = _glyphRange(glyph);
    if (end - start < 10) return const [];
    final o = _table('glyf') + start;
    if (_i16(o) >= 0) return const [];
    final result = <int>[];
    var p = o + 10;
    while (true) {
      final flags = _u16(p);
      result.add(_u16(p + 2));
      p += 4 + (flags & 0x0001 != 0 ? 4 : 2);
      if (flags & 0x0008 != 0) {
        p += 2;
      } else if (flags & 0x0040 != 0) {
        p += 4;
      } else if (flags & 0x0080 != 0) {
        p += 8;
      }
      if (flags & 0x0020 == 0) break;
    }
    return result;
  }

  /// Uma fonte nova só com [glyphs] (mais o `.notdef` e os componentes dos
  /// glifos compostos), renumerados em ordem crescente.
  ///
  /// Vão as tabelas de contorno e métrica (`head`, `hhea`, `maxp`, `hmtx`,
  /// `loca`, `glyf`), as de hinting, a `OS/2` e uma `post` sem nomes de
  /// glifo. Com [cmap] (code point para glifo original), também um `cmap`
  /// só com esses caracteres: o PDF não o usa, mas validadores e alguns
  /// RIPs de impressão esperam encontrá-lo. A `name` (que traz o texto da
  /// licença) só vai com [withName], para fontes que o Flutter vai carregar,
  /// como as de teste.
  TrueTypeSubset subset(Iterable<int> glyphs, {Map<int, int>? cmap, bool withName = false}) {
    final keep = <int>{0};
    final pending = [...glyphs.where((g) => g >= 0 && g < numGlyphs)];
    while (pending.isNotEmpty) {
      final g = pending.removeLast();
      if (!keep.add(g) && g != 0) continue;
      for (final c in _components(g)) {
        if (!keep.contains(c)) pending.add(c);
      }
    }
    final order = keep.toList()..sort();
    final newIndex = {for (var i = 0; i < order.length; i++) order[i]: i};
    final n = order.length;

    // glyf e loca (formato longo).
    final glyfOffset = _table('glyf');
    final glyf = BytesBuilder();
    final loca = ByteData((n + 1) * 4);
    for (var i = 0; i < n; i++) {
      loca.setUint32(i * 4, glyf.length);
      final (start, end) = _glyphRange(order[i]);
      if (end <= start) continue;
      final data = Uint8List.fromList(bytes.sublist(glyfOffset + start, glyfOffset + end));
      final view = ByteData.sublistView(data);
      if (view.getInt16(0) < 0) {
        // Composto: os componentes apontam para os números novos.
        var p = 10;
        while (true) {
          final flags = view.getUint16(p);
          view.setUint16(p + 2, newIndex[view.getUint16(p + 2)] ?? 0);
          p += 4 + (flags & 0x0001 != 0 ? 4 : 2);
          if (flags & 0x0008 != 0) {
            p += 2;
          } else if (flags & 0x0040 != 0) {
            p += 4;
          } else if (flags & 0x0080 != 0) {
            p += 8;
          }
          if (flags & 0x0020 == 0) break;
        }
      }
      glyf.add(data);
      while (glyf.length % 4 != 0) {
        glyf.addByte(0);
      }
    }
    loca.setUint32(n * 4, glyf.length);

    // hmtx: uma métrica longa por glifo.
    final hmtxOffset = _table('hmtx');
    final hmtx = ByteData(n * 4);
    for (var i = 0; i < n; i++) {
      final g = order[i];
      final lsb = g < _numberOfHMetrics
          ? _i16(hmtxOffset + g * 4 + 2)
          : _i16(hmtxOffset + _numberOfHMetrics * 4 + (g - _numberOfHMetrics) * 2);
      hmtx
        ..setUint16(i * 4, advanceOf(g))
        ..setInt16(i * 4 + 2, lsb);
    }

    Uint8List copy(String tag) => Uint8List.fromList(bytes.sublist(_tables[tag]!, _tables[tag]! + _lengths[tag]!));
    final head = copy('head');
    ByteData.sublistView(head)
      ..setUint32(8, 0)
      ..setInt16(50, 1);
    final hhea = copy('hhea');
    ByteData.sublistView(hhea).setUint16(34, n);
    final maxp = copy('maxp');
    ByteData.sublistView(maxp).setUint16(4, n);

    final tables = <String, Uint8List>{
      'head': head,
      'hhea': hhea,
      'maxp': maxp,
      'hmtx': hmtx.buffer.asUint8List(),
      'loca': loca.buffer.asUint8List(),
      'glyf': glyf.takeBytes(),
      for (final tag in const ['cvt ', 'fpgm', 'prep'])
        if (_tables.containsKey(tag)) tag: copy(tag),
    };
    if (cmap != null) {
      tables['cmap'] = _buildCmap({
        for (final e in cmap.entries)
          if (newIndex.containsKey(e.value)) e.key: newIndex[e.value]!,
      });
    }
    if (_tables.containsKey('OS/2')) tables['OS/2'] = copy('OS/2');
    if (withName && _tables.containsKey('name')) tables['name'] = copy('name');
    if (_tables.containsKey('post')) {
      // post formato 3: sem nomes de glifo.
      final post = Uint8List(32)..setRange(0, 32, bytes, _table('post'));
      ByteData.sublistView(post).setUint32(0, 0x00030000);
      tables['post'] = post;
    }
    return TrueTypeSubset(_writeFont(tables), newIndex);
  }

  /// `cmap` com uma subtabela formato 4 (plano básico) e, se precisar, uma
  /// formato 12 (todos os planos).
  static Uint8List _buildCmap(Map<int, int> map) {
    final codes = map.keys.toList()..sort();
    final bmp = codes.where((c) => c <= 0xFFFF).toList();
    // Formato 4: um segmento por code point, mais o segmento final 0xFFFF.
    final segs = bmp.length + 1;
    final f4 = ByteData(16 + segs * 8);
    f4
      ..setUint16(0, 4)
      ..setUint16(2, f4.lengthInBytes)
      ..setUint16(6, segs * 2);
    var pow = 1, log = 0;
    while (pow * 2 <= segs) {
      pow *= 2;
      log++;
    }
    f4
      ..setUint16(8, pow * 2)
      ..setUint16(10, log)
      ..setUint16(12, segs * 2 - pow * 2);
    final ends = 14, starts = 16 + segs * 2, deltas = starts + segs * 2, ranges = deltas + segs * 2;
    for (var i = 0; i < segs; i++) {
      final c = i < bmp.length ? bmp[i] : 0xFFFF;
      final delta = i < bmp.length ? (map[c]! - c) & 0xFFFF : 1;
      f4
        ..setUint16(ends + i * 2, c)
        ..setUint16(starts + i * 2, c)
        ..setUint16(deltas + i * 2, delta)
        ..setUint16(ranges + i * 2, 0);
    }
    final wide = codes.any((c) => c > 0xFFFF);
    final f12 = ByteData(16 + codes.length * 12);
    if (wide) {
      f12
        ..setUint16(0, 12)
        ..setUint32(4, f12.lengthInBytes)
        ..setUint32(12, codes.length);
      for (var i = 0; i < codes.length; i++) {
        f12
          ..setUint32(16 + i * 12, codes[i])
          ..setUint32(20 + i * 12, codes[i])
          ..setUint32(24 + i * 12, map[codes[i]]!);
      }
    }
    final count = wide ? 2 : 1;
    final header = ByteData(4 + count * 8)
      ..setUint16(2, count)
      ..setUint16(4, 3)
      ..setUint16(6, 1)
      ..setUint32(8, 4 + count * 8);
    if (wide) {
      header
        ..setUint16(12, 3)
        ..setUint16(14, 10)
        ..setUint32(16, 4 + count * 8 + f4.lengthInBytes);
    }
    return (BytesBuilder()
          ..add(header.buffer.asUint8List())
          ..add(f4.buffer.asUint8List())
          ..add(wide ? f12.buffer.asUint8List() : const <int>[]))
        .takeBytes();
  }

  /// Monta o arquivo: diretório de tabelas em ordem, cada tabela alinhada em
  /// 4 bytes com a soma de verificação, e o ajuste de soma do `head`.
  static Uint8List _writeFont(Map<String, Uint8List> tables) {
    final tags = tables.keys.toList()..sort();
    final n = tags.length;
    var pow = 1, log = 0;
    while (pow * 2 <= n) {
      pow *= 2;
      log++;
    }
    final dir = ByteData(12 + n * 16)
      ..setUint32(0, 0x00010000)
      ..setUint16(4, n)
      ..setUint16(6, pow * 16)
      ..setUint16(8, log)
      ..setUint16(10, n * 16 - pow * 16);
    var offset = 12 + n * 16;
    final body = BytesBuilder();
    var headAt = 0;
    for (var i = 0; i < n; i++) {
      final data = tables[tags[i]]!;
      final padded = Uint8List((data.length + 3) & ~3)..setRange(0, data.length, data);
      if (tags[i] == 'head') headAt = offset;
      for (var k = 0; k < 4; k++) {
        dir.setUint8(12 + i * 16 + k, tags[i].codeUnitAt(k));
      }
      dir
        ..setUint32(12 + i * 16 + 4, _checksum(padded))
        ..setUint32(12 + i * 16 + 8, offset)
        ..setUint32(12 + i * 16 + 12, data.length);
      body.add(padded);
      offset += padded.length;
    }
    final font =
        (BytesBuilder()
              ..add(dir.buffer.asUint8List())
              ..add(body.takeBytes()))
            .takeBytes();
    ByteData.sublistView(font).setUint32(headAt + 8, (0xB1B0AFBA - _checksum(font)) & 0xFFFFFFFF);
    return font;
  }

  static int _checksum(Uint8List data) {
    final view = ByteData.sublistView(data);
    var sum = 0;
    for (var i = 0; i + 3 < data.length; i += 4) {
      sum = (sum + view.getUint32(i)) & 0xFFFFFFFF;
    }
    final rest = data.length % 4;
    if (rest != 0) {
      var last = 0;
      for (var k = 0; k < 4; k++) {
        last = (last << 8) | (k < rest ? data[data.length - rest + k] : 0);
      }
      sum = (sum + last) & 0xFFFFFFFF;
    }
    return sum;
  }
}

/// Resultado de [TrueTypeFont.subset]: o arquivo novo e o número novo de cada
/// glifo original.
class TrueTypeSubset {
  const TrueTypeSubset(this.bytes, this.newGlyph);
  final Uint8List bytes;
  final Map<int, int> newGlyph;
}

/// Uma fonte TrueType embutida no PDF como Type0/CIDFontType2 com
/// codificação Identity-H: o texto é escrito pelo número de glifo da fonte
/// original (o CID), e o `ToUnicode` permite copiar e pesquisar.
///
/// Só os glifos usados vão para o arquivo (subset, com nome `ABCDEF+Nome`);
/// o `CIDToGIDMap` liga o número original ao número no subset.
class PdfEmbeddedFont {
  PdfEmbeddedFont(this.font, this.resourceName, {this.weight = 400, this.italic = false});

  final TrueTypeFont font;
  final String resourceName;

  /// Peso e estilo declarados no registro (os do `pubspec.yaml`).
  final int weight;
  final bool italic;

  final Map<int, int> _usedGlyphs = {}; // glifo → code point

  /// Algum glifo foi usado; fontes não usadas não vão para o arquivo.
  bool get isUsed => _usedGlyphs.isNotEmpty;

  /// Glifo do code point, registrando o uso para o `ToUnicode` e o `/W`.
  int glyph(int codePoint) {
    final g = font.glyphFor(codePoint);
    _usedGlyphs.putIfAbsent(g, () => codePoint);
    return g;
  }

  bool has(int codePoint) => font.glyphFor(codePoint) != 0;

  /// Avanço do glifo em milésimos do tamanho da fonte (espaço de texto PDF).
  double advance1000(int glyph) => font.advanceOf(glyph) * 1000 / font.unitsPerEm;

  PdfRef write(PdfWriter w) {
    double s(int v) => v * 1000 / font.unitsPerEm;
    final glyphs = _usedGlyphs.keys.toList()..sort();
    final subset = font.subset(glyphs, cmap: {for (final e in _usedGlyphs.entries) e.value: e.key});
    final name = '${_subsetTag(glyphs)}+${font.postScriptName}';
    final fontFile = w.addStream({'Length1': subset.bytes.length}, subset.bytes);
    final cidToGid = Uint8List(((glyphs.isEmpty ? 0 : glyphs.last) + 1) * 2);
    for (final g in glyphs) {
      final n = subset.newGlyph[g]!;
      cidToGid[g * 2] = n >> 8;
      cidToGid[g * 2 + 1] = n & 0xFF;
    }
    final descriptor = w.add(<String, Object>{
      'Type': const PdfName('FontDescriptor'),
      'FontName': PdfName(name),
      'Flags': 32 | (font.fixedPitch ? 1 : 0) | (font.italicAngle != 0 ? 64 : 0),
      'FontBBox': [for (final v in font.bbox) s(v)],
      'ItalicAngle': font.italicAngle,
      'Ascent': s(font.ascender),
      'Descent': s(font.descender),
      'CapHeight': s(font.capHeight == 0 ? font.ascender : font.capHeight),
      'StemV': font.weightClass >= 600 ? 140 : 80,
      'FontFile2': fontFile,
    });
    final widths = StringBuffer('[');
    for (final g in glyphs) {
      widths.write('$g [${PdfWriter.num(advance1000(g))}] ');
    }
    widths.write(']');
    final cid = w.add(<String, Object>{
      'Type': const PdfName('Font'),
      'Subtype': const PdfName('CIDFontType2'),
      'BaseFont': PdfName(name),
      'CIDSystemInfo': <String, Object>{'Registry': 'Adobe', 'Ordering': 'Identity', 'Supplement': 0},
      'FontDescriptor': descriptor,
      'W': PdfRaw(widths.toString()),
      'CIDToGIDMap': w.addStream({}, cidToGid),
    });
    final toUnicode = w.addStream({}, _toUnicodeCMap(glyphs).codeUnits);
    return w.add(<String, Object>{
      'Type': const PdfName('Font'),
      'Subtype': const PdfName('Type0'),
      'BaseFont': PdfName(name),
      'Encoding': const PdfName('Identity-H'),
      'DescendantFonts': [cid],
      'ToUnicode': toUnicode,
    });
  }

  /// Seis letras maiúsculas derivadas dos glifos usados, como a
  /// especificação pede para fontes em subset.
  static String _subsetTag(List<int> glyphs) {
    var h = 0x811C9DC5;
    for (final g in glyphs) {
      h = ((h ^ g) * 0x01000193) & 0xFFFFFFFF;
    }
    final b = StringBuffer();
    for (var i = 0; i < 6; i++) {
      b.writeCharCode(0x41 + h % 26);
      h ~/= 26;
    }
    return b.toString();
  }

  String _toUnicodeCMap(List<int> glyphs) {
    final b = StringBuffer()
      ..writeln('/CIDInit /ProcSet findresource begin')
      ..writeln('12 dict begin')
      ..writeln('begincmap')
      ..writeln('/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def')
      ..writeln('/CMapName /Adobe-Identity-UCS def')
      ..writeln('/CMapType 2 def')
      ..writeln('1 begincodespacerange')
      ..writeln('<0000> <FFFF>')
      ..writeln('endcodespacerange');
    final mapped = glyphs.where((g) => g != 0).toList();
    for (var i = 0; i < mapped.length; i += 100) {
      final chunk = mapped.sublist(i, i + 100 > mapped.length ? mapped.length : i + 100);
      b.writeln('${chunk.length} beginbfchar');
      for (final g in chunk) {
        final units = String.fromCharCode(_usedGlyphs[g]!).codeUnits;
        final hex = units.map((u) => u.toRadixString(16).padLeft(4, '0')).join();
        b.writeln('<${g.toRadixString(16).padLeft(4, '0')}> <$hex>');
      }
      b.writeln('endbfchar');
    }
    b
      ..writeln('endcmap')
      ..writeln('CMapName currentdict /CMap defineresource pop')
      ..writeln('end')
      ..writeln('end');
    return b.toString();
  }
}
