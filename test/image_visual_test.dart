// Comparação visual da etapa 6 (imagens, SVG e QR), com o mesmo método de
// canvas_visual_test.dart:
//   flutter test test/image_visual_test.dart && python3 tool/visual_diff.py
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'support/pdf_images.dart';
import 'support/svg_samples.dart';
import 'support/test_fonts.dart';
import 'support/visual.dart';

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  // O terceiro valor: se o caso tem de sair sem nenhum aviso.
  final cases = <String, (Size, Widget Function(), bool)>{
    'imagens_jpeg': (const Size(320, 160), _jpegs, true),
    'imagens_png': (const Size(320, 160), _pngs, true),
    'svg': (const Size(320, 240), _svgs, true),
    'svg_filtro_de_cor': (const Size(320, 80), _tinted, true),
    'svg_rasterizado': (const Size(120, 120), () => _svg(SvgSamples.pattern, 100), false),
    'qr': (const Size(320, 140), _qrs, true),
    'cabecalho': (const Size(540, 100), _header, true),
  };

  for (final MapEntry(key: name, value: (size, build, clean)) in cases.entries) {
    testWidgets('caso visual: $name', (tester) async {
      final result = await runVisualCase(tester, name: name, size: size, build: build, fonts: fonts);
      if (clean) expect(result.warnings, isEmpty);
    });
  }
}

Widget _grid(List<Widget> children) => Padding(
  padding: const EdgeInsets.all(8),
  child: Wrap(spacing: 8, runSpacing: 8, children: children),
);

Widget _svg(String source, double size, {ColorFilter? filter}) =>
    SvgPicture.string(source, width: size, height: size, colorFilter: filter);

Widget _jpegs() => _grid([
  for (var orientation = 1; orientation <= 8; orientation++)
    Image(image: fixtureImage('foto_$orientation.jpg'), width: 66, height: 44, fit: BoxFit.fill),
  for (final name in ['foto_progressiva', 'foto_cinza', 'foto_srgb'])
    Image(image: fixtureImage('$name.jpg'), width: 66, height: 44, fit: BoxFit.fill),
]);

Widget _pngs() => Container(
  color: const Color(0xFFEEEEEE),
  child: _grid([
    Image(image: fixtureImage('logo.png'), width: 120, height: 40),
    Image(image: fixtureImage('logo.png'), width: 60, height: 20),
    Image(image: fixtureImage('poucas_cores.png'), width: 64, height: 32),
    Container(
      width: 90,
      height: 60,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        image: DecorationImage(image: fixtureImage('foto_6.jpg'), fit: BoxFit.cover),
      ),
    ),
    CircleAvatar(radius: 30, backgroundImage: fixtureImage('foto_1.jpg')),
    Opacity(
      opacity: 0.5,
      child: Image(image: fixtureImage('foto_8.jpg'), width: 90, height: 60, fit: BoxFit.fill),
    ),
  ]),
);

Widget _svgs() => _grid([
  _svg(SvgSamples.paths, 96),
  _svg(SvgSamples.gradients, 96),
  _svg(SvgSamples.layers, 96),
  SvgPicture.string(SvgSamples.text, width: 160, height: 60),
  SvgPicture.string(SvgSamples.withImage('test/fixtures/images/foto_1.jpg'), width: 96, height: 64),
]);

Widget _tinted() => _grid([
  _svg(SvgSamples.icon, 48),
  _svg(SvgSamples.icon, 48, filter: const ColorFilter.mode(Color(0xFFE53935), BlendMode.srcIn)),
  _svg(SvgSamples.paths, 48, filter: const ColorFilter.mode(Color(0xFF1E88E5), BlendMode.modulate)),
  _svg(
    SvgSamples.gradients,
    48,
    filter: const ColorFilter.matrix([
      0.2126, 0.7152, 0.0722, 0, 0, //
      0.2126, 0.7152, 0.0722, 0, 0,
      0.2126, 0.7152, 0.0722, 0, 0,
      0, 0, 0, 1, 0,
    ]),
  ),
  Opacity(opacity: 0.4, child: _svg(SvgSamples.paths, 48)),
]);

const _url = 'https://exemplo.invalid/validar?id=0123456789abcdef0123456789abcdef';

Widget _qrs() => _grid([
  QrImageView(data: _url, size: 120, padding: EdgeInsets.zero),
  QrImageView(
    data: _url,
    size: 76,
    padding: const EdgeInsets.all(4),
    backgroundColor: const Color(0xFFFDD835),
    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.circle, color: Color(0xFF1E88E5)),
    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.circle, color: Color(0xFF000000)),
  ),
  QrImageView(
    data: _url,
    size: 84,
    padding: EdgeInsets.zero,
    errorCorrectionLevel: QrErrorCorrectLevel.H,
    embeddedImage: fixtureImage('poucas_cores.png'),
    embeddedImageStyle: const QrEmbeddedImageStyle(size: Size(20, 10)),
  ),
]);

/// O cabeçalho do relatório: logo do app, logo do cliente e QR.
Widget _header() => Padding(
  padding: const EdgeInsets.all(8),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Image(image: fixtureImage('logo.png'), width: 150),
      const Text('RELATÓRIO DE TESTE', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
      Image(image: fixtureImage('foto_6.jpg'), height: 60),
      Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: const Color(0xFF1E88E5), borderRadius: BorderRadius.circular(2)),
        child: Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(color: const Color(0xFFFFFFFF), borderRadius: BorderRadius.circular(2)),
          child: QrImageView(data: _url, size: 76, padding: EdgeInsets.zero),
        ),
      ),
    ],
  ),
);
