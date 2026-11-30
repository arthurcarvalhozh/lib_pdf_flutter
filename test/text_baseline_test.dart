// A linha de base do PDF é a que o Flutter pinta, linha por linha. O Flutter
// não informa essa altura (ele a arredonda ao pintar, e o `LineMetrics` dá
// outra), então o teste a mede na imagem do texto pintado.
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/build.dart';
import 'support/test_fonts.dart';

const _style = TextStyle(
  inherit: false,
  textBaseline: TextBaseline.alphabetic,
  fontFamily: 'Montserrat',
  color: Color(0xFF000000),
);

/// Folga do topo, para caber o que passa da primeira linha.
const _top = 20.0;

class _Case {
  const _Case(this.span, {this.strut, this.behavior, this.scaler = TextScaler.noScaling});

  final InlineSpan Function(double size) span;
  final StrutStyle Function(double size)? strut;
  final TextHeightBehavior? behavior;
  final TextScaler scaler;
}

TextSpan _lines(TextStyle style) => TextSpan(text: 'H\nH\nH', style: style);

final _cases = <String, _Case>{
  'sem altura': _Case((s) => _lines(_style.copyWith(fontSize: s))),
  'height 1': _Case((s) => _lines(_style.copyWith(fontSize: s, height: 1))),
  'height 1,5': _Case((s) => _lines(_style.copyWith(fontSize: s, height: 1.5))),
  'height par': _Case(
    (s) => _lines(_style.copyWith(fontSize: s, height: 1.6, leadingDistribution: TextLeadingDistribution.even)),
  ),
  'strut': _Case(
    (s) => _lines(_style.copyWith(fontSize: s)),
    strut: (s) => StrutStyle(fontFamily: 'Montserrat', fontSize: s * 1.3),
  ),
  'strut com leading': _Case(
    (s) => _lines(_style.copyWith(fontSize: s)),
    strut: (s) => StrutStyle(fontFamily: 'Montserrat', fontSize: s, leading: 0.7),
  ),
  'strut forçado': _Case(
    (s) => _lines(_style.copyWith(fontSize: s)),
    strut: (s) => StrutStyle(fontFamily: 'Montserrat', fontSize: s, height: 1.4, forceStrutHeight: true),
  ),
  'strut forçado com leading': _Case(
    (s) => _lines(_style.copyWith(fontSize: s)),
    strut: (s) => StrutStyle(fontFamily: 'Montserrat', fontSize: s, leading: 0.5, forceStrutHeight: true),
  ),
  'TextHeightBehavior': _Case(
    (s) => _lines(_style.copyWith(fontSize: s, height: 1.8)),
    behavior: const TextHeightBehavior(applyHeightToFirstAscent: false, applyHeightToLastDescent: false),
  ),
  'texto ampliado': _Case((s) => _lines(_style.copyWith(fontSize: s)), scaler: const TextScaler.linear(1.15)),
  'tamanhos misturados': _Case(
    (s) => TextSpan(
      style: _style.copyWith(fontSize: s * 0.6),
      children: [
        const TextSpan(text: 'H\nH'),
        TextSpan(
          text: 'H',
          style: TextStyle(fontSize: s),
        ),
        const TextSpan(text: 'H\nH'),
      ],
    ),
  ),
};

/// A base de cada linha, na imagem: onde termina a tinta.
Future<List<double>> _painted(TextPainter painter) async {
  const scale = 10, width = 400, height = 1600;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(scale.toDouble())
    ..translate(0, _top);
  painter.paint(canvas, Offset.zero);
  final image = await recorder.endRecording().toImage(width, height);
  final pixels = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  final bottoms = <double>[];
  var inside = false;
  for (var y = 0; y < height; y++) {
    var ink = false;
    for (var x = 0; x < width && !ink; x++) {
      ink = pixels[(y * width + x) * 4 + 3] > 128;
    }
    if (inside && !ink) bottoms.add(y / scale);
    inside = ink;
  }
  return bottoms;
}

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  for (final MapEntry(key: name, value: c) in _cases.entries) {
    testWidgets('a linha de base é a do Flutter: $name', (tester) async {
      for (final size in [10.0, 12.0, 14.0, 15.0, 16.0, 18.0, 22.0]) {
        final span = c.span(size);
        final strut = c.strut?.call(size);
        final painter = TextPainter(
          text: span,
          textDirection: TextDirection.ltr,
          strutStyle: strut,
          textHeightBehavior: c.behavior,
          textScaler: c.scaler,
        )..layout();
        final expected = (await tester.runAsync(() => _painted(painter)))!;
        painter.dispose();
        expect(expected, hasLength(3), reason: 'tamanho $size: a medida precisa separar as linhas');

        final (_, pdf) = await buildDocument(
          tester,
          () => PdfDocument(
            fonts: fonts,
            pages: [
              MultiPage(
                format: const PdfPageFormat(100, 300),
                margin: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: _top),
                    child: Text.rich(span, strutStyle: strut, textHeightBehavior: c.behavior, textScaler: c.scaler),
                  ),
                ],
              ),
            ],
          ),
        );
        final content = pdf.pageContents.single;
        final found = {
          for (final m in RegExp(r'1 0 0 -1 [-\d.]+ ([-\d.]+) Tm').allMatches(content)) double.parse(m[1]!),
        };
        expect(found.length, 3, reason: 'tamanho $size');
        for (final (i, y) in found.indexed) {
          expect(y, closeTo(expected[i], 0.11), reason: 'tamanho $size, linha ${i + 1}');
        }
      }
    });
  }
}
