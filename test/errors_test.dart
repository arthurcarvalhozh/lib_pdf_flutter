// Widgets que falham ao montar, ao medir e ao pintar.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/build.dart';
import 'support/pdf_inspector.dart';
import 'support/pdf_words.dart';
import 'support/test_fonts.dart';

class _Fails extends StatelessWidget {
  const _Fails();

  @override
  Widget build(BuildContext context) => throw StateError('falhou de propósito');
}

class _FailingPainter extends CustomPainter {
  const _FailingPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(500, 500)
      ..save();
    canvas.clipRect(Rect.zero);
    throw StateError('pintura falhou');
  }

  @override
  bool shouldRepaint(_FailingPainter oldDelegate) => false;
}

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  /// Gera o PDF recolhendo os erros que o app recebe, e confere que os
  /// tratadores dele foram devolvidos.
  Future<(PdfBuildResult, PdfInspector, List<FlutterErrorDetails>)> build(
    WidgetTester tester,
    List<Widget> children,
  ) async {
    final errors = <FlutterErrorDetails>[];
    final onError = FlutterError.onError;
    final errorBuilder = ErrorWidget.builder;
    void handler(FlutterErrorDetails details) => errors.add(details);
    FlutterError.onError = handler;
    try {
      final (result, pdf) = await buildPdf(tester, fonts, children, format: const PdfPageFormat(300, 400));
      expect(FlutterError.onError, same(handler));
      expect(ErrorWidget.builder, same(errorBuilder));
      return (result, pdf, errors);
    } finally {
      FlutterError.onError = onError;
    }
  }

  Future<PdfBuildException> buildFails(WidgetTester tester, List<Widget> children) async {
    final onError = FlutterError.onError;
    final errorBuilder = ErrorWidget.builder;
    void handler(FlutterErrorDetails details) {}
    FlutterError.onError = handler;
    try {
      Object? error;
      await tester.runAsync(() async {
        try {
          await PdfDocument(
            fonts: fonts,
            pages: [MultiPage(children: children)],
          ).build();
        } on Object catch (e) {
          error = e;
        }
      });
      expect(FlutterError.onError, same(handler));
      expect(ErrorWidget.builder, same(errorBuilder));
      expect(error, isA<PdfBuildException>());
      return error! as PdfBuildException;
    } finally {
      FlutterError.onError = onError;
    }
  }

  testWidgets('um widget que lança vira uma caixa pequena, e o resto sai', (tester) async {
    final (result, _, errors) = await build(tester, const [Text('antes'), _Fails(), Text('depois')]);
    expect(result.pageCount, 1);
    expect(result.warnings.keys, ['erro ao montar um widget: Bad state: falhou de propósito']);
    expect(errors, hasLength(1), reason: 'o app é avisado do erro, uma vez');
    final words = pdfWords(result.bytes);
    final texts = words.map((w) => w.text);
    expect(texts, containsAll(['antes', 'depois', 'propósito']));
    final height =
        words.firstWhere((w) => w.text == 'depois').box.top - words.firstWhere((w) => w.text == 'antes').box.bottom;
    expect(height, lessThan(40));
  });

  testWidgets('dois widgets que lançam contam no aviso', (tester) async {
    final (result, _, _) = await build(tester, const [_Fails(), _Fails()]);
    expect(result.warnings.values.single, 2);
  });

  for (final (name, widget) in <(String, Widget)>[
    ('Expanded', const Expanded(child: Text('a'))),
    ('Spacer', const Spacer()),
    ('Flexible justo', const Flexible(fit: FlexFit.tight, child: Text('a'))),
  ]) {
    testWidgets('$name direto no MultiPage explica o que fazer', (tester) async {
      final error = await buildFails(tester, [const Text('a'), widget]);
      expect(error.message, contains('Expanded, Flexible ou Spacer'));
      expect(error.message, contains('SizedBox'));
      expect(error.details, isNotNull);
      expect('$error', startsWith('PdfBuildException: '));
      // O próximo PDF não herda o erro.
      final (result, _, _) = await build(tester, const [Text('ok')]);
      expect(result.warnings, isEmpty);
    });
  }

  testWidgets('outro erro de layout vem com a mensagem do Flutter', (tester) async {
    final error = await buildFails(tester, [
      const Row(
        children: [
          Text('a'),
          SizedBox(height: 20, child: VerticalDivider()),
          Column(children: [Spacer()]),
        ],
      ),
    ]);
    expect(error.message, isNotEmpty);
    expect(error.details!.library, 'rendering library');
  });

  testWidgets('erro ao pintar: o widget fica de fora, e o resto da página sai no lugar', (tester) async {
    final (result, pdf, errors) = await build(tester, const [
      Text('antes'),
      SizedBox(height: 40, child: CustomPaint(painter: _FailingPainter())),
      Text('depois'),
    ]);
    expect(result.warnings.keys, ['erro ao pintar um widget: Bad state: pintura falhou']);
    expect(errors, hasLength(1));
    final ops = pdf.pageContents.single;
    expect(
      RegExp(r'^q$', multiLine: true).allMatches(ops).length,
      RegExp(r'^Q$', multiLine: true).allMatches(ops).length,
    );
    final after = pdfWords(result.bytes).firstWhere((w) => w.text == 'depois');
    expect(after.box.left, closeTo(const EdgeInsets.all(40).left, 60));
  });

  testWidgets('erro ao pintar dentro de um grupo com opacidade não estraga o arquivo', (tester) async {
    final (result, pdf, errors) = await build(tester, const [
      Opacity(
        opacity: 0.5,
        child: Column(
          children: [
            Text('antes'),
            SizedBox(height: 40, width: 40, child: CustomPaint(painter: _FailingPainter())),
            Text('meio'),
          ],
        ),
      ),
      Text('depois'),
    ]);
    expect(result.warnings.keys, ['erro ao pintar um widget: Bad state: pintura falhou']);
    expect(errors, hasLength(1));
    expect(pdf.formContents, hasLength(1));
    expect(pdfWords(result.bytes).map((w) => w.text), containsAll(['antes', 'meio', 'depois']));
  });

  testWidgets('conteúdo que não cabe gera um aviso, sem a faixa amarela', (tester) async {
    final (result, pdf, _) = await build(tester, const [
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 50,
          child: Row(
            children: [SizedBox(width: 90, height: 10, child: ColoredBox(color: Color(0xFF0000FF)))],
          ),
        ),
      ),
    ]);
    expect(result.warnings.keys.single, contains('overflowed by 40 pixels'));
    expect(pdf.imageCount, 0);
    final fills = RegExp(r'([\d.]+ [\d.]+ [\d.]+) rg').allMatches(pdf.allContents).map((m) => m[1]).toSet();
    expect(fills, {'0 0 1'});
  });
}
