import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/build.dart';
import 'support/pdf_words.dart';
import 'support/test_fonts.dart';

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  const format = PdfPageFormat(300, 400);
  const margin = EdgeInsets.all(20);
  const bodyTop = 20.0, bodyBottom = 380.0;

  Future<(PdfBuildResult, List<PdfWord>)> build(WidgetTester tester, List<PdfSection> pages) async {
    final (result, _) = await buildDocument(tester, () => PdfDocument(fonts: fonts, pages: pages));
    final words = pdfWords(result.bytes);
    return (result, words);
  }

  Future<(PdfBuildResult, List<PdfWord>)> flow(
    WidgetTester tester,
    List<Widget> children, {
    PdfPageFrameBuilder? header,
    PdfPageFrameBuilder? footer,
    bool keepTitles = true,
  }) => build(tester, [
    MultiPage(
      format: format,
      margin: margin,
      header: header,
      footer: footer,
      keepTitles: keepTitles,
      children: children,
    ),
  ]);

  /// Um bloco de altura exata com uma palavra no topo.
  Widget block(String word, double height) => Container(
    height: height,
    alignment: Alignment.topLeft,
    decoration: BoxDecoration(border: Border.all(color: const Color(0xFFCCCCCC))),
    child: Text(word),
  );

  Widget cell(String text) => Padding(padding: const EdgeInsets.all(4), child: Text(text));

  group('tabela', () {
    // A lista de 30 etapas da bomba de ARLA, como o app a monta: uma Table
    // dentro de um Container com borda, dentro de um Column.
    testWidgets('paginação: a lista de 30 etapas da bomba de ARLA', (tester) async {
      final (result, words) = await build(tester, [
        MultiPage(
          margin: const EdgeInsets.all(15),
          children: [
            const SizedBox(height: 200),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  decoration: BoxDecoration(border: Border.all()),
                  child: Table(
                    border: TableBorder.all(),
                    columnWidths: const {0: FlexColumnWidth(2), 1: FlexColumnWidth(1)},
                    children: [
                      const TableRow(
                        children: [
                          RepeatOnEachPage(
                            child: Padding(
                              padding: EdgeInsets.all(5),
                              child: Center(child: Text('Etapa')),
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.all(5),
                            child: Center(child: Text('Resultado')),
                          ),
                        ],
                      ),
                      for (var i = 1; i <= 30; i++)
                        TableRow(
                          children: [
                            Padding(
                              padding: const EdgeInsets.all(5),
                              child: Text('passo$i', style: const TextStyle(fontSize: 12)),
                            ),
                            Container(
                              color: const Color(0xFFA5D6A7),
                              padding: const EdgeInsets.all(5),
                              child: Center(child: Text('estado$i', style: const TextStyle(fontSize: 12))),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ]);
      expect(result.pageCount, 2);
      expect(result.warnings, isEmpty);
      if (words.isEmpty) return;
      for (var i = 1; i <= 30; i++) {
        expect(words.pageOf('passo$i'), words.pageOf('estado$i'));
        if (i > 1) expect(words.pageOf('passo$i'), greaterThanOrEqualTo(words.pageOf('passo${i - 1}')));
      }
      expect(words.pagesOf('Etapa'), [1, 2]);
      expect(words.pagesOf('Resultado'), [1, 2]);
    });

    testWidgets('paginação: 100 parâmetros, cabeçalho repetido em todas as páginas', (tester) async {
      final (result, words) = await build(tester, [
        MultiPage(
          children: [
            Column(
              children: [
                Table(
                  border: TableBorder.all(),
                  children: [
                    TableRow(
                      children: [
                        RepeatOnEachPage(child: cell('Parâmetro')),
                        cell('Valor'),
                      ],
                    ),
                    for (var i = 1; i <= 100; i++) TableRow(children: [cell('p$i'), cell('v$i')]),
                  ],
                ),
              ],
            ),
          ],
        ),
      ]);
      expect(result.pageCount, greaterThan(2));
      if (words.isEmpty) return;
      for (var i = 1; i <= 100; i++) {
        expect(words.pageOf('p$i'), words.pageOf('v$i'));
      }
      expect(words.pagesOf('Parâmetro'), [for (var p = 1; p <= result.pageCount; p++) p]);
      // O cabeçalho repetido fica em cima, e as linhas, coladas embaixo dele.
      for (var p = 2; p <= result.pageCount; p++) {
        final header = words.firstWhere((w) => w.page == p && w.text == 'Parâmetro');
        final first = words.firstWhere((w) => w.page == p && w.text.startsWith('p'));
        expect(header.box.top, closeTo(words.firstWhere((w) => w.page == 1).box.top, 0.6));
        expect(first.box.top - header.box.top, closeTo(words.word('p2').box.top - words.word('p1').box.top, 0.1));
      }
    });

    testWidgets('paginação: várias linhas de cabeçalho, e uma no meio da tabela', (tester) async {
      TableRow row(String a, {bool repeat = false}) =>
          TableRow(children: [if (repeat) RepeatOnEachPage(child: cell(a)) else cell(a)]);
      final (result, words) = await flow(tester, [
        Table(
          children: [
            row('cab1', repeat: true),
            row('cab2', repeat: true),
            for (var i = 0; i < 25; i++) row('a$i'),
            row('grupoB', repeat: true),
            for (var i = 0; i < 25; i++) row('b$i'),
            row('grupoC', repeat: true),
            for (var i = 0; i < 25; i++) row('c$i'),
          ],
        ),
      ]);
      if (words.isEmpty) return;
      for (var p = 1; p <= result.pageCount; p++) {
        final onPage = [for (final w in words.where((w) => w.page == p)) w.text];
        expect(onPage.take(2), ['cab1', 'cab2'], reason: 'página $p');
        if (p == 1) continue;
        final first = onPage.firstWhere((w) => RegExp(r'^[abc]\d').hasMatch(w));
        final expected = switch (first[0]) {
          'b' => ['grupoB'],
          'c' => ['grupoC'],
          _ => <String>[],
        };
        expect(onPage.skip(2).takeWhile((w) => w != first), expected, reason: 'página $p');
      }
    });

    testWidgets('paginação: a linha da tabela na quebra sai inteira nas duas páginas', (tester) async {
      final (result, pdf) = await buildDocument(
        tester,
        () => PdfDocument(
          fonts: fonts,
          pages: [
            MultiPage(
              format: format,
              margin: margin,
              children: [
                Table(
                  border: TableBorder.all(width: 4),
                  children: [
                    for (var i = 0; i < 12; i++) TableRow(children: [SizedBox(height: 50, child: Text('l$i'))]),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
      expect(result.pageCount, 2);
      // 7 linhas de 50 na primeira página: a quebra é em 350 da faixa, e o
      // recorte inclui 2 pontos para cada lado dela.
      expect(pdf.pageContents[0], contains('0 352 l'));
      expect(pdf.pageContents[1], contains('0 348 m'));
      for (final ops in pdf.pageContents) {
        expect(ops, contains('0 350 m\n260 350 l'));
      }
    });

    testWidgets('paginação: linha da tabela não se divide, nem o cabeçalho fica sozinho', (tester) async {
      final lines = [for (var i = 0; i < 8; i++) 'c$i'].join('\n');
      final (_, words) = await flow(tester, [
        block('antes', 260),
        Table(
          children: [
            TableRow(children: [cell('a')]),
            TableRow(children: [cell('b')]),
            TableRow(children: [cell(lines)]),
          ],
        ),
      ]);
      if (words.isEmpty) return;
      expect({for (var i = 0; i < 8; i++) words.pageOf('c$i')}, {2});

      // Cabem as duas linhas do cabeçalho, mas não a primeira do corpo.
      final (_, headers) = await flow(tester, [
        block('antes', 310),
        Table(
          children: [
            TableRow(children: [RepeatOnEachPage(child: cell('cab1'))]),
            TableRow(children: [RepeatOnEachPage(child: cell('cab2'))]),
            for (var i = 0; i < 4; i++) TableRow(children: [cell('l$i')]),
          ],
        ),
      ]);
      expect([headers.pageOf('cab1'), headers.pageOf('cab2'), headers.pageOf('l0')], [2, 2, 2]);
    });

    testWidgets('paginação: o cabeçalho repetido traz as caixas em volta, mas não o que está ao lado', (tester) async {
      final (result, pdf) = await buildDocument(
        tester,
        () => PdfDocument(
          fonts: fonts,
          pages: [
            MultiPage(
              format: format,
              margin: margin,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Text([for (var i = 0; i < 70; i++) 'lado$i'].join('\n'))),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(border: Border.all(width: 2)),
                        child: Table(
                          children: [
                            const TableRow(children: [RepeatOnEachPage(child: Text('cab'))]),
                            for (var i = 0; i < 60; i++) TableRow(children: [Text('l$i')]),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
      // A borda do Container começa em 130; a tabela, em 142.
      expect(pdf.pageContents[1], contains(RegExp(r'\n130 12 m\n')));
      final words = pdfWords(result.bytes);
      if (words.isEmpty) return;
      expect(words.pagesOf('cab'), [for (var p = 1; p <= result.pageCount; p++) p]);
      for (var i = 0; i < 70; i++) {
        words.pageOf('lado$i');
      }

      // Colunas encostadas, uma de cada lado da tabela.
      Widget side(String prefix, TextAlign align) =>
          Expanded(child: Text([for (var i = 0; i < 70; i++) '$prefix$i'].join('\n'), textAlign: align));
      final (_, close) = await flow(tester, [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            side('esq', TextAlign.right),
            Expanded(
              child: Table(
                children: [
                  const TableRow(
                    children: [RepeatOnEachPage(child: Text('cab', textAlign: TextAlign.center))],
                  ),
                  for (var i = 0; i < 60; i++) TableRow(children: [Text('l$i', textAlign: TextAlign.center)]),
                ],
              ),
            ),
            side('dir', TextAlign.left),
          ],
        ),
      ]);
      for (var i = 0; i < 70; i++) {
        close.pageOf('esq$i');
        close.pageOf('dir$i');
      }
    });

    testWidgets('paginação: linha maior que a página, com células de entrelinhas diferentes', (tester) async {
      String text(String prefix, int n) => [for (var i = 0; i < n; i++) '$prefix$i'].join('\n');
      final (result, words) = await flow(tester, [
        block('antes', 60),
        Table(
          border: TableBorder.all(),
          children: [
            TableRow(
              children: [
                Text(text('a', 60), style: const TextStyle(fontSize: 10, height: 1.31)),
                Text(text('b', 70), style: const TextStyle(fontSize: 9, height: 1.23)),
              ],
            ),
          ],
        ),
        block('depois', 60),
      ]);
      if (words.isEmpty) return;
      expect(result.pageCount, 3);
      for (final (prefix, n) in [('a', 60), ('b', 70)]) {
        for (var i = 0; i < n; i++) {
          final w = words[words.indexWhere((w) => w.text == '$prefix$i')];
          expect(words.pageOf('$prefix$i'), w.page);
          expect(w.box.top, greaterThan(bodyTop - 2), reason: '$w');
          expect(w.box.bottom, lessThan(bodyBottom + 2), reason: '$w');
        }
      }
      expect(words.pageOf('a0'), 1, reason: 'a linha não cabe em página nenhuma: começa onde está');
    });
  });

  group('blocos', () {
    testWidgets('paginação: KeepTogether muda de página inteiro, em qualquer profundidade', (tester) async {
      final (_, words) = await flow(tester, [
        block('antes', 200),
        Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              KeepTogether(child: Column(children: [for (var i = 0; i < 20; i++) Text('k$i')])),
              const Text('depois'),
            ],
          ),
        ),
      ]);
      if (words.isEmpty) return;
      expect({for (var i = 0; i < 20; i++) words.pageOf('k$i')}, {2});
    });

    testWidgets('paginação: sem KeepTogether, o mesmo bloco quebra onde está', (tester) async {
      final (_, words) = await flow(tester, [
        block('antes', 200),
        Column(children: [for (var i = 0; i < 20; i++) Text('k$i')]),
      ]);
      if (words.isEmpty) return;
      expect({for (var i = 0; i < 20; i++) words.pageOf('k$i')}, {1, 2});
    });

    testWidgets('paginação: KeepTogether maior que a página quebra em vez de falhar', (tester) async {
      final (result, words) = await flow(tester, [
        block('antes', 100),
        KeepTogether(child: Column(children: [for (var i = 0; i < 80; i++) Text('k$i')])),
      ]);
      expect(result.warnings, isEmpty);
      if (words.isEmpty) return;
      expect(words.pageOf('k0'), 1, reason: 'não adianta mudar de página: começa onde está');
      for (var i = 0; i < 80; i++) {
        words.pageOf('k$i');
      }
    });

    testWidgets('paginação: imagem e desenho não são cortados; maiores que a página, sim, com aviso', (tester) async {
      Widget paint(double height) => CustomPaint(size: Size(100, height), painter: _Fill());
      final (small, smallWords) = await flow(tester, [
        block('antes', 300),
        Align(alignment: Alignment.centerLeft, child: paint(150)),
        const Text('fim'),
      ]);
      expect(small.pageCount, 2);
      expect(small.warnings, isEmpty);
      if (smallWords.isEmpty) return;
      expect(smallWords.word('fim').box.top, closeTo(bodyTop + 150, 4), reason: 'o desenho abre a página 2');

      final (big, bigWords) = await flow(tester, [
        Align(alignment: Alignment.centerLeft, child: paint(900)),
        const Text('fim'),
      ]);
      expect(big.pageCount, 3);
      expect(big.warnings, {'conteúdo maior que a página cortado': 2});
      expect(bigWords.pageOf('fim'), 3);
    });

    testWidgets('paginação: uma caixa colorida sem nada dentro não é cortada', (tester) async {
      for (final box in <Widget>[
        const ColoredBox(color: Color(0xFF1E88E5)),
        const DecoratedBox(decoration: BoxDecoration(color: Color(0xFF1E88E5))),
        const PhysicalModel(color: Color(0xFF1E88E5)),
      ]) {
        final (_, words) = await flow(tester, [
          block('antes', 300),
          SizedBox(height: 150, child: box),
          const Text('fim'),
        ]);
        if (words.isEmpty) return;
        expect(words.word('fim').box.top, closeTo(bodyTop + 150, 3), reason: '$box');
      }
    });

    testWidgets('paginação: a borda de um cartão não fica sozinha de um lado da quebra', (tester) async {
      // O cartão tem 2 linhas e 40 pontos de espaço interno: sem cuidado, a
      // quebra deixaria só o espaço de cima (ou o de baixo) numa página.
      for (final before in [300.0, 310.0, 320.0, 330.0, 340.0]) {
        final (_, words) = await flow(tester, [
          SizedBox(height: before, child: const Text('antes')),
          Container(
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(border: Border.all()),
            child: const Text('dentro'),
          ),
        ]);
        if (words.isEmpty) return;
        expect(words.pageOf('dentro'), 2, reason: 'com $before antes');
        expect(words.word('dentro').box.top, closeTo(bodyTop + 41, 3), reason: 'com $before antes');
      }
    });

    testWidgets('paginação: PageBreak', (tester) async {
      final (result, words) = await flow(tester, [
        const PageBreak(), // No topo: nada.
        const Text('um'),
        const PageBreak(),
        const SizedBox(height: 10),
        const PageBreak(), // Só com espaço em branco entre eles: um só.
        const SizedBox(height: 50),
        const Text('dois'),
        const Padding(
          padding: EdgeInsets.all(4),
          child: Column(children: [Text('três'), PageBreak(), Text('quatro')]),
        ),
        const PageBreak(), // No fim: nada.
      ]);
      expect(result.pageCount, 3);
      if (words.isEmpty) return;
      expect([for (final w in words) '${w.page}${w.text}'], ['1um', '2dois', '2três', '3quatro']);
      expect(words.word('dois').box.top, closeTo(bodyTop + 60, 3), reason: 'o espaço depois do PageBreak fica');
    });

    testWidgets('paginação: espaço em branco não abre página nem sobra no topo da seguinte', (tester) async {
      final (trailing, _) = await flow(tester, [block('a', 350), const SizedBox(height: 200)]);
      expect(trailing.pageCount, 1);
      final (_, words) = await flow(tester, [block('a', 350), const SizedBox(height: 60), const Text('b')]);
      if (words.isEmpty) return;
      expect(words.pageOf('b'), 2);
      expect(words.word('b').box.top, closeTo(bodyTop, 2));
    });

    testWidgets('paginação: RepeatOnEachPage numa Column vale até o próximo dela', (tester) async {
      final (result, words) = await flow(tester, [
        Column(
          children: [
            const RepeatOnEachPage(child: Text('cabA')),
            for (var i = 0; i < 50; i++) Text('a$i'),
            const RepeatOnEachPage(child: Text('cabB')),
            for (var i = 0; i < 50; i++) Text('b$i'),
          ],
        ),
        for (var i = 0; i < 60; i++) Text('c$i'),
      ]);
      if (words.isEmpty) return;
      for (var p = 2; p <= result.pageCount; p++) {
        final onPage = [for (final w in words.where((w) => w.page == p)) w.text];
        final first = onPage.firstWhere((w) => RegExp(r'^[abc]\d').hasMatch(w));
        final repeated = onPage.takeWhile((w) => w != first).toList();
        expect(repeated, switch (first[0]) {
          'a' => ['cabA'],
          'b' => ['cabB'],
          _ => <String>[],
        }, reason: 'página $p');
      }
    });

    testWidgets('paginação: RepeatOnEachPage maior que meia página não repete, com aviso', (tester) async {
      final (result, words) = await flow(tester, [
        Column(
          children: [
            RepeatOnEachPage(child: block('cab', 250)),
            for (var i = 0; i < 60; i++) Text('a$i'),
          ],
        ),
      ]);
      expect(result.warnings.keys, ['conteúdo a repetir (RepeatOnEachPage) maior que metade da página; não repetido']);
      if (words.isNotEmpty) expect(words.pagesOf('cab'), [1]);
    });
  });

  group('texto', () {
    testWidgets('paginação: parágrafo longo: cada palavra uma vez, e nenhuma linha órfã', (tester) async {
      for (final before in [330.0, 336.0, 342.0, 348.0]) {
        final (_, words) = await flow(tester, [
          SizedBox(height: before, child: const Text('antes')),
          Text([for (var i = 0; i < 60; i++) 'p$i'].join(' ')),
        ]);
        if (words.isEmpty) return;
        final tops = <int, Set<double>>{};
        for (var i = 0; i < 60; i++) {
          final page = words.pageOf('p$i');
          (tops[page] ??= {}).add(words.word('p$i').box.top);
        }
        for (final MapEntry(key: page, value: lines) in tops.entries) {
          expect(lines.length, greaterThan(1), reason: 'uma linha só na página $page, com $before antes');
        }
      }
    });

    testWidgets('paginação: entrelinha menor que a letra ainda quebra entre linhas', (tester) async {
      final (result, words) = await flow(tester, [
        Text([for (var i = 0; i < 90; i++) 'p$i'].join('\n'), style: const TextStyle(height: 0.85)),
      ]);
      expect(result.warnings, isEmpty);
      if (words.isEmpty) return;
      expect(result.pageCount, 3);
      for (var i = 0; i < 90; i++) {
        words.pageOf('p$i');
      }
      // As caixas das linhas se sobrepõem, e ainda assim não há linha órfã.
      final perPage = words.pagesOf('p0').length + words.where((w) => w.page == 1).length - 1;
      final (_, two) = await flow(tester, [
        Text([for (var i = 0; i <= perPage; i++) 'p$i'].join('\n'), style: const TextStyle(height: 0.85)),
      ]);
      expect([two.pageOf('p${perPage - 1}'), two.pageOf('p$perPage')], [2, 2]);
    });

    testWidgets('paginação: o título acompanha o conteúdo, sem marcação', (tester) async {
      Widget table() => Table(
        border: TableBorder.all(),
        children: [
          for (var i = 0; i < 6; i++) TableRow(children: [cell('l$i')]),
        ],
      );
      final titles = <String, Widget>{
        'negrito': const Text('titulo', style: TextStyle(fontWeight: FontWeight.bold)),
        'grande': const Text('titulo', style: TextStyle(fontSize: 14)),
        'faixa colorida': Container(
          color: const Color(0xFFD9E1F3),
          padding: const EdgeInsets.all(3),
          child: const Text('titulo', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        'com ícone': const Row(
          children: [
            Icon(Icons.info, size: 10),
            Text('titulo', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      };
      for (final MapEntry(key: name, value: title) in titles.entries) {
        final (_, words) = await flow(tester, [
          block('antes', 325),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [title, const SizedBox(height: 4), table()],
            ),
          ),
        ]);
        if (words.isEmpty) return;
        expect(words.pageOf('titulo'), 2, reason: name);
        expect(words.pageOf('l0'), 2, reason: name);
      }
      final (_, loose) = await flow(tester, [block('antes', 325), titles['negrito']!, table()], keepTitles: false);
      expect(loose.pageOf('titulo'), 1, reason: 'keepTitles: false');
    });

    testWidgets('paginação: título e subtítulo vão juntos; total em negrito não gruda na seção seguinte', (
      tester,
    ) async {
      const bold = TextStyle(fontWeight: FontWeight.bold);
      final (_, words) = await flow(tester, [
        block('antes', 320),
        const Text('titulo', style: TextStyle(fontSize: 16)),
        const Text('subtitulo', style: bold),
        block('conteudo', 60),
      ]);
      if (words.isEmpty) return;
      expect([words.pageOf('titulo'), words.pageOf('subtitulo')], [2, 2]);

      final (_, total) = await flow(tester, [
        block('antes', 335),
        const Text('total', style: bold),
        const Text('titulo', style: bold),
        block('conteudo', 60),
      ]);
      expect([total.pageOf('total'), total.pageOf('titulo')], [1, 2]);
    });

    testWidgets('paginação: lista toda em negrito quebra normalmente', (tester) async {
      final (result, words) = await flow(tester, [
        block('antes', 100),
        for (var i = 0; i < 60; i++) Text('n$i', style: const TextStyle(fontWeight: FontWeight.bold)),
      ]);
      expect(result.pageCount, 3);
      if (words.isNotEmpty) expect(words.pageOf('n0'), 1);
    });

    testWidgets('paginação: KeepWithNext', (tester) async {
      final (_, words) = await flow(tester, [
        block('antes', 320),
        const KeepWithNext(child: Text('legenda1')),
        const KeepWithNext(child: Text('legenda2')),
        const SizedBox(height: 4),
        block('conteudo', 60),
      ]);
      if (words.isEmpty) return;
      expect([words.pageOf('legenda1'), words.pageOf('legenda2'), words.pageOf('conteudo')], [2, 2, 2]);
    });

    testWidgets('paginação: título junto de um bloco que não cabe com ele não abre página só para o título', (
      tester,
    ) async {
      final (result, words) = await flow(tester, [
        block('antes', 100),
        const Text('titulo', style: TextStyle(fontWeight: FontWeight.bold)),
        KeepTogether(child: block('bloco', 355)),
      ]);
      expect(result.pageCount, 2);
      if (words.isNotEmpty) expect([words.pageOf('titulo'), words.pageOf('bloco')], [1, 2]);
    });
  });

  group('cabeçalho e rodapé', () {
    testWidgets('paginação: número e total por página, em várias partes do documento', (tester) async {
      Widget frame(PdfPageInfo p) =>
          Text('${p.number}/${p.total}${p.isFirst ? ':primeira' : ''}${p.isLast ? ':última' : ''}');
      final (result, words) = await build(tester, [
        SinglePage(
          format: format,
          margin: margin,
          footer: frame,
          child: const Center(child: Text('capa')),
        ),
        MultiPage(
          format: format,
          margin: margin,
          header: frame,
          footer: (p) => Text('rodapé${p.number}'),
          children: [for (var i = 0; i < 80; i++) Text('l$i')],
        ),
        MultiPage(format: format.landscape, margin: margin, header: frame, children: const [Text('fim')]),
      ]);
      final n = result.pageCount;
      expect(n, greaterThan(4));
      if (words.isEmpty) return;
      expect(words.pageOf('1/$n:primeira'), 1);
      for (var p = 2; p < n; p++) {
        expect(words.pageOf('$p/$n'), p);
        if (p < n) expect(words.pageOf('rodapé$p'), p);
      }
      expect(words.pageOf('$n/$n:última'), n);
      for (var i = 0; i < 80; i++) {
        final w = words.word('l$i');
        expect(words.pageOf('l$i'), w.page);
        expect(w.box.top, greaterThan(words.word('${w.page}/$n').box.bottom - 1));
        expect(w.box.bottom, lessThan(words.word('rodapé${w.page}').box.top + 1));
      }
      expect(words.word('rodapé2').box.bottom, closeTo(bodyBottom, 2));
    });

    testWidgets('paginação: a altura do cabeçalho pode variar por página', (tester) async {
      final (_, words) = await flow(tester, [
        for (var i = 0; i < 90; i++) Text('l$i'),
      ], header: (p) => SizedBox(height: p.isFirst ? 200 : (p.number.isEven ? 0 : 60)));
      if (words.isEmpty) return;
      double top(int page) => words.firstWhere((w) => w.page == page).box.top;
      expect(top(1), closeTo(bodyTop + 200, 2));
      expect(top(2), closeTo(bodyTop, 2));
      expect(top(3), closeTo(bodyTop + 60, 2));
    });

    testWidgets('paginação: cabeçalho que muda de altura com o total não trava a geração', (tester) async {
      // Com 2 páginas, o cabeçalho cresce e o conteúdo passa a precisar de 3;
      // com 3, encolhe e volta a caber em 2.
      final (result, words) = await flow(tester, [
        for (var i = 0; i < 50; i++) Text('l$i'),
      ], header: (p) => SizedBox(height: p.total == 2 ? 120 : 10, child: Text('${p.number}/${p.total}')));
      if (words.isEmpty) return;
      expect(words.pagesOf('1/${result.pageCount}'), [1], reason: 'o total tem de ser o certo');
      for (var i = 0; i < 50; i++) {
        words.pageOf('l$i');
      }
    });

    testWidgets('paginação: bloco que só cabe na página seguinte deixa esta em branco', (tester) async {
      final (result, words) = await flow(tester, [
        KeepTogether(child: block('bloco', 300)),
      ], header: (p) => SizedBox(height: p.isFirst ? 200 : 0, child: Text('cab${p.number}')));
      expect(result.pageCount, 2);
      if (words.isNotEmpty) expect(words.pageOf('bloco'), 2);
    });

    testWidgets('paginação: cabeçalho maior que a página avisa e não trava', (tester) async {
      final (result, words) = await flow(tester, [
        for (var i = 0; i < 20; i++) Text('l$i'),
      ], header: (_) => const SizedBox(height: 900));
      expect(result.warnings.keys, contains('cabeçalho e rodapé ocupam mais de 80 % da página'));
      if (words.isEmpty) return;
      for (var i = 0; i < 20; i++) {
        words.pageOf('l$i');
      }
    });

    testWidgets('paginação: o cabeçalho espera o conteúdo assíncrono', (tester) async {
      final (_, words) = await flow(
        tester,
        [for (var i = 0; i < 50; i++) Text('l$i')],
        header: (p) => FutureBuilder(
          future: Future.delayed(const Duration(milliseconds: 10), () => 'pronto${p.number}'),
          builder: (_, s) => Text(s.data ?? 'carregando'),
        ),
      );
      if (words.isNotEmpty) expect([words.pageOf('pronto1'), words.pageOf('pronto2')], [1, 2]);
    });
  });

  group('página única', () {
    testWidgets('paginação: SinglePage ocupa a página inteira', (tester) async {
      final (result, words) = await build(tester, [
        SinglePage(
          format: format,
          margin: margin,
          header: (_) => const SizedBox(height: 40, child: Text('cab')),
          child: const Column(children: [Text('topo'), Spacer(), Text('base')]),
        ),
      ]);
      expect(result.pageCount, 1);
      expect(result.warnings, isEmpty);
      if (words.isEmpty) return;
      expect(words.word('topo').box.top, closeTo(bodyTop + 40, 2));
      expect(words.word('base').box.bottom, closeTo(bodyBottom, 2));
    });

    testWidgets('paginação: conteúdo que passa da SinglePage avisa', (tester) async {
      final (result, _) = await build(tester, [
        SinglePage(
          format: format,
          margin: margin,
          child: Stack(
            clipBehavior: Clip.none,
            children: [Positioned(top: 300, child: block('alto', 200))],
          ),
        ),
      ]);
      expect(result.pageCount, 1);
      expect(result.warnings.keys, ['o conteúdo da SinglePage passa do fim da página']);
    });
  });

  group('pintura', () {
    testWidgets('paginação: filho que desenha fora da caixa do pai aparece na página em que está', (tester) async {
      final (result, words) = await flow(tester, [
        block('antes', 300),
        SizedBox(
          height: 20,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              const Text('dono'),
              Positioned(top: 100, child: block('fora', 30)),
            ],
          ),
        ),
        block('depois', 200),
      ]);
      expect(result.pageCount, 2);
      if (words.isEmpty) return;
      expect(words.pageOf('dono'), 1);
      expect(words.pageOf('fora'), 2);
    });

    testWidgets('paginação: o que o Flutter não pinta não conta', (tester) async {
      final (result, words) = await flow(tester, [
        const Text('a'),
        Offstage(child: block('oculto', 900)),
        IndexedStack(
          index: 1,
          children: [
            Column(children: [for (var i = 0; i < 20; i++) Text('escondido$i')]),
            const Text('visivel'),
          ],
        ),
        SizedBox(
          height: 50,
          child: SingleChildScrollView(child: Column(children: [for (var i = 0; i < 100; i++) Text('rolagem$i')])),
        ),
        const Text('b'),
      ]);
      expect(result.pageCount, 1);
      if (words.isEmpty) return;
      words.pageOf('visivel');
      expect(words.where((w) => w.text.startsWith('escondido') || w.text == 'oculto'), isEmpty);
      words.pageOf('b');
    });

    testWidgets('paginação: o filho escondido do IndexedStack não segura a quebra', (tester) async {
      final (_, words) = await flow(tester, [
        block('antes', 200),
        IndexedStack(
          index: 1,
          children: [
            KeepTogether(child: block('escondido', 250)),
            const Text('visivel'),
          ],
        ),
      ]);
      if (words.isNotEmpty) expect(words.pageOf('visivel'), 1);
    });

    testWidgets('paginação: cada página só tem o que aparece nela', (tester) async {
      final (_, pdf) = await buildDocument(
        tester,
        () => PdfDocument(
          fonts: fonts,
          pages: [
            MultiPage(
              format: format,
              margin: margin,
              children: [
                for (var i = 0; i < 40; i++)
                  const SizedBox(
                    height: 36,
                    child: DecoratedBox(decoration: BoxDecoration(color: Color(0xFF1E88E5))),
                  ),
              ],
            ),
          ],
        ),
      );
      expect([for (final ops in pdf.pageContents) RegExp(r'\nf\n').allMatches(ops).length], [10, 10, 10, 10]);
    });

    testWidgets('paginação: de um desenho alto, cada página só leva o trecho que aparece', (tester) async {
      final (result, pdf) = await buildDocument(
        tester,
        () => PdfDocument(
          fonts: fonts,
          pages: [
            MultiPage(
              format: format,
              margin: margin,
              children: const [CustomPaint(size: Size(200, 3600), painter: _Zigzag())],
            ),
          ],
        ),
      );
      expect(result.pageCount, 10);
      for (final (page, ops) in pdf.pageContents.indexed) {
        final points = [
          for (final m in RegExp(r'\n(-?[\d.]+) (-?[\d.]+) [ml](?=\n)').allMatches(ops))
            Offset(double.parse(m[1]!), double.parse(m[2]!)),
        ];
        // Um canto a cada 10 pt: 35 dentro da página, e poucos pontos fora.
        for (var corner = 1; corner < 36; corner++) {
          final y = page * 360 + corner * 10;
          final at = Offset((y ~/ 10).isEven ? 10 : 190, y.toDouble());
          expect(points.any((p) => (p - at).distance < 0.6), isTrue, reason: 'canto $at da página ${page + 1}');
        }
        expect(points.length, lessThan(250), reason: 'página ${page + 1}');
      }
    });

    testWidgets('paginação: a moldura de uma tabela longa não traz as linhas das outras páginas', (tester) async {
      final (result, pdf) = await buildDocument(
        tester,
        () => PdfDocument(
          fonts: fonts,
          pages: [
            MultiPage(
              format: format,
              margin: margin,
              children: [
                Table(
                  border: TableBorder.all(),
                  children: [
                    for (var i = 0; i < 600; i++)
                      const TableRow(
                        decoration: BoxDecoration(color: Color(0xFFEEEEEE)),
                        children: [SizedBox(height: 12), SizedBox(height: 12)],
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      );
      expect(result.pageCount, 20);
      for (final ops in pdf.pageContents) {
        expect(RegExp(r'\n').allMatches(ops).length, lessThan(600));
      }
    });

    testWidgets('paginação: ListView sem rolagem quebra entre os itens', (tester) async {
      final (result, words) = await flow(tester, [
        ListView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [for (var i = 0; i < 30; i++) KeepTogether(child: block('i$i', 40))],
        ),
      ]);
      expect(result.pageCount, 4);
      if (words.isEmpty) return;
      for (var i = 0; i < 30; i++) {
        expect(words.pageOf('i$i'), i ~/ 9 + 1);
      }
    });

    testWidgets('paginação: rotação e escala entram na conta da quebra', (tester) async {
      final (_, words) = await flow(tester, [
        block('antes', 320),
        const RotatedBox(quarterTurns: 1, child: SizedBox(width: 100, child: Text('girado'))),
        const Text('fim'),
      ]);
      if (words.isNotEmpty) expect([words.pageOf('girado'), words.pageOf('fim')], [2, 2]);
    });

    testWidgets('paginação: documento vazio gera uma página', (tester) async {
      final (result, _) = await flow(tester, const []);
      expect(result.pageCount, 1);
    });

    testWidgets('paginação: uma falha ao montar não deixa árvores presas', (tester) async {
      Object? error;
      await tester.runAsync(() async {
        try {
          await PdfDocument(
            fonts: fonts,
            pages: [
              const MultiPage(children: [Text('a')]),
              MultiPage(header: (_) => throw StateError('cabeçalho com erro'), children: const [Text('b')]),
            ],
          ).build();
        } on StateError catch (e) {
          error = e;
        }
      });
      expect(error, isA<StateError>());
    });
  });
}

class _Fill extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF1E88E5));

  @override
  bool shouldRepaint(_Fill oldDelegate) => false;
}

/// Um zigue-zague de alto a baixo, com um canto a cada 10 pt.
class _Zigzag extends CustomPainter {
  const _Zigzag();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(10, 0);
    for (var y = 10; y <= size.height; y += 10) {
      path.lineTo((y ~/ 10).isEven ? 10 : 190, y.toDouble());
    }
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}
