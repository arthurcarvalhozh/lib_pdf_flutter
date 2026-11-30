// Texto e fontes (etapa 5): subset, escolha da fonte por caractere,
// carregamento pelo pubspec, estilos sintéticos, decorações, reticências e
// WidgetSpan. A aparência é conferida contra o Flutter em
// text_visual_test.dart; aqui ficam as contas exatas.
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';
import 'package:lib_pdf/src/text/truetype.dart';

import 'support/build.dart';
import 'support/pdf_words.dart';
import 'support/test_fonts.dart';

void main() {
  late List<PdfFont> fonts;
  late PdfFont chinese;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
    chinese = await loadChineseTestFont();
  });

  /// Nomes das fontes usadas nos operadores `Tf`.
  Set<String> usedFonts(String ops) => RegExp(r'/(F\d+) [\d.]+ Tf').allMatches(ops).map((m) => m.group(1)!).toSet();

  group('subset', () {
    testWidgets('só os glifos usados vão para o arquivo, com nome ABCDEF+', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [const Text('Ação')]);
      expect(result.bytes.length, lessThan(30000));
      expect(RegExp(r'/BaseFont /[A-Z]{6}\+Montserrat-Regular').hasMatch(pdf.text), isTrue);
      // Fontes registradas e não usadas (SemiBold e Bold) ficam de fora.
      expect(RegExp(r'/FontFile2').allMatches(pdf.text).length, 1);
      expect(pdf.text, contains('/CIDToGIDMap '));
      expect(pdf.unicodeCodePoints, containsAll('Ação'.runes));
    });

    test('o subset é uma fonte válida com os mesmos contornos e avanços', () {
      final original = TrueTypeFont(File('test/fixtures/fonts/Montserrat-Regular.ttf').readAsBytesSync());
      final used = [for (final c in 'Ação'.runes) original.glyphFor(c)];
      final subset = original.subset(used, cmap: {for (final c in 'Ação'.runes) c: original.glyphFor(c)});
      final font = TrueTypeFont(subset.bytes);
      // .notdef, os 4 glifos e os componentes dos acentuados (ç e ã).
      expect(font.numGlyphs, greaterThan(5));
      expect(font.numGlyphs, lessThan(12));
      expect(subset.newGlyph[0], 0);
      for (final g in used) {
        expect(font.advanceOf(subset.newGlyph[g]!), original.advanceOf(g));
      }
      expect(font.unitsPerEm, original.unitsPerEm);
      expect(subset.bytes.length, lessThan(original.bytes.length ~/ 20));
      // Soma de verificação do arquivo inteiro: 0xB1B0AFBA, como manda o
      // formato.
      final data = ByteData.sublistView(subset.bytes);
      var sum = 0;
      for (var i = 0; i + 3 < subset.bytes.length; i += 4) {
        sum = (sum + data.getUint32(i)) & 0xFFFFFFFF;
      }
      expect(sum, 0xB1B0AFBA);
    });

    test('com cmap, o subset mapeia os caracteres para os glifos novos', () {
      final original = TrueTypeFont(File('test/fixtures/fonts/Montserrat-Regular.ttf').readAsBytesSync());
      final cmap = {for (final c in 'AZ€'.runes) c: original.glyphFor(c)};
      final font = TrueTypeFont(original.subset(cmap.values, cmap: cmap).bytes);
      for (final c in 'AZ€'.runes) {
        expect(font.glyphFor(c), isNot(0));
        expect(font.advanceOf(font.glyphFor(c)), original.advanceOf(original.glyphFor(c)));
      }
      expect(font.glyphFor('B'.runes.first), 0);
    });

    test('fonte variável CFF2 é recusada com mensagem clara', () {
      final bytes = Uint8List(28);
      ByteData.sublistView(bytes)
        ..setUint32(0, 0x4F54544F) // OTTO
        ..setUint16(4, 1);
      bytes.setRange(12, 16, 'CFF2'.codeUnits);
      expect(
        () => TrueTypeFont(bytes),
        throwsA(isA<FormatException>().having((e) => e.message, 'message', contains('CFF2'))),
      );
    });
  });

  group('fontes CFF (Type 3)', () {
    testWidgets('ícones do MaterialIcons saem em vetor, um desenho por glifo', (tester) async {
      final icons = await loadMaterialIcons();
      final (result, pdf) = await buildPdf(
        tester,
        [...fonts, icons],
        [
          const Row(children: [Icon(Icons.check_circle), Icon(Icons.warning), Icon(Icons.check_circle)]),
        ],
      );
      expect(result.warnings, isEmpty);
      expect(result.imageCount, 0);
      expect(pdf.text, contains('/Subtype /Type3'));
      // Dois glifos diferentes, cada um com o seu desenho.
      expect(RegExp(r'/CharProcs << /g\d+ \d+ 0 R /g\d+ \d+ 0 R >>').hasMatch(pdf.text), isTrue);
      final glyph = pdf.streams.values.firstWhere((s) => s.contains(' d1\n'));
      expect(glyph, matches(RegExp(r'^\d+ 0 -?\d+ -?\d+ -?\d+ -?\d+ d1\n[\s\S]* c\n[\s\S]*f\n$')));
      expect(pdf.unicodeCodePoints, containsAll([Icons.check_circle.codePoint, Icons.warning.codePoint]));
    });

    final cjk = File('/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc');
    testWidgets('fonte CJK CFF em coleção (.ttc): texto em vetor e copiável', (tester) async {
      final bytes = cjk.readAsBytesSync();
      // A face chinesa simplificada da coleção.
      final face = [for (var i = 0; i < TrueTypeFont.faceCount(bytes); i++) i]
          .firstWhere((i) => TrueTypeFont(bytes, faceIndex: i).postScriptName.startsWith('NotoSansCJKsc'));
      final font = PdfFont(family: 'NotoSansCJK', bytes: bytes, faceIndex: face);
      // O Flutter carrega a primeira face da coleção (japonesa); os
      // ideogramas têm a mesma largura em todas.
      await tester.runAsync(
        () => (FontLoader('NotoSansCJK')..addFont(Future.value(ByteData.sublistView(bytes)))).load(),
      );
      final (result, pdf) = await buildPdf(
        tester,
        [...fonts, font],
        [
          const Text('报告详情 Relatório', style: TextStyle(fontFamilyFallback: ['NotoSansCJK'])),
        ],
      );
      expect(result.warnings, isEmpty);
      expect(result.rasterizedTextCount, 0);
      expect(pdf.text, contains('/Subtype /Type3'));
      expect(pdf.unicodeCodePoints, containsAll('报告详情'.runes));
      expect(result.bytes.length, lessThan(60000));
    }, skip: !cjk.existsSync());
  });

  group('escolha da fonte', () {
    testWidgets('caractere que a família não tem sai em outra fonte registrada, sem imagem', (tester) async {
      final (result, pdf) = await buildPdf(
        tester,
        [...fonts, chinese],
        [const Text('Relatório 报告详情', style: TextStyle(fontFamily: 'Montserrat'))],
      );
      expect(result.rasterizedTextCount, 0);
      expect(usedFonts(pdf.pageContents.single).length, 2);
      expect(pdf.unicodeCodePoints, containsAll('报告详情'.runes));
      // Sem fontFamilyFallback, o Flutter do teste mede o chinês com a fonte
      // de teste dele, não com a registrada no PDF: a lib avisa. No app, a
      // fonte registrada tem de ser a mesma que o Flutter usa na tela.
      expect(result.warnings.keys.single, contains('larguras diferentes das medidas pelo Flutter'));
    });

    testWidgets('com fontFamilyFallback, o Flutter e o PDF usam a mesma fonte: sem aviso', (tester) async {
      final (result, _) = await buildPdf(
        tester,
        [...fonts, chinese],
        [
          const Text(
            'Relatório 报告详情',
            style: TextStyle(fontFamily: 'Montserrat', fontFamilyFallback: ['DroidSansFallback']),
          ),
        ],
      );
      expect(result.warnings, isEmpty);
    });

    testWidgets('caractere sem fonte nenhuma: o parágrafo vira imagem, com aviso', (tester) async {
      final (result, _) = await buildPdf(tester, fonts, [const Text('Nota ★')]);
      expect(result.rasterizedTextCount, 1);
      expect(result.warnings.keys.single, contains('U+2605'));
    });

    // Sem cor, o Flutter pinta de branco: no papel o texto sumiria.
    group('o parágrafo que vira imagem e não diz a cor', () {
      const style = TextStyle(fontFamily: 'Montserrat', fontSize: 20);
      const black = Color(0xFF000000);
      final cases = <String, Widget Function(TextStyle)>{
        'simples': (s) => RichText(
          text: TextSpan(text: '\u2605 Nota', style: s),
        ),
        'várias linhas, à direita': (s) => RichText(
          textAlign: TextAlign.right,
          text: TextSpan(text: '\u2605 uma nota comprida que passa de uma linha e quebra', style: s),
        ),
        'com um widget no meio': (s) => RichText(
          text: TextSpan(
            style: s,
            children: const [
              TextSpan(text: '\u2605 '),
              WidgetSpan(
                child: SizedBox(width: 30, height: 30, child: ColoredBox(color: Color(0xFF404040))),
              ),
              TextSpan(text: ' fim'),
            ],
          ),
        ),
        'cortado pela altura': (s) => SizedBox(
          height: 12,
          child: RichText(
            text: TextSpan(text: '\u2605 gjpq', style: s),
          ),
        ),
        'um trecho com cor própria': (s) => RichText(
          text: TextSpan(
            text: '\u2605 preto ',
            style: s,
            children: const [
              TextSpan(
                text: 'cinza',
                style: TextStyle(color: Color(0xFFBBBBBB)),
              ),
            ],
          ),
        ),
      };
      for (final MapEntry(key: name, value: widget) in cases.entries) {
        testWidgets('sai como o preto: $name', (tester) async {
          if (!hasPdfToText) return markTestSkipped('poppler-utils não instalado');
          Future<Uint8List> draw(TextStyle style) async {
            final (result, _) = await buildPdf(tester, fonts, [
              const SizedBox(height: 30),
              Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: 200, child: widget(style)),
              ),
            ]);
            expect(result.rasterizedTextCount, 1);
            return _gray(result.bytes);
          }

          final drawn = await draw(style);
          expect(drawn.reduce(min), lessThan(60));
          expect(drawn, await draw(style.copyWith(color: black)));
        });
      }

      testWidgets('o que tem cor ou foreground a mantém', (tester) async {
        if (!hasPdfToText) return markTestSkipped('poppler-utils não instalado');
        for (final own in [
          style.copyWith(color: const Color(0xFFDDDDDD)),
          style.copyWith(foreground: Paint()..color = const Color(0xFFDDDDDD)),
        ]) {
          final (result, _) = await buildPdf(tester, fonts, [
            RichText(
              text: TextSpan(text: '\u2605\u2605', style: own),
            ),
          ]);
          expect(result.rasterizedTextCount, 1);
          expect(_gray(result.bytes).reduce(min), inInclusiveRange(200, 235));
        }
      });
    });

    testWidgets('família desconhecida: avisa e usa a padrão', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [
        const Text('Texto', style: TextStyle(fontFamily: 'Inexistente')),
      ]);
      expect(result.warnings.keys, contains(contains('"Inexistente"')));
      expect(usedFonts(pdf.pageContents.single), hasLength(1));
    });

    testWidgets('fontes do pubspec são carregadas pelo FontManifest.json', (tester) async {
      final bundle = _FakeBundle({
        'FontManifest.json': utf8.encode(
          jsonEncode([
            {
              'family': 'Montserrat',
              'fonts': [
                for (final f in ['Regular', 'SemiBold', 'Bold']) {'asset': 'fonts/Montserrat-$f.ttf'},
              ],
            },
          ]),
        ),
        for (final f in ['Regular', 'SemiBold', 'Bold'])
          'fonts/Montserrat-$f.ttf': File('test/fixtures/fonts/Montserrat-$f.ttf').readAsBytesSync(),
      });
      final (result, pdf) = await buildDocument(
        tester,
        () => PdfDocument(
          textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 10),
          bundle: bundle,
          pages: [
            MultiPage(
              children: const [
                Text('Regular'),
                Text('Negrito', style: TextStyle(fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      );
      expect(result.warnings, isEmpty);
      expect(usedFonts(pdf.pageContents.single), hasLength(2));
      expect(RegExp(r'/BaseFont /[A-Z]{6}\+Montserrat-Bold').hasMatch(pdf.text), isTrue);
    });

    testWidgets('o peso escolhe a face como o Flutter (regra do CSS3)', (tester) async {
      final (_, pdf) = await buildPdf(tester, fonts, [
        for (final w in [FontWeight.w100, FontWeight.w400, FontWeight.w500, FontWeight.w600, FontWeight.w800])
          Text('${w.value}', style: TextStyle(fontWeight: w)),
      ]);
      final ops = pdf.pageContents.single;
      final faces = [for (final m in RegExp(r'/(F\d+) [\d.]+ Tf').allMatches(ops)) m.group(1)];
      // 100 → Regular (só há mais pesadas), 400 → Regular, 500 → Regular
      // (nada entre 500 e 500, depois as mais leves), 600 → SemiBold,
      // 800 → Bold.
      expect(faces, ['F1', 'F1', 'F1', 'F2', 'F3']);
    });
  });

  group('estilos sintéticos', () {
    testWidgets('itálico sem face itálica inclina 1/4, como o Skia', (tester) async {
      final (_, pdf) = await buildPdf(tester, fonts, [
        const Text('Itálico', style: TextStyle(fontStyle: FontStyle.italic)),
      ]);
      expect(pdf.pageContents.single, contains('1 0 0.25 -1 '));
    });

    testWidgets('negrito sintético só com 200 de diferença ou mais', (tester) async {
      final (_, pdf) = await buildPdf(tester, fonts, [
        const Text('Bold', style: TextStyle(fontWeight: FontWeight.w700)),
        const Text('Black', style: TextStyle(fontWeight: FontWeight.w900)),
      ]);
      final ops = pdf.pageContents.single;
      expect(RegExp(r'2 Tr').allMatches(ops), hasLength(1));
      // O traço e o modo de texto ficam isolados num q/Q.
      expect(ops, matches(RegExp(r'q [\d.]+ w 0 j 0 0 0 RG BT .*? 2 Tr .*? ET Q')));
    });
  });

  group('linha a linha', () {
    testWidgets('reticências no fim da linha medida pelo Flutter', (tester) async {
      const text = 'abc def ghi jkl mno';
      const style = TextStyle(fontFamily: 'Montserrat', fontSize: 10);
      final (_, pdf) = await buildPdf(tester, fonts, [
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 50,
            child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
          ),
        ),
      ]);
      final tp = TextPainter(
        text: const TextSpan(text: text, style: style),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 50);
      final end = tp.computeLineMetrics().single.width;
      tp.dispose();
      final ops = pdf.pageContents.single;
      final runs = RegExp(r'1 0 0 -1 ([\d.]+) [\d.]+ Tm \[(.*?)\] TJ').allMatches(ops).toList();
      // A última escrita é a reticência, no fim da linha (a margem já está
      // no `cm` da página).
      expect(runs, hasLength(2));
      expect(double.parse(runs.last.group(1)!), closeTo(end, 0.01));
      expect(pdf.unicodeCodePoints, contains(0x2026));
      // O texto cortado não vai para o PDF.
      expect(pdf.unicodeCodePoints, isNot(contains('m'.runes.first)));
    });

    testWidgets('sublinhado, tachado e fundo saem como traços e retângulos', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [
        const Text('Sublinhado', style: TextStyle(decoration: TextDecoration.underline)),
        const Text('Tachado', style: TextStyle(decoration: TextDecoration.lineThrough)),
        const Text('Fundo', style: TextStyle(backgroundColor: Color(0xFFFFFF00))),
      ]);
      expect(result.warnings, isEmpty);
      final ops = pdf.pageContents.single;
      expect(RegExp(r' m\n[\d.]+ [\d.]+ l\nS').allMatches(ops), hasLength(2));
      expect(ops, contains('1 1 0 rg'));
    });

    testWidgets('WidgetSpan: o filho é pintado no lugar dele, dentro do texto', (tester) async {
      final (result, pdf) = await buildPdf(tester, fonts, [
        const Text.rich(
          TextSpan(
            children: [
              TextSpan(text: 'Antes '),
              WidgetSpan(
                child: SizedBox(width: 10, height: 10, child: ColoredBox(color: Color(0xFF00FF00))),
              ),
              TextSpan(text: ' depois'),
            ],
          ),
        ),
      ]);
      expect(result.warnings, isEmpty);
      final ops = pdf.pageContents.single;
      expect(ops, contains('0 1 0 rg'));
      // O caractere de substituição do WidgetSpan (U+FFFC) não é escrito.
      expect(pdf.unicodeCodePoints, isNot(contains(0xFFFC)));
    });
  });
}

/// AssetBundle em memória, para o teste do FontManifest.json.
class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.files);
  final Map<String, List<int>> files;

  @override
  Future<ByteData> load(String key) async {
    final bytes = files[key];
    if (bytes == null) throw FlutterError('asset não encontrado: $key');
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

/// Os tons (0 a 255) da primeira página de [pdf], vista no Poppler.
Uint8List _gray(Uint8List pdf) {
  final dir = Directory.systemTemp.createTempSync('lib_pdf');
  try {
    final file = File('${dir.path}/a.pdf')..writeAsBytesSync(pdf);
    final run = Process.runSync('pdftoppm', ['-r', '72', '-gray', '-singlefile', file.path, '${dir.path}/a']);
    expect(run.exitCode, 0, reason: '${run.stderr}');
    final bytes = File('${dir.path}/a.pgm').readAsBytesSync();
    // "P5\n<largura> <altura>\n255\n" e um byte por pixel.
    final size = latin1.decode(bytes.sublist(3, 20)).split(RegExp(r'\s')).take(2).map(int.parse).toList();
    return bytes.sublist(bytes.length - size[0] * size[1]);
  } finally {
    dir.deleteSync(recursive: true);
  }
}
