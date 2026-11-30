import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// Uma palavra do PDF, como um leitor independente (o Poppler) a vê.
class PdfWord {
  const PdfWord(this.page, this.text, this.box);

  /// A partir de 1.
  final int page;
  final String text;
  final Rect box;

  @override
  String toString() => '$text@$page(${box.top.toStringAsFixed(1)})';
}

/// Se o `pdftotext` (poppler-utils) está instalado. O CI o instala.
final bool hasPdfToText = () {
  try {
    return Process.runSync('pdftotext', ['-v']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}();

/// As palavras de cada página, com a posição. Marca o teste como pulado se o
/// `pdftotext` não estiver instalado.
List<PdfWord> pdfWords(Uint8List bytes) {
  if (!hasPdfToText) {
    markTestSkipped('pdftotext (poppler-utils) não instalado');
    return const [];
  }
  final dir = Directory.systemTemp.createTempSync('lib_pdf_words');
  try {
    final pdf = File('${dir.path}/a.pdf')..writeAsBytesSync(bytes);
    final result = Process.runSync('pdftotext', ['-bbox', pdf.path, '-']);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final words = <PdfWord>[];
    var page = 0;
    final re = RegExp(r'<page |<word xMin="(\S+)" yMin="(\S+)" xMax="(\S+)" yMax="(\S+)">(.*?)</word>');
    for (final m in re.allMatches(result.stdout as String)) {
      if (m.group(1) == null) {
        page++;
        continue;
      }
      double n(int i) => double.parse(m.group(i)!);
      final text = m.group(5)!.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&amp;', '&');
      words.add(PdfWord(page, text, Rect.fromLTRB(n(1), n(2), n(3), n(4))));
    }
    return words;
  } finally {
    dir.deleteSync(recursive: true);
  }
}

extension PdfWords on List<PdfWord> {
  /// Em que páginas [text] aparece, na ordem.
  List<int> pagesOf(String text) => [
    for (final w in this)
      if (w.text == text) w.page,
  ];

  /// A página da única ocorrência de [text].
  int pageOf(String text) {
    final pages = pagesOf(text);
    expect(pages, hasLength(1), reason: '"$text" tem de aparecer uma vez só');
    return pages.single;
  }

  PdfWord word(String text) => firstWhere((w) => w.text == text, orElse: () => fail('"$text" não aparece no PDF'));
}
