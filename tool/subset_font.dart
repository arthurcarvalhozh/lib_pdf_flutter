// Gera uma fonte TrueType pequena com só os caracteres pedidos, pelo mesmo
// subset que a lib usa ao embutir fontes no PDF. Serve para as fontes de
// teste em test/fixtures/fonts/.
//
// Uso: dart run tool/subset_font.dart <entrada.ttf> <saída.ttf> <arquivo de texto>
// Entram os caracteres do arquivo de texto, mais o ASCII imprimível.
import 'dart:io';

import 'package:lib_pdf/src/text/truetype.dart';

void main(List<String> args) {
  if (args.length != 3) {
    stderr.writeln('uso: dart run tool/subset_font.dart <entrada.ttf> <saída.ttf> <arquivo de texto>');
    exit(64);
  }
  final font = TrueTypeFont(File(args[0]).readAsBytesSync());
  final codePoints = {
    for (var c = 0x20; c < 0x7F; c++) c,
    ...File(args[2]).readAsStringSync().runes.where((c) => c >= 0x20),
  };
  final cmap = {
    for (final c in codePoints)
      if (font.glyphFor(c) != 0) c: font.glyphFor(c),
  };
  final missing = codePoints.where((c) => !cmap.containsKey(c)).map((c) => String.fromCharCode(c)).join();
  final subset = font.subset(cmap.values, cmap: cmap, withName: true);
  File(args[1]).writeAsBytesSync(subset.bytes);
  stdout.writeln('${cmap.length} caracteres, ${subset.newGlyph.length} glifos, ${subset.bytes.length} bytes');
  if (missing.isNotEmpty) stdout.writeln('sem glifo na fonte: $missing');
}
