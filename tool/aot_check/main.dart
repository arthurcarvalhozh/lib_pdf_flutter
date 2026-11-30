// App descartável do `tool/aot_check.sh`: gera um PDF com a lib compilada em
// AOT e sai com erro se algo falhar. O `flutter test` roda em JIT, com as
// verificações de debug ligadas e sem cortar código; o app do cliente, não.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lib_pdf/lib_pdf.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../test/support/svg_samples.dart';

const _style = TextStyle(fontFamily: 'Montserrat', fontSize: 10, color: Color(0xFF000000));

/// O que tem de virar imagem: os cinco arquivos e, uma vez cada, a sombra da
/// caixa, a elevação do cartão, o filtro de cor e a varredura.
const _images = 9;
const _warnings = {
  'desfoque rasterizado',
  'sombra de elevação (drawShadow) rasterizada',
  'camada ColorFilterLayer (filtro sem equivalente em PDF) rasterizada',
  'gradiente sem equivalente em PDF rasterizado',
};

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(_app);
  final problems = <String>[];
  try {
    // O runApp monta a árvore num Timer; não há janela, nem quadro a esperar.
    while (_screen.currentContext == null) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    if (kDebugMode) problems.add('o app foi compilado em debug: a conferência não vale');
    final result = await PdfDocument(
      title: 'AOT',
      textStyle: _style,
      pages: [
        const SinglePage(child: Center(child: Text('Capa'))),
        MultiPage(
          header: (p) => Text('Cabecalho ${p.number}'),
          footer: (p) => Text('Pagina ${p.number} de ${p.total}'),
          children: _children,
        ),
      ],
    ).buildWithReport();
    File(Platform.environment['AOT_OUT']!).writeAsBytesSync(result.bytes);
    print('avisos: ${result.warnings}; imagens: ${result.imageCount}; páginas: ${result.pageCount}');
    final found = result.warnings.keys.toSet();
    if (!setEquals(found, _warnings)) {
      problems.add('avisos a mais: ${found.difference(_warnings)}; a menos: ${_warnings.difference(found)}');
    }
    if (result.imageCount != _images) problems.add('${result.imageCount} imagens, esperadas $_images');
    // A capa, as duas da tabela longa e a do PageBreak.
    if (result.pageCount != 4) problems.add('${result.pageCount} páginas, esperadas 4');
    if (result.rasterizedTextCount != 0) problems.add('texto rasterizado');
    problems
      ..addAll(await _appProblems(_screen.currentContext!))
      ..addAll(await _errorProblems());
  } on Object catch (e, stack) {
    problems.add('$e\n$stack');
  }
  for (final problem in problems) {
    print('AOT_FALHOU: $problem');
  }
  if (problems.isEmpty) print('AOT_OK');
  await stdout.flush();
  exit(problems.isEmpty ? 0 : 1);
}

String _twoDecimals(double v) => v.toStringAsFixed(2);

final _screen = GlobalKey();

final _app = MaterialApp(
  theme: ThemeData(fontFamily: 'Montserrat', primaryColor: const Color(0xFF123456)),
  localizationsDelegates: const [
    _TextsDelegate(),
    DefaultMaterialLocalizations.delegate,
    DefaultWidgetsLocalizations.delegate,
  ],
  home: Scaffold(body: Text('tela', key: _screen)),
);

class _Texts {
  const _Texts(this.title);

  final String title;
}

class _TextsDelegate extends LocalizationsDelegate<_Texts> {
  const _TextsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<_Texts> load(Locale locale) => SynchronousFuture(const _Texts('traduzido'));

  @override
  bool shouldReload(_TextsDelegate old) => false;
}

/// O que depende de classes privadas do Flutter, que o `--obfuscate` renomeia:
/// tema e textos herdados da tela, a borda do `Card`, `Ink`, campo de texto,
/// rolagem expandida, animação no estado final e gráfico.
Future<List<String>> _appProblems(BuildContext context) async {
  final problems = <String>[];
  final result = await PdfDocument(
    context: context,
    pages: [
      MultiPage(
        children: [
          Builder(
            builder: (c) {
              final title = Localizations.of<_Texts>(c, _Texts)?.title;
              if (title != 'traduzido') problems.add('os textos do app não chegaram: $title');
              if (Theme.of(c).primaryColor != const Color(0xFF123456)) problems.add('o tema do app não chegou');
              return Text('$title');
            },
          ),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(seconds: 9),
            builder: (_, v, _) => Text('animação $v'),
          ),
          TextField(
            controller: TextEditingController(text: 'campo de texto'),
            decoration: const InputDecoration(labelText: 'Placa', border: OutlineInputBorder()),
          ),
          const ListTile(leading: Icon(Icons.speed), title: Text('Pressão'), subtitle: Text('10 bar')),
          Ink(color: const Color(0xFFE3F2FD), child: const Text('tinta')),
          Scrollbar(child: ListView(primary: true, children: [for (var i = 0; i < 60; i++) Text('item $i')])),
          Card.outlined(child: Column(children: [for (var i = 0; i < 90; i++) Text('linha $i')])),
          GraphCard(
            title: 'Gráfico',
            value: '42,5',
            unit: 'mm',
            style: GraphCardStyle.fromTheme(Theme.of(context)),
            child: LineGraph(
              legend: true,
              series: [
                LineSeries(
                  [for (var i = 0; i < 50; i++) (i % 9).toDouble()],
                  name: 'linha',
                  fill: const Color(0x33FF0000),
                ),
                LineSeries([for (var i = 0; i < 50; i++) 3.0], secondary: true, dash: const [3, 2], name: 'tracejada'),
              ],
              axis: const GraphAxis(unit: 'mm', format: _twoDecimals),
              footer: const ['Mín. 0,00', 'Máx. 8,00'],
            ),
          ),
        ],
      ),
    ],
  ).buildWithReport();
  final path = Platform.environment['AOT_OUT']!;
  File(path.replaceFirst(RegExp(r'\.pdf$'), '_app.pdf')).writeAsBytesSync(result.bytes);
  print('app: ${result.warnings}; imagens: ${result.imageCount}; páginas: ${result.pageCount}');
  if (result.warnings.isNotEmpty) problems.add('avisos no documento do app: ${result.warnings}');
  if (result.imageCount != 0) problems.add('${result.imageCount} imagens no documento do app, esperada nenhuma');
  if (result.pageCount < 4) problems.add('o documento do app tem ${result.pageCount} páginas, esperadas 4 ou mais');
  return problems;
}

