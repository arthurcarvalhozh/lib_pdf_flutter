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
  runApp(const SizedBox());
  final problems = <String>[];
  try {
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
