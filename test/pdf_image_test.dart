import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';
import 'package:lib_pdf/src/image/jpeg.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'support/build.dart';
import 'support/pdf_images.dart';
import 'support/test_fonts.dart';

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  group('JPEG', () {
    testWidgets('vai para o arquivo como está, sem decodificar', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [Image(image: fixtureImage('foto_1.jpg'))]);
      expect(result.warnings, isEmpty);
      final MapEntry(key: id, value: dict) = pdf.images.entries.single;
      expect(dict, contains('/Filter /DCTDecode'));
      expect(dict, contains('/Width 96'));
      expect(dict, contains('/Height 64'));
      expect(latin1.encode(pdf.streams[id]!), imageFixture('foto_1.jpg').readAsBytesSync());
    });

    testWidgets('progressivo, cinza e com perfil sRGB também vão como estão', (tester) async {
      for (final name in ['foto_progressiva', 'foto_cinza', 'foto_srgb']) {
        final (_, pdf) = await buildPdf(tester, fonts, [Image(image: fixtureImage('$name.jpg'))]);
        final dict = pdf.images.values.single;
        expect(dict, contains('/DCTDecode'), reason: name);
        expect(dict, contains(name == 'foto_cinza' ? '/DeviceGray' : '/DeviceRGB'), reason: name);
      }
    });

    testWidgets('com rotação no EXIF é desenhado girado, sem recomprimir', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [Image(image: fixtureImage('foto_6.jpg'))]);
      expect(result.warnings, isEmpty);
      final dict = pdf.images.values.single;
      expect(dict, contains('/DCTDecode'));
      expect(dict, contains('/Width 64'), reason: 'o arquivo guarda a foto deitada');
      expect(pdf.objects.values.where((d) => d.contains('/Matrix [0 -1 1 0 0 1]')), hasLength(1));
    });

    testWidgets('CMYK e perfil de cor diferente do sRGB vão pelos pixels', (tester) async {
      for (final name in ['foto_cmyk', 'foto_outro_perfil']) {
        final info = JpegInfo.parse(imageFixture('$name.jpg').readAsBytesSync())!;
        expect(info.canEmbed, isFalse, reason: name);
      }
      final (_, pdf) = await buildPdf(tester, fonts, [Image(image: fixtureImage('foto_outro_perfil.jpg'))]);
      expect(pdf.images.values.single, isNot(contains('DCTDecode')));
    });

    testWidgets('reduzido ao decodificar (cacheWidth) vai no tamanho reduzido', (tester) async {
      final (_, pdf) = await buildPdf(tester, fonts, [
        Image.memory(imageFixture('foto_1.jpg').readAsBytesSync(), cacheWidth: 48),
      ]);
      final dict = pdf.images.values.single;
      expect(dict, isNot(contains('DCTDecode')));
      expect(dict, contains('/Width 48'));
    });

    test('o leitor de cabeçalho reconhece tamanho, componentes e orientação', () {
      for (var orientation = 1; orientation <= 8; orientation++) {
        final info = JpegInfo.parse(imageFixture('foto_$orientation.jpg').readAsBytesSync())!;
        expect(info.orientation, orientation);
        expect((info.displayWidth, info.displayHeight), (96, 64));
        expect(info.components, 3);
      }
      expect(JpegInfo.parse(imageFixture('foto_cinza.jpg').readAsBytesSync())!.components, 1);
      expect(JpegInfo.parse(imageFixture('foto_cmyk.jpg').readAsBytesSync())!.components, 4);
    });

    test('arquivo que não é JPEG, ou truncado em qualquer ponto, não quebra', () {
      expect(JpegInfo.parse(imageFixture('logo.png').readAsBytesSync()), isNull);
      expect(JpegInfo.parse(Uint8List(0)), isNull);
      final bytes = imageFixture('foto_srgb.jpg').readAsBytesSync();
      for (var n = 0; n < bytes.length; n += 7) {
        JpegInfo.parse(Uint8List.sublistView(bytes, 0, n));
      }
    });
  });

  group('outros formatos', () {
    testWidgets('transparência vira SMask', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [Image(image: fixtureImage('logo.png'))]);
      expect(result.warnings, isEmpty);
      expect(pdf.images.values.single, matches(RegExp(r'/SMask \d+ 0 R')));
    });

    testWidgets('até 256 cores vai indexada, com as cores do arquivo', (tester) async {
      final (_, pdf) = await buildPdf(tester, fonts, [Image(image: fixtureImage('poucas_cores.png'))]);
      final dict = pdf.images.values.single;
      expect(dict, contains('/ColorSpace [/Indexed /DeviceRGB 2 <3949abfffffffdd835>]'));
      expect(dict, isNot(contains('/SMask')));
    });

    testWidgets('a mesma imagem em dois lugares entra uma vez', (tester) async {
      final image = fixtureImage('logo.png');
      final (result, _) = await buildPdf(tester, fonts, [Image(image: image), Image(image: image, width: 50)]);
      expect(result.imageCount, 1);
    });
  });

  group('espera o carregamento', () {
    testWidgets('Image.file e DecorationImage', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [
        Image.file(imageFixture('foto_2.jpg')),
        Container(
          height: 50,
          decoration: BoxDecoration(image: DecorationImage(image: FileImage(imageFixture('foto_3.jpg')))),
        ),
      ]);
      expect(result.warnings, isEmpty);
      expect(result.imageCount, 2);
      expect(pdf.images.values.every((d) => d.contains('/DCTDecode')), isTrue);
    });

    testWidgets('Image.asset usa a variante de maior resolução', (tester) async {
      final bundle = _TestBundle({
        'logo.png': imageFixture('poucas_cores.png').readAsBytesSync(),
        '3.0x/logo.png': imageFixture('logo.png').readAsBytesSync(),
      });
      final (result, pdf) = await buildPdf(tester, fonts, [
        DefaultAssetBundle(bundle: bundle, child: Image.asset('logo.png')),
      ]);
      expect(result.warnings, isEmpty);
      expect(pdf.images.values.single, contains('/Width 240'));
    });

    testWidgets('FutureBuilder, inclusive dentro de LayoutBuilder', (tester) async {
      Future<String> load() => Future.delayed(const Duration(milliseconds: 30), () => 'pronto');
      late final future = load();
      final (result, pdf) = await buildPdf(tester, fonts, [
        LayoutBuilder(
          builder: (context, _) =>
              FutureBuilder(future: future, builder: (context, snapshot) => Text(snapshot.data ?? 'carregando')),
        ),
      ]);
      expect(result.warnings, isEmpty);
      expect(pdf.unicodeCodePoints, containsAll('pronto'.runes.toSet()));
      expect(pdf.unicodeCodePoints, isNot(contains('d'.runes.single)), reason: 'não é o texto de espera');
    });

    testWidgets('frameBuilder e FadeInImage saem prontos, sem a transição', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [
        Image(
          image: fixtureImage('foto_4.jpg'),
          frameBuilder: (context, child, frame, synchronous) => synchronous ? child : const Text('carregando'),
        ),
        FadeInImage(placeholder: fixtureImage('poucas_cores.png'), image: fixtureImage('foto_5.jpg')),
      ]);
      expect(result.warnings, isEmpty);
      expect(pdf.pageContents.single, isNot(contains('BT')));
      expect(pdf.images.values.where((d) => d.contains('/DCTDecode')), hasLength(2));
    });

    testWidgets('imagem que não carrega vira aviso, sem quebrar a geração', (tester) async {
      final (result, _) = await buildPdf(tester, fonts, [
        Image.file(File('test/fixtures/images/nao_existe.jpg'), errorBuilder: (_, _, _) => const Text('sem imagem')),
      ]);
      expect(result.pageCount, 1);
      expect(result.imageCount, 0);
      expect(result.warnings.keys.single, startsWith('imagem não carregada'));
    });

    testWidgets('o que não carrega a tempo fica de fora, com aviso', (tester) async {
      final (result, _) = await buildDocument(
        tester,
        () => PdfDocument(
          fonts: fonts,
          loadTimeout: const Duration(milliseconds: 80),
          pages: [
            MultiPage(
              children: [FutureBuilder(future: Completer<void>().future, builder: (_, _) => const Text('espera'))],
            ),
          ],
        ),
      );
      expect(result.warnings.keys.single, startsWith('conteúdo assíncrono não carregou em 80 ms'));
    });
  });

  testWidgets('QrImageView sai em vetor', (tester) async {
    final (result, pdf) = await buildPdf(tester, fonts, [
      Center(child: QrImageView(data: 'https://exemplo.invalid/validar', size: 120)),
    ]);
    expect(result.warnings, isEmpty);
    expect(result.imageCount, 0);
    expect(RegExp(r' re\nf\n').allMatches(pdf.pageContents.single).length, greaterThan(150));
  });
}

class _TestBundle extends CachingAssetBundle {
  _TestBundle(this.files);
  final Map<String, Uint8List> files;

  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage({
        'logo.png': [
          {'asset': 'logo.png'},
          {'asset': '3.0x/logo.png', 'dpr': 3.0},
        ],
      })!;
    }
    final bytes = files[key];
    if (bytes == null) throw FlutterError('sem o asset $key');
    return ByteData.sublistView(bytes);
  }
}
