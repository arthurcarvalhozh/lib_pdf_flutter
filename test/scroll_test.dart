// Conteúdo que na tela é rolável: no PDF sai inteiro.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/build.dart';
import 'support/pdf_inspector.dart';
import 'support/pdf_words.dart';
import 'support/test_fonts.dart';

const _count = 60;

Widget _item(int i) => SizedBox(key: ValueKey(i), height: 20, child: Text('item$i'));

List<Widget> _items() => [for (var i = 0; i < _count; i++) _item(i)];

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = await loadTestFonts();
  });

  Future<(PdfBuildResult, PdfInspector)> build(WidgetTester tester, List<Widget> children) =>
      buildPdf(tester, fonts, children, format: const PdfPageFormat(300, 400));

  /// Cada item uma vez, na ordem, e o que vem depois da lista depois dela.
  void expectWhole(PdfBuildResult result, {int count = _count, bool footer = true}) {
    expect(result.pageCount, greaterThan(2));
    final texts = pdfWords(result.bytes).map((w) => w.text).toList();
    if (texts.isEmpty) return; // Sem o pdftotext.
    expect(texts, ['antes', for (var i = 0; i < count; i++) 'item$i', if (footer) 'depois']);
  }

  for (final (name, make) in <(String, Widget Function())>[
    ('ListView', () => ListView(children: _items())),
    ('ListView com shrinkWrap', () => ListView(shrinkWrap: true, children: _items())),
    (
      'ListView com shrinkWrap e sem rolagem',
      () => ListView(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), children: _items()),
    ),
    ('ListView.builder', () => ListView.builder(itemCount: _count, itemBuilder: (_, i) => _item(i))),
    (
      'ListView.builder com itemExtent',
      () => ListView.builder(itemCount: _count, itemExtent: 20, itemBuilder: (_, i) => _item(i)),
    ),
    (
      'ListView.builder com itens de alturas diferentes',
      () => ListView.builder(
        itemCount: _count,
        itemBuilder: (_, i) => SizedBox(height: i == 50 ? 150 : 12.0 + i % 7 * 5, child: Text('item$i')),
      ),
    ),
    (
      'ListView.separated',
      () => ListView.separated(
        itemCount: _count,
        itemBuilder: (_, i) => _item(i),
        separatorBuilder: (_, _) => const Divider(height: 4),
      ),
    ),
    ('ListView com padding', () => ListView(padding: const EdgeInsets.all(12), children: _items())),
    ('ListView com ScrollController', () => ListView(controller: ScrollController(), children: _items())),
    ('SingleChildScrollView', () => SingleChildScrollView(child: Column(children: _items()))),
    ('GridView', () => GridView.count(crossAxisCount: 1, childAspectRatio: 12, children: _items())),
    (
      'CustomScrollView',
      () => CustomScrollView(
        slivers: [
          SliverList.list(children: _items().sublist(0, 30)),
          SliverPadding(
            padding: const EdgeInsets.only(left: 10),
            sliver: SliverList.builder(itemCount: 30, itemBuilder: (_, i) => _item(30 + i)),
          ),
        ],
      ),
    ),
    ('ListView dentro de ListView', () => ListView(children: [ListView(children: _items())])),
    (
      'ListView dentro de Column, Card e Padding',
      () => Padding(
        padding: const EdgeInsets.all(4),
        child: Card(
          elevation: 0,
          child: Column(children: [ListView(children: _items())]),
        ),
      ),
    ),
    ('Scrollbar', () => Scrollbar(child: ListView(primary: true, children: _items()))),
    (
      'RefreshIndicator',
      () => RefreshIndicator(
        onRefresh: () async {},
        child: ListView(children: _items()),
      ),
    ),
    (
      'ReorderableListView',
      () => ReorderableListView(buildDefaultDragHandles: false, onReorderItem: (_, _) {}, children: _items()),
    ),
  ]) {
    testWidgets('sai inteiro, dividido nas páginas: $name', (tester) async {
      final (result, _) = await build(tester, [const Text('antes'), make(), const Text('depois')]);
      expectWhole(result);
      expect(result.warnings, isEmpty);
    });
  }

  testWidgets('lista invertida sai inteira, de baixo para cima', (tester) async {
    final (result, _) = await build(tester, [ListView(reverse: true, children: _items())]);
    expect(result.warnings, isEmpty);
    final texts = pdfWords(result.bytes).map((w) => w.text).toList();
    if (texts.isNotEmpty) expect(texts, [for (var i = _count - 1; i >= 0; i--) 'item$i']);
  });

  testWidgets('a lista que está rolada na tela sai desde o começo', (tester) async {
    final controller = ScrollController(initialScrollOffset: 300);
    addTearDown(controller.dispose);
    final (result, _) = await build(tester, [
      const Text('antes'),
      ListView(controller: controller, children: _items()),
      const Text('depois'),
    ]);
    expectWhole(result);
    expect(result.warnings, isEmpty);
  });

  testWidgets('lista vazia não ocupa nada', (tester) async {
    final (result, _) = await build(tester, [const Text('antes'), ListView(), const Text('depois')]);
    expect(result.pageCount, 1);
    expect(result.warnings, isEmpty);
  });

  testWidgets('com altura definida, só sai o visível, e há um aviso', (tester) async {
    final (result, _) = await build(tester, [SizedBox(height: 100, child: ListView(children: _items()))]);
    expect(result.pageCount, 1);
    expect(result.warnings.keys, ['conteúdo com rolagem cortado: só sai a parte visível']);
    final texts = pdfWords(result.bytes).map((w) => w.text);
    if (texts.isNotEmpty) expect(texts, isNot(contains('item20')));
  });

  testWidgets('com altura definida e tudo cabendo, sem aviso', (tester) async {
    final (result, _) = await build(tester, [SizedBox(height: 100, child: ListView(children: _items().sublist(0, 4)))]);
    expect(result.warnings, isEmpty);
  });

  testWidgets('lista horizontal que não cabe na largura gera um aviso', (tester) async {
    Widget list(int n) => SizedBox(
      height: 30,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [for (var i = 0; i < n; i++) SizedBox(width: 50, child: Text('c$i'))],
      ),
    );
    final (cut, _) = await build(tester, [list(20)]);
    expect(cut.warnings.keys, ['conteúdo com rolagem cortado: só sai a parte visível']);
    final (whole, _) = await build(tester, [list(3)]);
    expect(whole.warnings, isEmpty);
  });

  testWidgets('lista horizontal sem altura é um erro, como na tela', (tester) async {
    final list = ListView(
      scrollDirection: Axis.horizontal,
      children: [for (var i = 0; i < 20; i++) const SizedBox(width: 50, child: Text('c'))],
    );
    Object? error;
    await tester.runAsync(() async {
      final document = PdfDocument(
        fonts: fonts,
        pages: [
          MultiPage(children: [list]),
        ],
      );
      try {
        await document.build();
      } on Object catch (e) {
        error = e;
      }
    });
    expect(error, isA<PdfBuildException>().having((e) => e.message, 'mensagem', contains('Horizontal viewport')));
    tester.takeException(); // O Flutter também avisa o app.
  });

  testWidgets('lista sem fim fica com a altura de uma página, e há um aviso', (tester) async {
    final (result, _) = await build(tester, [ListView.builder(itemBuilder: (_, i) => _item(i)), const Text('depois')]);
    expect(result.pageCount, lessThan(4));
    expect(result.warnings.keys.first, contains('sem fim'));
  });

  testWidgets('um TextField de várias linhas não é conteúdo cortado', (tester) async {
    final (result, _) = await build(tester, [
      TextField(controller: TextEditingController(text: 'a\nb\nc\nd\ne\nf'), maxLines: null),
    ]);
    expect(result.warnings, isEmpty);
  });
}
