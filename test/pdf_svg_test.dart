import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';
import 'package:lib_pdf/src/vector/vector_graphic.dart' hide VectorGraphic;
import 'package:lib_pdf/src/vector/vector_graphic.dart' as lib show VectorGraphic;
import 'package:vector_graphics/vector_graphics.dart' show VectorGraphic;

import 'support/build.dart';
import 'support/svg_samples.dart';
import 'support/test_fonts.dart';

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  SvgPicture svg(String source, {ColorFilter? filter, double size = 100}) =>
      SvgPicture.string(source, width: size, height: size, colorFilter: filter);

  testWidgets('caminhos saem em vetor, com as curvas exatas', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [svg(SvgSamples.paths)]);
    expect(result.warnings, isEmpty);
    expect(result.imageCount, 0);
    final ops = pdf.pageContents.single;
    expect(ops, contains('10 50 m\n10 10 50 10 50 50 c\n'), reason: 'os pontos do arquivo, sem amostragem');
    expect(ops, contains('f*\n'), reason: 'fill-rule evenodd');
    expect(ops, contains(' 6 w 1 J '), reason: 'espessura e ponta do traço');
  });

  testWidgets('gradientes viram shading e a transparência deles, máscara', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [svg(SvgSamples.gradients)]);
    expect(result.warnings, isEmpty);
    expect(result.imageCount, 0);
    expect(RegExp(r'/Sh\d+ sh').allMatches(pdf.pageContents.single), hasLength(4));
    expect(pdf.text, contains('/S /Luminosity'));
  });

  testWidgets('recorte, máscara e opacidade de grupo continuam em vetor', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [svg(SvgSamples.layers)]);
    expect(result.warnings, isEmpty);
    expect(result.imageCount, 0);
    expect(RegExp(r'/S /Luminosity').allMatches(pdf.text), hasLength(2));
    expect(pdf.text, contains('/CS /DeviceRGB /I true'), reason: 'o grupo da máscara é isolado');
  });

  testWidgets('o texto do SVG é texto real, copiável', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [SvgPicture.string(SvgSamples.text, width: 160, height: 60)]);
    expect(result.warnings, isEmpty);
    expect(result.rasterizedTextCount, 0);
    expect(pdf.unicodeCodePoints, containsAll('Pressão'.runes.toSet()));
  });

  testWidgets('imagem JPEG dentro do SVG vai sem recomprimir', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [svg(SvgSamples.withImage('test/fixtures/images/foto_1.jpg'))]);
    expect(result.warnings, isEmpty);
    expect(pdf.images.values.single, contains('/DCTDecode'));
  });

  testWidgets('o filtro de cor muda as cores, sem rasterizar', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [
      svg(SvgSamples.icon, filter: const ColorFilter.mode(Color(0xFFFF0000), BlendMode.srcIn)),
    ]);
    expect(result.warnings, isEmpty);
    expect(result.imageCount, 0);
    final ops = pdf.pageContents.single;
    expect(ops, contains('1 0 0 rg'));
    expect(ops, isNot(contains('0 0 0 rg')));
  });

  testWidgets('o filtro de cor não muda a máscara', (tester) async {
    final (_, pdf) = await buildPdf(tester, fonts, [
      svg(SvgSamples.layers, filter: const ColorFilter.mode(Color(0xFFFF0000), BlendMode.srcIn)),
    ]);
    expect(pdf.formContents.where((f) => f.contains('1 1 1 rg')), isNotEmpty, reason: 'o branco da máscara');
  });

  testWidgets('vários SVGs iguais e diferentes, dentro de LayoutBuilder e Row', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [
      LayoutBuilder(
        builder: (context, _) => Row(
          children: [for (var i = 0; i < 3; i++) svg(SvgSamples.icon, size: 20), svg(SvgSamples.paths, size: 20)],
        ),
      ),
    ]);
    expect(result.warnings, isEmpty);
    expect(RegExp(r'12 2 m\n22 20 l\n').allMatches(pdf.pageContents.single), hasLength(3));
  });

  testWidgets('o VectorGraphic, que na tela pinta uma imagem, também sai em vetor', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [
      const VectorGraphic(loader: SvgStringLoader(SvgSamples.icon), width: 50),
    ]);
    expect(result.warnings, isEmpty);
    expect(result.imageCount, 0);
    expect(pdf.pageContents.single, contains('12 2 m\n'));
  });

  testWidgets('o que não tem tradução é rasterizado inteiro, com aviso', (tester) async {
    final (result, _) = await buildPdf(tester, fonts, [svg(SvgSamples.pattern)]);
    expect(result.warnings.keys, contains('SVG com preenchimento com padrão (pattern) rasterizado'));
    expect(result.imageCount, 1);
  });

  testWidgets('SVG com erro não quebra a geração', (tester) async {
    final (result, _) = await buildPdf(tester, fonts, [
      SvgPicture.string('<svg', errorBuilder: (_, _, _) => const Text('sem desenho')),
    ]);
    expect(result.pageCount, 1);
    expect(result.warnings.keys.single, startsWith('desenho vetorial não carregado'));
  });

  test('arquivo truncado em qualquer ponto vira UnsupportedVectorGraphic', () async {
    final data = await const SvgStringLoader(SvgSamples.layers).loadBytes(null);
    expect(lib.VectorGraphic.parse(data).size, const Size(100, 100));
    for (var n = 0; n < data.lengthInBytes; n += 3) {
      try {
        lib.VectorGraphic.parse(ByteData.sublistView(data, 0, n));
      } on UnsupportedVectorGraphic {
        continue;
      }
    }
  });

  test('a lib não depende do flutter_svg nem do qr_flutter', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final dependencies = pubspec.substring(pubspec.indexOf('\ndependencies:'), pubspec.indexOf('\ndev_dependencies:'));
    expect(RegExp(r'^  \w+:', multiLine: true).allMatches(dependencies).map((m) => m.group(0)), ['  flutter:']);
    for (final file in Directory('lib').listSync(recursive: true).whereType<File>()) {
      expect(
        RegExp(r"import 'package:(?!flutter/|lib_pdf/)").hasMatch(file.readAsStringSync()),
        isFalse,
        reason: file.path,
      );
    }
  });
}