class _Fails extends StatelessWidget {
  const _Fails();

  @override
  Widget build(BuildContext context) => throw StateError('erro de propósito (esperado)');
}

/// Em release não há `assert`: o `Expanded` num MultiPage não falha, e o
/// widget que lança vira uma caixa.
Future<List<String>> _errorProblems() async {
  final result = await PdfDocument(
    textStyle: _style,
    pages: [
      MultiPage(
        children: const [
          _Fails(),
          Expanded(child: Text('expandido')),
          Text('depois'),
        ],
      ),
    ],
  ).buildWithReport();
  print('erros: ${result.warnings}; páginas: ${result.pageCount}');
  return [
    if (result.pageCount != 1) 'o documento com erro tem ${result.pageCount} páginas, esperada 1',
    if (result.warnings.length != 1 || !result.warnings.keys.single.startsWith('erro ao montar um widget'))
      'avisos do documento com erro: ${result.warnings}',
  ];
}

SvgPicture _svg(String source, {double width = 90, ColorFilter? filter}) =>
    SvgPicture.string(source, width: width, colorFilter: filter);

List<Widget> get _children => [
  const Text('Conferência da válvula em AOT', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
  const Text.rich(
    TextSpan(
      children: [
        TextSpan(text: 'texto '),
        TextSpan(
          text: 'sublinhado ',
          style: TextStyle(decoration: TextDecoration.underline),
        ),
        WidgetSpan(child: Icon(Icons.check_circle, size: 12)),
      ],
    ),
  ),
  Row(
    children: [
      _svg(SvgSamples.paths),
      _svg(SvgSamples.gradients),
      _svg(SvgSamples.layers),
      _svg(SvgSamples.icon, width: 40, filter: const ColorFilter.mode(Color(0xFFE53935), BlendMode.srcIn)),
    ],
  ),
  Align(alignment: Alignment.centerLeft, child: _svg(SvgSamples.text, width: 160)),
  Row(
    children: [
      Image.asset('assets/logo.png', width: 120),
      Image.asset('assets/foto_6.jpg', width: 60),
      Image.asset('assets/foto_cinza.jpg', width: 60),
      QrImageView(data: 'https://exemplo.invalid/validar', size: 80),
      LayoutBuilder(
        builder: (_, _) => QrImageView(
          data: 'https://exemplo.invalid',
          size: 80,
          embeddedImage: const AssetImage('assets/poucas_cores.png'),
        ),
      ),
      Container(
        width: 50,
        height: 40,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          image: const DecorationImage(image: AssetImage('assets/foto_progressiva.jpg'), fit: BoxFit.cover),
        ),
      ),
    ],
  ),
  const SizedBox(height: 10),
  FutureBuilder(
    future: Future.delayed(const Duration(milliseconds: 20), () => 'futuro pronto'),
    builder: (_, snapshot) => Text(snapshot.data ?? 'carregando'),
  ),
  const SizedBox(height: 10),
  Row(
    children: [
      Container(
        width: 80,
        height: 40,
        decoration: const BoxDecoration(
          color: Color(0xFFFFFFFF),
          boxShadow: [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
        ),
      ),
      const SizedBox(width: 20),
      const Material(elevation: 4, color: Color(0xFFFFFFFF), child: SizedBox(width: 80, height: 40)),
      const SizedBox(width: 20),
      ColorFiltered(
        colorFilter: const ColorFilter.mode(Color(0xFF1E88E5), BlendMode.modulate),
        child: Container(width: 80, height: 40, color: const Color(0xFFFDD835)),
      ),
      const SizedBox(width: 20),
      Container(
        width: 80,
        height: 40,
        decoration: const BoxDecoration(gradient: SweepGradient(colors: [Color(0xFFFF0000), Color(0xFF0000FF)])),
      ),
      const SizedBox(width: 20),
      const Opacity(opacity: 0.5, child: Text('meio transparente')),
    ],
  ),
  const SizedBox(height: 10),
  Table(
    border: TableBorder.all(),
    children: [
      const TableRow(
        children: [
          RepeatOnEachPage(child: Text('Linha')),
          Text('Pressao'),
        ],
      ),
      for (var i = 0; i < 80; i++) TableRow(children: [Text('Linha $i'), Text('${i * 1.5} bar')]),
    ],
  ),
  const PageBreak(),
  const KeepTogether(
    child: Column(
      children: [
        KeepWithNext(child: Text('Legenda')),
        Text('Fim'),
      ],
    ),
  ),
];
