import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/pdf_validator.dart';
import 'support/pdf_words.dart';
import 'support/test_fonts.dart';

/// Monta relatórios aleatórios e confere o que tem de valer sempre. Para
/// repetir um caso que falhou ou rodar mais: `PAGINATION_SEEDS=17` ou
/// `PAGINATION_SEEDS=0-500`.
void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  final range = (Platform.environment['PAGINATION_SEEDS'] ?? '0-39').split('-').map(int.parse).toList();
  for (var seed = range.first; seed <= range.last; seed++) {
    testWidgets('paginação aleatória $seed', (tester) async {
      if (!hasPdfToText) return markTestSkipped('pdftotext (poppler-utils) não instalado');
      final report = _Report(Random(seed));
      final result = (await tester.runAsync(
        () => PdfDocument(
          fonts: fonts,
          pages: [
            MultiPage(
              format: const PdfPageFormat(360, _Report.height),
              margin: const EdgeInsets.all(_Report.margin),
              header: (p) => report.header(p),
              footer: (p) => SizedBox(height: 14, child: Text('rodape${p.number}de${p.total}')),
              children: report.children,
            ),
          ],
        ).buildWithReport(),
      ))!;
      File('build/pdfs/aleatorio_$seed.pdf')
        ..createSync(recursive: true)
        ..writeAsBytesSync(result.bytes);
      expect(validatePdf(result.bytes), isEmpty);
      report.check(result, pdfWords(result.bytes));
    });
  }
}

class _Report {
  _Report(this.random) {
    final blocks = 4 + random.nextInt(8);
    for (var i = 0; i < blocks; i++) {
      final before = _next;
      children.add(_block(0));
      _topLevel.add((before, _next));
    }
    _headerHeights = [for (var i = 0; i < 3; i++) random.nextInt(3) * 20.0];
  }

  static const height = 420.0;
  static const margin = 24.0;

  final Random random;
  final List<Widget> children = [];
  late final List<double> _headerHeights;
  var _next = 0;
  var _marks = 0;

  /// Dentro de uma Row, as colunas podem não ter um lugar de quebra em comum:
  /// aí nem tudo fica inteiro.
  var _sideBySide = 0;

  /// Palavras de cada filho do MultiPage: de w(início) a w(fim - 1).
  final List<(int, int)> _topLevel = [];

  /// Grupos pequenos, que têm de sair numa página só: linhas de tabela,
  /// blocos KeepTogether.
  final List<(int, int)> _together = [];

  /// Cabeçalhos repetidos e as palavras do corpo de cada um.
  final List<(String, int, int)> _repeated = [];

  Widget header(PdfPageInfo p) =>
      SizedBox(height: 14 + _headerHeights[p.number % 3], child: Text('cabecalho${p.number}de${p.total}'));

  String _word() => 'w${_next++}';

  Widget _text(int words) => Text(
    [for (var i = 0; i < words; i++) _word()].join(' '),
    style: TextStyle(
      fontSize: [8.0, 9.0, 10.0, 11.5, 13.0][random.nextInt(5)],
      height: [null, 1.0, 1.4, 1.13][random.nextInt(4)],
      fontWeight: random.nextInt(5) == 0 ? FontWeight.bold : null,
    ),
  );

  Widget _card(Widget child) => Container(
    padding: EdgeInsets.all(random.nextInt(14).toDouble()),
    margin: EdgeInsets.symmetric(vertical: random.nextInt(8).toDouble()),
    decoration: BoxDecoration(
      color: random.nextBool() ? const Color(0xFFF0F4FF) : null,
      border: random.nextBool() ? Border.all() : null,
      borderRadius: random.nextBool() ? BorderRadius.circular(6) : null,
    ),
    child: child,
  );

