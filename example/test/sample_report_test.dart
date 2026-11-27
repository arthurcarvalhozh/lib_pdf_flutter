import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';
import 'package:lib_pdf_example/report/sample_data.dart';
import 'package:lib_pdf_example/report/sample_report.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // No `flutter test` as fontes do pubspec não são carregadas no motor; a
    // lib, por sua vez, as acha sozinha no FontManifest.json, sem `fonts:`.
    final loader = FontLoader('Montserrat');
    for (final file in ['Regular', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Montserrat-$file.ttf'));
    }
    await loader.load();
  });

  testWidgets('o relatório de exemplo sai em vetor, com fl_chart e qr_flutter', (tester) async {
    final result = await tester.runAsync(
      () => PdfDocument(
        title: 'Relatório de exemplo',
        textStyle: const TextStyle(fontFamily: 'Montserrat', fontSize: 9, color: Colors.black),
        pages: [MultiPage(children: SampleReport(SampleData()).children)],
      ).buildWithReport(),
    );

    // Para conferir a olho: build/exemplo/relatorio_exemplo.pdf
    File('build/exemplo/relatorio_exemplo.pdf')
      ..createSync(recursive: true)
      ..writeAsBytesSync(result!.bytes);

    expect(result.pageCount, 2);
    // O único ponto não vetorial é o texto de TextPainter no desenho livre,
    // de propósito (ver docs/prova-de-conceito.md).
    expect(result.rasterizedTextCount, 1);
    expect(result.warnings.keys, ['texto pintado por painter (drawParagraph) rasterizado']);
  });
}
