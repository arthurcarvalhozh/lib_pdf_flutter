import 'dart:io';

import 'package:flutter/services.dart';
import 'package:lib_pdf/lib_pdf.dart';

/// Montserrat das fixtures, registrada no motor do Flutter (no `flutter test`
/// as fontes de app não são carregadas sozinhas) e pronta para a lib.
Future<List<PdfFont>> loadTestFonts() async {
  final fonts = [
    for (final file in ['Regular', 'SemiBold', 'Bold'])
      PdfFont(family: 'Montserrat', bytes: File('test/fixtures/fonts/Montserrat-$file.ttf').readAsBytesSync()),
  ];
  final loader = FontLoader('Montserrat');
  for (final f in fonts) {
    loader.addFont(Future.value(ByteData.sublistView(f.bytes)));
  }
  await loader.load();
  return fonts;
}

/// Subset da Droid Sans Fallback (Apache 2.0) com os caracteres dos rótulos
/// de relatório do diagnox e do valvulas em chinês, feito com
/// `tool/subset_font.dart`. Sem latim: como no app, o latim vem da
/// Montserrat e o chinês desta fonte.
Future<PdfFont> loadChineseTestFont() async {
  final font = PdfFont(
    family: 'DroidSansFallback',
    bytes: File('test/fixtures/fonts/DroidSansFallback-subset.ttf').readAsBytesSync(),
  );
  await (FontLoader(font.family)..addFont(Future.value(ByteData.sublistView(font.bytes)))).load();
  return font;
}

/// O MaterialIcons do SDK do Flutter (fonte OpenType CFF), registrado no
/// motor para o `Icon` e pronto para a lib.
Future<PdfFont> loadMaterialIcons() async {
  // O flutter_tester fica em <flutter>/bin/cache/artifacts/engine/...
  final cache = Platform.resolvedExecutable.substring(0, Platform.resolvedExecutable.indexOf('/bin/cache/'));
  final font = PdfFont(
    family: 'MaterialIcons',
    bytes: File('$cache/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync(),
  );
  await (FontLoader(font.family)..addFont(Future.value(ByteData.sublistView(font.bytes)))).load();
  return font;
}
