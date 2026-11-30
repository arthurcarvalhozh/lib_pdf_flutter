// Um teste por widget do catálogo: o PDF tem de bater com a tela e só pode
// rasterizar o que o catálogo diz. Os PNGs e PDFs vão para build/visual/:
//   flutter test test/widgets_test.dart && python3 tool/visual_diff.py
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/pdf_images.dart';
import 'support/test_fonts.dart';
import 'support/visual.dart';
import 'support/widget_catalog.dart';

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = [...await loadTestFonts(), await loadMaterialIcons()];
    catalogImage = await decodeImageFromList(imageFixture('foto_1.jpg').readAsBytesSync());
  });

  for (final MapEntry(key: group, value: entries) in widgetCatalog.entries) {
    for (final entry in entries) {
      testWidgets('widget ($group): ${entry.name}', (tester) async {
        final result = await runWidgetCase(tester, entry: entry, fonts: fonts);
        final unexpected = result.warnings.keys.where((w) => !entry.warnings.any(w.startsWith));
        expect(unexpected, isEmpty, reason: 'avisos que o catálogo não prevê');
        for (final warning in entry.warnings) {
          expect(result.warnings.keys.any((w) => w.startsWith(warning)), isTrue, reason: 'faltou o aviso: $warning');
        }
        expect(entry.support == Support.vector, entry.warnings.isEmpty, reason: 'o catálogo se contradiz');
      });
    }
  }

  test('docs/widgets-suportados.md lista o catálogo inteiro', () {
    final file = File('docs/widgets-suportados.md');
    final table = _table();
    const begin = '<!-- catálogo: início -->\n', end = '<!-- catálogo: fim -->';
    final text = file.readAsStringSync();
    final from = text.indexOf(begin) + begin.length, to = text.indexOf(end);
    if (Platform.environment['UPDATE_DOCS'] == '1') {
      file.writeAsStringSync(text.replaceRange(from, to, table));
      return;
    }
    expect(text.substring(from, to), table, reason: 'rode: UPDATE_DOCS=1 flutter test test/widgets_test.dart');
  });
}

String _table() {
  final out = StringBuffer();
  for (final MapEntry(key: group, value: entries) in widgetCatalog.entries) {
    out.write('\n### $group\n\n| Widget | No PDF | Observação |\n|---|---|---|\n');
    for (final e in entries) {
      final name = e.name.replaceFirstMapped(RegExp(r'^[\w.]+'), (m) => '`${m[0]}`');
      final note = e.support == Support.partial && e.note.isNotEmpty ? 'em imagem: ${e.note}' : e.note;
      out.write('| $name | ${e.support.label} | $note |\n');
    }
  }
  return '$out\n';
}
