// Os widgets do Material num documento de verdade: texto copiável nos campos,
// caixas que passam de uma página e animações no estado final.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/build.dart';
import 'support/pdf_inspector.dart';
import 'support/pdf_words.dart';
import 'support/test_fonts.dart';

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = [...await loadTestFonts(), await loadMaterialIcons()];
  });

  Future<(PdfBuildResult, PdfInspector)> build(WidgetTester tester, List<Widget> children) =>
      buildPdf(tester, fonts, children, format: const PdfPageFormat(300, 400));

  Iterable<String> texts(PdfBuildResult result) => pdfWords(result.bytes).map((w) => w.text);

  group('campo de texto', () {
    testWidgets('o texto é texto, não imagem', (tester) async {
      final (result, pdf) = await build(tester, [
        TextFormField(
          initialValue: 'ABC-1D23',
          decoration: const InputDecoration(labelText: 'Placa', border: OutlineInputBorder()),
        ),
      ]);
      expect(pdf.imageCount, 0);
      expect(result.warnings, isEmpty);
      expect(texts(result), containsAll(['ABC-1D23', 'Placa']));
    });

    testWidgets('vazio, mostra a dica', (tester) async {
      final (result, _) = await build(tester, [const TextField(decoration: InputDecoration(hintText: 'observações'))]);
      expect(result.warnings, isEmpty);
      expect(texts(result), ['observações']);
    });

    testWidgets('senha continua escondida, também no texto copiável', (tester) async {
      final (result, _) = await build(tester, [
        TextField(obscureText: true, controller: TextEditingController(text: 'segredo')),
      ]);
      expect(texts(result).join(), isNot(contains('segredo')));
    });

    testWidgets('não desenha cursor nem seleção', (tester) async {
      final (_, pdf) = await build(tester, [
        TextField(
          autofocus: true,
          decoration: null,
          cursorColor: const Color(0xFFFF0000),
          controller: TextEditingController(text: 'abc')
            ..selection = const TextSelection(baseOffset: 0, extentOffset: 3),
        ),
      ]);
      expect(pdf.allContents, isNot(contains('1 0 0 rg')));
      final fills = RegExp(r'^f$', multiLine: true).allMatches(pdf.allContents);
      expect(fills, isEmpty);
    });

    testWidgets('de muitas linhas, passa de uma página sem cortar nem repetir linha', (tester) async {
      final lines = [for (var i = 0; i < 80; i++) 'linha$i'];
      final (result, _) = await build(tester, [
        TextField(controller: TextEditingController(text: lines.join('\n')), maxLines: null, decoration: null),
      ]);
      expect(result.pageCount, greaterThan(2));
      expect(result.warnings, isEmpty);
      final found = texts(result);
      if (found.isNotEmpty) expect(found, lines);
    });

    testWidgets('com letra sem fonte, vai como imagem, com aviso', (tester) async {
      final (result, pdf) = await build(tester, [
        TextField(controller: TextEditingController(text: 'a压'), decoration: null),
      ]);
      expect(pdf.imageCount, 1);
      expect(result.warnings, isNotEmpty);
    });
  });

  group('caixas', () {
    for (final (name, box) in <(String, Widget Function(Widget))>[
      ('Card', (child) => Card(elevation: 0, child: child)),
      ('Card.outlined', (child) => Card.outlined(child: child)),
      ('Material', (child) => Material(color: const Color(0xFFEEEEEE), child: child)),
      ('Ink', (child) => Ink(color: const Color(0xFFEEEEEE), child: child)),
    ]) {
      testWidgets('$name maior que a página se divide entre as linhas', (tester) async {
        final lines = [for (var i = 0; i < 60; i++) 'linha$i'];
        final (result, _) = await build(tester, [
          box(Column(children: [for (final line in lines) Text(line)])),
        ]);
        expect(result.pageCount, greaterThan(1));
        expect(result.warnings.keys.where((w) => !w.contains('drawShadow')), isEmpty);
        final found = texts(result);
        if (found.isNotEmpty) expect(found, lines);
      });
    }

    testWidgets('um desenho com borda (CustomPaint) não se divide', (tester) async {
      final (result, _) = await build(tester, [
        const SizedBox(height: 250, child: Text('antes')),
        Card.outlined(
          child: CustomPaint(
            painter: _Line(),
            child: const SizedBox(height: 150, width: 200, child: Text('desenho')),
          ),
        ),
      ]);
      expect(result.pageCount, 2);
      final words = pdfWords(result.bytes);
      if (words.isNotEmpty) expect(words.firstWhere((w) => w.text == 'desenho').page, 2);
    });
  });

  group('animações', () {
    testWidgets('as implícitas saem no estado final', (tester) async {
      final (result, pdf) = await build(tester, [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 100),
          duration: const Duration(seconds: 5),
          builder: (_, v, _) => Text('v${v.round()}'),
        ),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 1, end: 0),
          duration: const Duration(seconds: 5),
          curve: Curves.easeInOutBack,
          builder: (_, v, _) => Text('w${v.round()}'),
        ),
      ]);
      expect(result.warnings, isEmpty);
      expect(pdf.pageCount, 1);
      expect(texts(result), ['v100', 'w0']);
    });

    testWidgets('a que só começa depois de um Future também', (tester) async {
      // O documento é montado dentro do `runAsync`: com o relógio falso do
      // teste, o Future não terminaria.
      final (result, _) = await buildDocument(
        tester,
        () => PdfDocument(
          fonts: fonts,
          pages: [
            MultiPage(
              children: [
                FutureBuilder(
                  future: Future<int>.delayed(const Duration(milliseconds: 10), () => 7),
                  builder: (_, s) => TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: (s.data ?? 0).toDouble()),
                    duration: const Duration(seconds: 5),
                    builder: (_, v, _) => Text('v${v.round()}'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
      expect(result.warnings, isEmpty);
      expect(texts(result), ['v7']);
    });

    testWidgets('a que começa quando outra termina também', (tester) async {
      var second = false;
      final (result, _) = await build(tester, [
        StatefulBuilder(
          builder: (_, setState) => Column(
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(seconds: 1),
                onEnd: () => setState(() => second = true),
                builder: (_, v, _) => Text('a${v.round()}'),
              ),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: second ? 9 : 0),
                duration: const Duration(seconds: 1),
                builder: (_, v, _) => Text('b${v.round()}'),
              ),
            ],
          ),
        ),
      ]);
      expect(result.warnings, isEmpty);
      expect(texts(result), ['a1', 'b9']);
    });

    testWidgets('controlador parado no meio do caminho não gera aviso', (tester) async {
      final controller = AnimationController(
        vsync: const TestVSync(),
        duration: const Duration(seconds: 1),
        value: 0.5,
      );
      addTearDown(controller.dispose);
      final (result, _) = await build(tester, [
        FadeTransition(opacity: controller, child: const Text('a')),
        SizeTransition(
          sizeFactor: CurvedAnimation(parent: controller, curve: Curves.linear),
          child: const Text('b'),
        ),
        RotationTransition(turns: ReverseAnimation(controller), child: const Text('c')),
      ]);
      expect(result.warnings, isEmpty);
    });

    testWidgets('controlador andando gera aviso', (tester) async {
      final controller = AnimationController(vsync: const TestVSync(), duration: const Duration(seconds: 1));
      unawaited(controller.forward());
      for (final widget in [
        FadeTransition(opacity: controller, child: const Text('a')),
        ScaleTransition(
          scale: CurvedAnimation(parent: controller, curve: Curves.linear),
          child: const Text('b'),
        ),
        RotationTransition(turns: ReverseAnimation(ProxyAnimation(controller)), child: const Text('c')),
      ]) {
        final (result, _) = await build(tester, [widget]);
        expect(result.warnings.keys, ['animação em andamento pintada no estado inicial']);
      }
      controller.dispose();
    });
  });
}

class _Line extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawLine(Offset.zero, size.bottomRight(Offset.zero), Paint());

  @override
  bool shouldRepaint(_Line oldDelegate) => false;
}
