import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'pdf_validator.dart';
import 'shadows.dart';

/// Pixels por ponto da imagem de referência (o `tool/visual_diff.py`
/// renderiza o PDF em 72 × [visualRatio] dpi e compara as duas reduzidas à
/// metade).
const visualRatio = 4.0;

/// Um caso da comparação visual: o widget é pintado pelo Flutter (PNG) e
/// pela lib (PDF do mesmo tamanho), e os dois vão para build/visual/, junto
/// com os avisos (`<caso>.txt`). Devolve o resultado da lib para conferências
/// a mais.
Future<PdfBuildResult> runVisualCase(
  WidgetTester tester, {
  required String name,
  required Size size,
  required Widget Function() build,
  required List<PdfFont> fonts,
}) async {
  late PdfBuildResult result;
  await withShadows(() async {
    final png = await _reference(tester, size, build());
    result = (await tester.runAsync(
      () => PdfDocument(
        fonts: fonts,
        creationDate: DateTime.utc(2026),
        pages: [
          MultiPage(
            format: PdfPageFormat(size.width, size.height),
            margin: EdgeInsets.zero,
            children: [SizedBox.fromSize(size: size, child: build())],
          ),
        ],
      ).buildWithReport(),
    ))!;
    expect(result.pageCount, 1);
    expect(validatePdf(result.bytes), isEmpty);
    Directory('build/visual').createSync(recursive: true);
    File('build/visual/$name.png').writeAsBytesSync(png);
    File('build/visual/$name.pdf').writeAsBytesSync(result.bytes);
    File('build/visual/$name.txt')
        .writeAsStringSync([for (final e in result.warnings.entries) '${e.value}x ${e.key}'].join('\n'));
  });
  return result;
}

/// A pintura do Flutter, num `RepaintBoundary` do tamanho da página, com o
/// mesmo estilo de texto padrão que o PDF usa (Montserrat 10, preto).
Future<List<int>> _reference(WidgetTester tester, Size size, Widget child) async {
  final key = GlobalKey();
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: DefaultTextStyle(
          style: const TextStyle(fontFamily: 'Montserrat', fontSize: 10, color: Color(0xFF000000)),
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox.fromSize(size: size, child: child),
            ),
          ),
        ),
      ),
    ),
  );
  // Imagens, SVGs e FutureBuilders chegam depois do primeiro quadro.
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
  }
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  return (await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: visualRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  }))!;
}
