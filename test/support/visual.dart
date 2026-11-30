import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'pdf_validator.dart';
import 'shadows.dart';
import 'widget_catalog.dart';

/// Pixels por ponto da imagem de referência (o `tool/visual_diff.py`
/// renderiza o PDF na mesma resolução e compara as duas reduzidas à
/// metade).
///
/// É a densidade da tela nos testes: a sombra de elevação é calculada para ela.
const visualRatio = 3.0;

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
/// mesmo estilo de texto padrão que o PDF usa (Montserrat 10, preto) e o mesmo
/// fundo branco: um modo de mistura depende do que está embaixo.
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
              child: ColoredBox(
                color: const Color(0xFFFFFFFF),
                child: SizedBox.fromSize(size: size, child: child),
              ),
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

/// Um widget do catálogo, num app com tema e textos traduzidos: a tela vai
/// para o PNG, e o PDF herda tudo pelo `context`.
Future<PdfBuildResult> runWidgetCase(
  WidgetTester tester, {
  required CatalogEntry entry,
  required List<PdfFont> fonts,
}) async {
  final size = entry.size;
  final key = GlobalKey();
  late PdfBuildResult result;
  await withShadows(() async {
    tester.view
      ..devicePixelRatio = visualRatio
      ..physicalSize = const Size(800, 800) * visualRatio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: catalogTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQueryData(size: size, devicePixelRatio: 3, disableAnimations: true),
          child: child!,
        ),
        home: DefaultTextStyle(
          style: const TextStyle(),
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              // Um `Ink` pinta no `Material`, que tem de estar na imagem.
              child: ColoredBox(
                color: const Color(0xFFFFFFFF),
                child: Material(
                  type: MaterialType.transparency,
                  child: SizedBox.fromSize(
                    size: size,
                    child: Builder(builder: entry.build),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 500));
    }
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final png = (await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: visualRatio);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;
    final context = key.currentContext!;
    result = (await tester.runAsync(
      () => PdfDocument(
        context: context,
        fonts: fonts,
        creationDate: DateTime.utc(2026),
        pages: [
          MultiPage(
            format: PdfPageFormat(size.width, size.height),
            margin: EdgeInsets.zero,
            children: [
              SizedBox.fromSize(
                size: size,
                child: Builder(builder: entry.build),
              ),
            ],
          ),
        ],
      ).buildWithReport(),
    ))!;
    expect(result.pageCount, 1);
    expect(validatePdf(result.bytes), isEmpty);
    final name = entry.name.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), '_');
    final folder = entry.compare ? 'build/visual' : 'build/pdfs';
    Directory(folder).createSync(recursive: true);
    if (entry.compare) File('$folder/widget_$name.png').writeAsBytesSync(png);
    File('$folder/widget_$name.pdf').writeAsBytesSync(result.bytes);
    // A tela continua como estava.
    expect(key.currentContext, same(context));
  });
  return result;
}

ThemeData catalogTheme() => ThemeData(colorSchemeSeed: const Color(0xFF2563EB), fontFamily: 'Montserrat');