  Widget _column(int depth) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [for (var i = 0; i < 1 + random.nextInt(4); i++) _block(depth + 1)],
  );

  Widget _table(int depth) {
    // Colunas estreitas demais quebrariam as palavras ao meio.
    final columns = 1 + random.nextInt(_sideBySide == 0 ? 3 : 2);
    final rows = 1 + random.nextInt(30);
    final repeat = random.nextBool();
    final name = 'cab${_marks++}x';
    Widget cell(int words) => Padding(
      padding: EdgeInsets.all(random.nextInt(5).toDouble()),
      child: random.nextInt(6) == 0 ? Center(child: _text(words)) : _text(words),
    );

    final start = _next;
    final body = <TableRow>[];
    for (var r = 0; r < rows; r++) {
      final before = _next;
      body.add(
        TableRow(
          decoration: r.isOdd ? const BoxDecoration(color: Color(0xFFF3F3F3)) : null,
          children: [for (var c = 0; c < columns; c++) cell(1 + random.nextInt(4))],
        ),
      );
      if (_sideBySide == 0) _together.add((before, _next));
    }
    if (repeat && _sideBySide == 0) _repeated.add((name, start, _next));
    return Table(
      border: random.nextBool() ? TableBorder.all() : null,
      children: [
        if (repeat)
          TableRow(
            children: [
              RepeatOnEachPage(child: Text(name)),
              for (var c = 1; c < columns; c++) const SizedBox(),
            ],
          ),
        ...body,
      ],
    );
  }

  /// Um gráfico não se divide: o título e o rodapé saem na mesma página.
  Widget _graph() {
    final before = _next;
    final graph = LineGraph(
      series: [
        LineSeries([for (var i = 0; i < 2 + random.nextInt(40); i++) random.nextDouble() * 50]),
      ],
      axis: GraphAxis(format: (v) => 'y${v.toInt()}'),
      footer: [for (var i = 0; i < random.nextInt(3); i++) _word()],
    );
    final widget = random.nextBool() ? GraphCard(title: _word(), child: graph) : graph;
    if (_sideBySide == 0 && _next > before) _together.add((before, _next));
    return widget;
  }

  Widget _block(int depth) {
    switch (random.nextInt(depth > 2 ? 4 : 13)) {
      case 0 || 1:
        return _text(1 + random.nextInt(90));
      case 2:
        return Text(_word(), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold));
      case 3:
        return SizedBox(height: random.nextInt(60).toDouble());
      case 4 || 5:
        return _table(depth);
      case 6:
        return _card(_column(depth));
      case 7:
        return _column(depth);
      case 8:
        _sideBySide++;
        final row = Row(
          crossAxisAlignment: random.nextBool() ? CrossAxisAlignment.start : CrossAxisAlignment.center,
          children: [for (var i = 0; i < 1 + random.nextInt(2); i++) Expanded(child: _column(depth + 1))],
        );
        _sideBySide--;
        return row;
      case 9:
        final before = _next;
        final child = _card(_text(1 + random.nextInt(30)));
        if (_sideBySide == 0) _together.add((before, _next));
        return KeepTogether(child: child);
      case 10:
        return const PageBreak();
      case 11:
        return _graph();
      default:
        return KeepWithNext(child: _text(3));
    }
  }

  void check(PdfBuildResult result, List<PdfWord> words) {
    final pages = <int, int>{};
    final byPage = <int, List<PdfWord>>{};
    for (final w in words) {
      (byPage[w.page] ??= []).add(w);
      // Células coladas: o leitor junta as palavras das duas.
      if (!RegExp(r'^(w\d+)+$').hasMatch(w.text)) continue;
      for (final m in RegExp(r'\d+').allMatches(w.text)) {
        final id = int.parse(m.group(0)!);
        expect(pages, isNot(contains(id)), reason: 'w$id repetida');
        pages[id] = w.page;
      }
      final limit = height - margin - 14;
      expect(w.box.bottom, lessThan(limit + 3), reason: '$w abaixo do conteúdo');
      final top = margin + 14 + _headerHeights[w.page % 3];
      expect(w.box.top, greaterThan(top - 3), reason: '$w acima do conteúdo');
    }
    for (var i = 0; i < _next; i++) {
      expect(pages, contains(i), reason: 'w$i sumiu');
    }
    for (var p = 1; p <= result.pageCount; p++) {
      words.pageOf('cabecalho${p}de${result.pageCount}');
      words.pageOf('rodape${p}de${result.pageCount}');
    }
    for (final (from, to) in _together) {
      expect({for (var i = from; i < to; i++) pages[i]}, hasLength(1), reason: 'w$from a w${to - 1} separadas');
    }
    // Os filhos do MultiPage saem na ordem.
    var last = 1;
    for (final (from, to) in _topLevel) {
      if (from == to) continue;
      final own = [for (var i = from; i < to; i++) pages[i]!];
      expect(own.reduce(min), greaterThanOrEqualTo(last), reason: 'w$from antes do que vem acima');
      last = own.reduce(max);
    }
    for (final (name, from, to) in _repeated) {
      final rows = {for (var i = from; i < to; i++) pages[i]!};
      expect(words.pagesOf(name).toSet(), containsAll(rows), reason: 'cabeçalho $name');
    }
    // Nada por cima de nada.
    for (final MapEntry(key: page, value: all) in byPage.entries) {
      // A caixa de duas palavras que o leitor juntou cobre as duas células.
      final list = all.where((w) => !RegExp(r'\dw').hasMatch(w.text)).toList();
      for (var i = 0; i < list.length; i++) {
        for (var j = i + 1; j < list.length; j++) {
          final overlap = list[i].box.intersect(list[j].box);
          expect(
            overlap.width > 1 && overlap.height > 5,
            isFalse,
            reason: 'página $page: ${list[i]} e ${list[j]} se sobrepõem',
          );
        }
      }
    }
  }
}
