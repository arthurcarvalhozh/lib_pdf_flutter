import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'pdf_images.dart';
import 'svg_samples.dart';

import 'package:flutter_svg/flutter_svg.dart';

/// Como um widget sai no PDF.
enum Support {
  vector('vetor'),
  partial('vetor, com um trecho em imagem'),
  raster('imagem'),
  still('parado'),
  cut('só o que está visível');

  const Support(this.label);
  final String label;
}

/// Um widget do catálogo: vira um teste (o PDF tem de bater com a tela) e uma
/// linha de `docs/widgets-suportados.md`.
class CatalogEntry {
  const CatalogEntry(
    this.name,
    this.build, {
    this.size = const Size(160, 60),
    this.support = Support.vector,
    this.warnings = const [],
    this.note = '',
    this.compare = true,
  });

  final String name;
  final Size size;
  final Widget Function(BuildContext context) build;
  final Support support;

  /// Começo de cada aviso esperado. Nenhum outro pode aparecer.
  final List<String> warnings;

  /// O que sai em imagem, ou a alternativa.
  final String note;

  /// Falso se a tela não tem um estado para comparar (uma animação sem fim).
  final bool compare;
}

const _blue = Color(0xFF1E88E5);
const _red = Color(0xFFE53935);
const _green = Color(0xFF43A047);
const _elevation = 'sombra de elevação (drawShadow) rasterizada';
const _blur = 'desfoque rasterizado';

Widget _box(Color color, [double width = 30, double height = 20]) => SizedBox(
  width: width,
  height: height,
  child: ColoredBox(color: color),
);

/// Conteúdo que não enche a área: mesmo esticado, dá para ver onde ficou.
Widget _sample() =>
    Row(children: [_box(_blue), const SizedBox(width: 6), const Text('Bomba'), const Spacer(), _box(_red, 12, 40)]);

/// A fonte padrão do Cupertino é a do sistema, que não pode ser embutida.
Widget _cupertino(Widget child) => CupertinoTheme(
  data: const CupertinoThemeData(
    textTheme: CupertinoTextThemeData(
      textStyle: TextStyle(fontFamily: 'Montserrat', fontSize: 15, color: Color(0xFF000000)),
      actionTextStyle: TextStyle(fontFamily: 'Montserrat', fontSize: 15, color: _blue),
    ),
  ),
  child: child,
);

/// Para o `RawImage`: preenchida antes dos testes.
late ui.Image catalogImage;

void _noop() {}
void _ignore(Object? _) {}

final Map<String, List<CatalogEntry>> widgetCatalog = {
  'Texto e ícone': [
    CatalogEntry('Text', (_) => const Text('Pressão: 10,5 bar (ação)')),
    CatalogEntry(
      'Text.rich',
      (_) => const Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: 'Nota: ',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            TextSpan(
              text: 'ok',
              style: TextStyle(color: _green, fontStyle: FontStyle.italic),
            ),
          ],
        ),
      ),
    ),
    CatalogEntry(
      'RichText',
      (c) => RichText(
        text: TextSpan(
          style: DefaultTextStyle.of(c).style,
          text: 'a ',
          children: const [
            TextSpan(
              text: 'b',
              style: TextStyle(color: _red),
            ),
            WidgetSpan(
              child: SizedBox(width: 20, height: 10, child: ColoredBox(color: _blue)),
            ),
          ],
        ),
      ),
    ),
    CatalogEntry(
      'DefaultTextStyle',
      (_) => const DefaultTextStyle(
        style: TextStyle(fontFamily: 'Montserrat', fontSize: 18, color: _blue),
        child: Text('Estilo'),
      ),
    ),
    CatalogEntry('SelectableText', (_) => const SelectableText('Texto selecionável')),
    CatalogEntry('Icon', (_) => const Icon(Icons.check_circle, color: _green, size: 32)),
    CatalogEntry(
      'IconTheme',
      (_) => const IconTheme(
        data: IconThemeData(color: _red, size: 28),
        child: Icon(Icons.warning),
      ),
    ),
    CatalogEntry(
      'Text com TextHeightBehavior',
      (_) => const Text(
        'Altura\nda linha',
        style: TextStyle(height: 2),
        textHeightBehavior: TextHeightBehavior(applyHeightToFirstAscent: false, applyHeightToLastDescent: false),
      ),
    ),
  ],
  'Layout': [
    CatalogEntry(
      'Row',
      (_) => Row(children: [_box(_blue), const SizedBox(width: 8), _box(_red), const Spacer(), _box(_green)]),
    ),
    CatalogEntry(
      'Column',
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [_box(_blue), _box(_red, 60)],
      ),
    ),
    CatalogEntry(
      'Expanded',
      (_) => Row(
        children: [
          Expanded(flex: 2, child: _box(_blue)),
          Expanded(child: _box(_red)),
        ],
      ),
    ),
    CatalogEntry(
      'Flexible',
      (_) => Row(
        children: [
          Flexible(child: _box(_blue, 40)),
          const Flexible(child: Text('texto longo que quebra')),
        ],
      ),
    ),
    CatalogEntry('Spacer', (_) => Row(children: [_box(_blue), const Spacer(flex: 2), _box(_red), const Spacer()])),
    CatalogEntry(
      'Padding',
      (_) => Padding(padding: const EdgeInsets.fromLTRB(20, 5, 10, 15), child: _box(_blue, 130, 40)),
    ),
    CatalogEntry('Center', (_) => Center(child: _box(_blue))),
    CatalogEntry('Align', (_) => Align(alignment: const Alignment(0.5, -0.5), child: _box(_blue))),
    CatalogEntry('SizedBox', (_) => Align(child: _box(_blue, 77, 33))),
    CatalogEntry(
      'ConstrainedBox',
      (_) => Align(
        child: ConstrainedBox(constraints: const BoxConstraints(minWidth: 90, maxHeight: 15), child: _box(_blue)),
      ),
    ),
    CatalogEntry('UnconstrainedBox', (_) => UnconstrainedBox(alignment: Alignment.topLeft, child: _box(_blue, 50, 25))),
    CatalogEntry(
      'LimitedBox',
      (_) => Row(
        children: [LimitedBox(maxWidth: 70, child: Container(color: _blue))],
      ),
    ),
    CatalogEntry(
      'OverflowBox',
      (_) => Center(
        child: SizedBox(
          width: 40,
          height: 20,
          child: OverflowBox(maxWidth: 80, maxHeight: 40, child: _box(_blue, 80, 10)),
        ),
      ),
    ),
    CatalogEntry(
      'SizedOverflowBox',
      (_) => Center(
        child: SizedOverflowBox(size: const Size(30, 20), child: _box(_blue, 60, 10)),
      ),
    ),
    CatalogEntry(
      'FractionallySizedBox',
      (_) => FractionallySizedBox(widthFactor: 0.5, heightFactor: 0.4, child: _box(_blue)),
    ),
    CatalogEntry('AspectRatio', (_) => Center(child: AspectRatio(aspectRatio: 1.5, child: _box(_blue)))),
    CatalogEntry('FittedBox', (_) => const FittedBox(child: Text('Ajustado'))),
    CatalogEntry(
      'IntrinsicWidth',
      (_) => Align(
        child: IntrinsicWidth(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_box(_blue, 20), _box(_red, 70)]),
        ),
      ),
    ),
    CatalogEntry(
      'IntrinsicHeight',
      (_) => IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_box(_blue, 20, 5), _box(_red, 70, 40)]),
      ),
    ),
    CatalogEntry('Baseline', (_) => Baseline(baseline: 40, baselineType: TextBaseline.alphabetic, child: _box(_blue))),
    CatalogEntry(
      'Stack',
      (_) => Stack(
        children: [
          _box(_blue, 100, 50),
          Positioned(left: 40, top: 20, child: _box(_red)),
        ],
      ),
    ),
    CatalogEntry(
      'Positioned',
      (_) => Stack(children: [Positioned(right: 10, bottom: 5, width: 50, height: 25, child: _box(_blue))]),
    ),
    CatalogEntry('IndexedStack', (_) => IndexedStack(index: 1, children: [_box(_blue, 100, 50), _box(_red, 50, 25)])),
    CatalogEntry(
      'Wrap',
      (_) => Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [for (var i = 0; i < 8; i++) _box(i.isEven ? _blue : _red, 34, 14)],
      ),
    ),
    CatalogEntry('Flow', (_) => Flow(delegate: _FlowDelegate(), children: [_box(_blue), _box(_red), _box(_green)])),
    CatalogEntry(
      'Table',
      (_) => Table(
        border: TableBorder.all(),
        columnWidths: const {0: FixedColumnWidth(50)},
        children: const [
          TableRow(children: [Text('Etapa'), Text('Valor')]),
          TableRow(
            decoration: BoxDecoration(color: Color(0xFFD9E1F3)),
            children: [Text('1'), Text('10 bar')],
          ),
        ],
      ),
    ),
    CatalogEntry(
      'CustomMultiChildLayout',
      (_) => CustomMultiChildLayout(
        delegate: _MultiDelegate(),
        children: [
          LayoutId(id: 'a', child: _box(_blue)),
          LayoutId(id: 'b', child: _box(_red)),
        ],
      ),
    ),
    CatalogEntry(
      'CustomSingleChildLayout',
      (_) => CustomSingleChildLayout(delegate: _SingleDelegate(), child: _box(_blue)),
    ),
    CatalogEntry(
      'LayoutBuilder',
      (_) => LayoutBuilder(builder: (_, c) => Align(child: _box(_blue, c.maxWidth / 3, c.maxHeight / 2))),
    ),
    CatalogEntry('OrientationBuilder', (_) => OrientationBuilder(builder: (_, o) => Text(o.name))),
    CatalogEntry('SafeArea', (_) => SafeArea(minimum: const EdgeInsets.all(10), child: _box(_blue))),
    CatalogEntry(
      'ListBody',
      (_) => Column(
        children: [
          ListBody(children: [_box(_blue, 30, 10), _box(_red, 30, 10), const Text('Item')]),
        ],
      ),
    ),
    CatalogEntry(
      'Visibility',
      (_) => Row(
        children: [
          Visibility(visible: false, child: _box(_blue)),
          Visibility(child: _box(_red)),
          Visibility(
            visible: false,
            maintainSize: true,
            maintainState: true,
            maintainAnimation: true,
            child: _box(_blue),
          ),
          _box(_green),
        ],
      ),
    ),
    CatalogEntry(
      'Offstage',
      (_) => Row(
        children: [
          Offstage(child: _box(_blue)),
          _box(_red),
        ],
      ),
    ),
    CatalogEntry(
      'Directionality',
      (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: Row(children: [_box(_blue), _box(_red)]),
      ),
    ),
    CatalogEntry('OverflowBar', (_) => OverflowBar(spacing: 8, children: [_box(_blue), _box(_red)])),
    CatalogEntry('RotatedBox', (_) => const Align(child: RotatedBox(quarterTurns: 3, child: Text('Girado')))),
  ],
  'Pintura e efeito': [
    CatalogEntry(
      'Container',
      (_) => Container(
        margin: const EdgeInsets.all(6),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E0),
          border: Border.all(color: _red, width: 2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text('Caixa'),
      ),
    ),
    CatalogEntry('ColoredBox', (_) => _box(_blue, 160, 60)),
    CatalogEntry(
      'DecoratedBox',
      (_) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [_blue, _green]),
          shape: BoxShape.circle,
        ),
        child: SizedBox.expand(),
      ),
    ),
    CatalogEntry(
      'DecoratedBox com sombra',
      (_) => const Padding(
        padding: EdgeInsets.all(14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color(0xFFFFFFFF),
            boxShadow: [BoxShadow(blurRadius: 6, offset: Offset(0, 2))],
          ),
          child: SizedBox.expand(),
        ),
      ),
      support: Support.partial,
      warnings: [_blur],
      note: 'a sombra',
    ),
    CatalogEntry(
      'Opacity',
      (_) => Opacity(
        opacity: 0.4,
        child: Stack(
          children: [
            _box(_blue, 80, 40),
            Positioned(left: 40, top: 15, child: _box(_red, 80, 40)),
          ],
        ),
      ),
    ),
    CatalogEntry(
      'ClipRect',
      (_) => ClipRect(
        child: Align(alignment: Alignment.topLeft, widthFactor: 0.5, heightFactor: 0.5, child: _box(_blue, 100, 60)),
      ),
    ),
    CatalogEntry('ClipRRect', (_) => ClipRRect(borderRadius: BorderRadius.circular(20), child: _box(_blue, 120, 50))),
    CatalogEntry(
      'ClipRSuperellipse',
      (_) => ClipRSuperellipse(borderRadius: BorderRadius.circular(24), child: _box(_blue, 120, 50)),
    ),
    CatalogEntry('ClipOval', (_) => ClipOval(child: _box(_blue, 120, 50))),
    CatalogEntry('ClipPath', (_) => ClipPath(clipper: _TriangleClipper(), child: _box(_blue, 120, 50))),
    CatalogEntry('Transform', (_) => Center(child: Transform.rotate(angle: 0.4, child: _box(_blue, 60, 25)))),
    CatalogEntry(
      'FractionalTranslation',
      (_) => FractionalTranslation(
        translation: const Offset(0.5, 0.5),
        child: Align(alignment: Alignment.topLeft, child: _box(_blue)),
      ),
    ),
    CatalogEntry('CustomPaint', (_) => const CustomPaint(painter: _CurvePainter(), child: SizedBox.expand())),
    CatalogEntry(
      'PhysicalModel',
      (_) => const Padding(
        padding: EdgeInsets.all(12),
        child: PhysicalModel(color: _blue, elevation: 3, child: SizedBox.expand()),
      ),
      support: Support.partial,
      warnings: [_elevation],
      note: 'a sombra da elevação',
    ),
    CatalogEntry(
      'PhysicalShape',
      (_) => const Padding(
        padding: EdgeInsets.all(12),
        child: PhysicalShape(
          color: _blue,
          clipper: ShapeBorderClipper(shape: StadiumBorder()),
          child: SizedBox.expand(),
        ),
      ),
    ),
    CatalogEntry('RepaintBoundary', (_) => RepaintBoundary(child: _sample())),
    CatalogEntry(
      'ColorFiltered',
      (_) => ColorFiltered(colorFilter: const ColorFilter.mode(_red, BlendMode.srcIn), child: _sample()),
      support: Support.raster,
      warnings: ['camada ColorFilterLayer'],
    ),
    CatalogEntry(
      'ImageFiltered',
      (_) => Center(
        child: ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: 2, sigmaY: 2), child: _box(_blue, 60, 25)),
      ),
      support: Support.raster,
      warnings: ['camada ImageFilterLayer'],
    ),
    CatalogEntry(
      'ShaderMask',
      (_) => ShaderMask(
        shaderCallback: (r) => const LinearGradient(colors: [_red, _blue]).createShader(r),
        child: const ColoredBox(color: Color(0xFFFFFFFF), child: SizedBox(width: 100, height: 40)),
      ),
      support: Support.raster,
      warnings: ['camada ShaderMaskLayer'],
    ),
    CatalogEntry(
      'BackdropFilter',
      (_) => Stack(
        children: [
          _box(_blue, 60, 40),
          Positioned(
            left: 30,
            child: ClipRect(
              child: BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 3, sigmaY: 3),
                child: const SizedBox(width: 60, height: 40),
              ),
            ),
          ),
        ],
      ),
      support: Support.still,
      warnings: ['BackdropFilter'],
      note: 'sai sem o efeito, que depende do que está atrás; use uma cor translúcida',
      compare: false,
    ),
    CatalogEntry('Placeholder', (_) => const Placeholder()),
    CatalogEntry(
      'FlutterLogo',
      (_) => const FlutterLogo(size: 50),
      support: Support.partial,
      warnings: ['shader sem gradiente conhecido'],
      note: 'um trecho com degradê (é pintado à mão)',
    ),
    CatalogEntry(
      'Banner',
      (_) => const Banner(
        message: 'TESTE',
        textStyle: TextStyle(fontFamily: 'Montserrat', fontSize: 10, color: Color(0xFFFFFFFF)),
        location: BannerLocation.topEnd,
        child: SizedBox.expand(),
      ),
      support: Support.partial,
      warnings: ['texto pintado por painter', _blur],
      note: 'o texto da faixa (é pintado à mão) e a sombra',
    ),
    CatalogEntry('GridPaper', (_) => const GridPaper(interval: 40, child: SizedBox.expand())),
  ],
  'Imagem': [
    CatalogEntry('Image', (_) => Image(image: fixtureImage('foto_1.jpg'), width: 66, height: 44, fit: BoxFit.fill)),
    CatalogEntry('RawImage', (_) => RawImage(image: catalogImage, width: 66, height: 44, fit: BoxFit.fill)),
    CatalogEntry(
      'FadeInImage',
      (_) => FadeInImage(
        placeholder: fixtureImage('logo.png'),
        image: fixtureImage('foto_1.jpg'),
        width: 66,
        height: 44,
        fit: BoxFit.fill,
      ),
      note: 'já com a imagem final',
    ),
    CatalogEntry(
      'ImageIcon',
      (_) => ImageIcon(fixtureImage('logo.png'), size: 48, color: _blue),
      support: Support.raster,
      warnings: ['imagem com filtro rasterizada'],
    ),
    CatalogEntry('CircleAvatar', (_) => const CircleAvatar(backgroundColor: _blue, child: Text('AC'))),
    CatalogEntry('SvgPicture (flutter_svg)', (_) => SvgPicture.string(SvgSamples.paths, width: 56, height: 56)),
    CatalogEntry(
      'QrImageView (qr_flutter)',
      (_) => QrImageView(data: 'https://exemplo.invalid/1', size: 58, padding: EdgeInsets.zero),
    ),
  ],
  'Rolagem': [
    CatalogEntry(
      'SingleChildScrollView',
      (_) => SingleChildScrollView(child: Column(children: [_box(_blue), _box(_red)])),
      note: 'com a altura livre, sai inteiro',
    ),
    CatalogEntry(
      'ListView',
      (_) => ListView(children: [_box(_blue, 30, 15), _box(_red, 30, 15)]),
      note: 'com a altura livre, sai inteiro, mesmo sem `shrinkWrap`',
    ),
    CatalogEntry('ListView.builder', (_) => ListView.builder(itemCount: 3, itemBuilder: (_, i) => Text('Item $i'))),
    CatalogEntry(
      'ListView.separated',
      (_) => ListView.separated(
        itemCount: 2,
        itemBuilder: (_, i) => Text('Item $i'),
        separatorBuilder: (_, _) => const Divider(),
      ),
    ),
    CatalogEntry(
      'GridView',
      (_) => GridView.count(
        crossAxisCount: 4,
        childAspectRatio: 2,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        children: [for (var i = 0; i < 6; i++) _box(i.isEven ? _blue : _red)],
      ),
      note: 'como o `ListView`',
    ),
    CatalogEntry(
      'CustomScrollView',
      (_) => CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _box(_blue)),
          SliverList.list(children: const [Text('a'), Text('b')]),
        ],
      ),
      note: 'como o `ListView`',
    ),
    CatalogEntry(
      'PageView',
      (_) => PageView(children: [_sample(), _box(_red)]),
      support: Support.cut,
      warnings: ['conteúdo com rolagem cortado'],
      note: 'só a página visível; ponha as páginas num `Column`',
    ),
    CatalogEntry(
      'Scrollbar',
      (_) => Scrollbar(child: ListView(primary: true, children: [_box(_blue)])),
      note: 'a barra não aparece',
    ),
    CatalogEntry(
      'RefreshIndicator',
      (_) => RefreshIndicator(
        onRefresh: () async {},
        child: ListView(children: [_box(_blue)]),
      ),
    ),
    CatalogEntry(
      'ReorderableListView',
      (_) => ReorderableListView(
        onReorderItem: (_, _) {},
        buildDefaultDragHandles: false,
        children: [for (var i = 0; i < 2; i++) SizedBox(key: ValueKey(i), height: 20, child: Text('Item $i'))],
      ),
    ),
  ],
  'Material: estrutura': [
    CatalogEntry('Material', (_) => const Material(color: Color(0xFFE3F2FD), child: Text('Material'))),
    CatalogEntry(
      'Card',
      (_) => const Card(
        child: Padding(padding: EdgeInsets.all(8), child: Text('Cartão')),
      ),
      support: Support.partial,
      warnings: [_elevation],
      note: 'a sombra da elevação; com `elevation: 0`, tudo em vetor',
    ),
    CatalogEntry(
      'Card.outlined',
      (_) => const Card.outlined(
        child: Padding(padding: EdgeInsets.all(8), child: Text('Cartão')),
      ),
    ),
    CatalogEntry(
      'Scaffold',
      (_) => Scaffold(
        appBar: AppBar(title: const Text('Título')),
        body: const Text('corpo'),
      ),
      size: const Size(200, 120),
      note: 'precisa de altura definida',
    ),
    CatalogEntry(
      'AppBar',
      (_) => AppBar(title: const Text('Título'), actions: const [Icon(Icons.settings)]),
      size: const Size(200, 60),
    ),
    CatalogEntry(
      'ListTile',
      (_) => const ListTile(
        leading: Icon(Icons.speed),
        title: Text('Pressão'),
        subtitle: Text('10 bar'),
        trailing: Text('ok'),
      ),
      size: const Size(240, 80),
    ),
    CatalogEntry(
      'ExpansionTile',
      (_) => const ExpansionTile(initiallyExpanded: true, title: Text('Seção'), children: [Text('Conteúdo')]),
      size: const Size(240, 100),
      note: 'fechado, mostra só o título; use `initiallyExpanded: true`',
    ),
    CatalogEntry('Divider', (_) => const Divider(thickness: 2, color: _red)),
    CatalogEntry('VerticalDivider', (_) => Row(children: [_box(_blue), const VerticalDivider(), _box(_red)])),
    CatalogEntry(
      'DataTable',
      (_) => DataTable(
        columns: const [
          DataColumn(label: Text('Etapa')),
          DataColumn(label: Text('Valor'), numeric: true),
        ],
        rows: const [
          DataRow(cells: [DataCell(Text('1')), DataCell(Text('10'))]),
        ],
      ),
      size: const Size(260, 120),
    ),
    CatalogEntry(
      'Chip',
      (_) => const Chip(
        avatar: CircleAvatar(child: Text('A')),
        label: Text('Etiqueta'),
      ),
    ),
    CatalogEntry(
      'Badge',
      (_) => const Center(
        child: Badge(label: Text('3'), child: Icon(Icons.notifications)),
      ),
    ),
    CatalogEntry(
      'Tooltip',
      (_) => const Tooltip(message: 'dica', child: Text('Com dica')),
      note: 'sem a dica',
    ),
    CatalogEntry(
      'GridTile',
      (_) => GridTile(
        footer: const ColoredBox(
          color: Color(0x88000000),
          child: Text('Legenda', style: TextStyle(color: Color(0xFFFFFFFF))),
        ),
        child: _box(_blue),
      ),
      size: const Size(160, 100),
      note: 'o `GridTileBar` ignora a fonte do tema e usa a do sistema, que não pode ser embutida: escreva a legenda com `Text`',
    ),
    CatalogEntry(
      'Stepper',
      (_) => Stepper(
        controlsBuilder: (_, _) => const SizedBox.shrink(),
        steps: const [
          Step(title: Text('Um'), content: Text('a')),
          Step(title: Text('Dois'), content: Text('b')),
        ],
      ),
      size: const Size(240, 240),
    ),
    CatalogEntry(
      'TabBar',
      (_) => const DefaultTabController(
        length: 2,
        child: TabBar(
          tabs: [
            Tab(text: 'Um'),
            Tab(text: 'Dois'),
          ],
        ),
      ),
      size: const Size(200, 60),
    ),
    CatalogEntry(
      'BottomNavigationBar',
      (_) => BottomNavigationBar(
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Início'),
          BottomNavigationBarItem(icon: Icon(Icons.list), label: 'Lista'),
        ],
      ),
      size: const Size(240, 80),
      support: Support.partial,
      warnings: [_elevation],
      note: 'a sombra da elevação',
    ),
    CatalogEntry(
      'NavigationRail',
      (_) => NavigationRail(
        selectedIndex: 0,
        destinations: const [
          NavigationRailDestination(icon: Icon(Icons.home), label: Text('a')),
          NavigationRailDestination(icon: Icon(Icons.list), label: Text('b')),
        ],
      ),
      size: const Size(100, 200),
    ),
    CatalogEntry(
      'MaterialBanner',
      (_) => const MaterialBanner(content: Text('Aviso'), actions: [SizedBox.shrink()]),
      size: const Size(240, 80),
    ),
    CatalogEntry(
      'AlertDialog',
      (_) => const AlertDialog(title: Text('Título'), content: Text('Texto'), insetPadding: EdgeInsets.all(20)),
      size: const Size(320, 220),
    ),
  ],
  'Material: controles': [
    CatalogEntry(
      'ElevatedButton',
      (_) => const Center(
        child: ElevatedButton(onPressed: _noop, child: Text('Salvar')),
      ),
      support: Support.partial,
      warnings: [_elevation],
      note: 'a sombra da elevação',
    ),
    CatalogEntry(
      'FilledButton',
      (_) => const Center(
        child: FilledButton(onPressed: _noop, child: Text('Salvar')),
      ),
    ),
    CatalogEntry(
      'OutlinedButton',
      (_) => const Center(
        child: OutlinedButton(onPressed: _noop, child: Text('Salvar')),
      ),
    ),
    CatalogEntry(
      'TextButton',
      (_) => const Center(
        child: TextButton(onPressed: _noop, child: Text('Salvar')),
      ),
    ),
    CatalogEntry(
      'IconButton',
      (_) => const Center(
        child: IconButton(onPressed: _noop, icon: Icon(Icons.save)),
      ),
    ),
    CatalogEntry(
      'FloatingActionButton',
      (_) => const Center(
        child: FloatingActionButton(onPressed: _noop, child: Icon(Icons.add)),
      ),
      size: const Size(100, 90),
      support: Support.partial,
      warnings: [_elevation],
      note: 'a sombra da elevação',
    ),
    CatalogEntry('InkWell', (_) => const InkWell(onTap: _noop, child: Text('Toque'))),
    CatalogEntry('Ink', (_) => Ink(color: const Color(0xFFE3F2FD), child: const Text('Tinta'))),
    CatalogEntry(
      'Checkbox',
      (_) => const Row(
        children: [
          Checkbox(value: true, onChanged: _ignore),
          Checkbox(value: false, onChanged: _ignore),
        ],
      ),
    ),
    CatalogEntry(
      'CheckboxListTile',
      (_) => const CheckboxListTile(value: true, onChanged: _ignore, title: Text('Vazamento')),
      size: const Size(240, 60),
    ),
    CatalogEntry(
      'Radio',
      (_) => const RadioGroup<int>(
        groupValue: 1,
        onChanged: _ignore,
        child: Row(children: [Radio(value: 1), Radio(value: 2)]),
      ),
    ),
    CatalogEntry(
      'Switch',
      (_) => const Row(
        children: [
          Switch(value: true, onChanged: _ignore),
          Switch(value: false, onChanged: _ignore),
        ],
      ),
    ),
    CatalogEntry(
      'SwitchListTile',
      (_) => const SwitchListTile(value: true, onChanged: _ignore, title: Text('Bomba')),
      size: const Size(240, 60),
    ),
    CatalogEntry(
      'Slider',
      (_) => const Slider(value: 0.4, onChanged: _ignore),
      size: const Size(200, 60),
      support: Support.partial,
      warnings: [_elevation],
      note: 'a sombra do botão',
    ),
    CatalogEntry(
      'DropdownButton',
      (_) => DropdownButton<int>(
        value: 1,
        onChanged: _ignore,
        items: const [
          DropdownMenuItem(value: 1, child: Text('Scania')),
          DropdownMenuItem(value: 2, child: Text('Volvo')),
        ],
      ),
    ),
    CatalogEntry(
      'SegmentedButton',
      (_) => SegmentedButton<int>(
        selected: const {1},
        onSelectionChanged: _ignore,
        segments: const [
          ButtonSegment(value: 1, label: Text('A')),
          ButtonSegment(value: 2, label: Text('B')),
        ],
      ),
      size: const Size(220, 60),
    ),
    CatalogEntry('ChoiceChip', (_) => const ChoiceChip(label: Text('Opção'), selected: true, onSelected: _ignore)),
    CatalogEntry(
      'TextField',
      (_) => TextField(
        controller: TextEditingController(text: 'ABC-1D23'),
        decoration: const InputDecoration(labelText: 'Placa', border: OutlineInputBorder()),
      ),
      size: const Size(200, 70),
      note: 'só a parte visível do texto, sem o cursor',
    ),
    CatalogEntry(
      'TextField com várias linhas',
      (_) => TextField(
        controller: TextEditingController(text: 'Primeira linha\nSegunda linha'),
        maxLines: null,
        decoration: const InputDecoration(filled: true),
      ),
      size: const Size(200, 80),
    ),
    CatalogEntry(
      'TextFormField',
      (_) => TextFormField(
        initialValue: 'Válvula 1',
        decoration: const InputDecoration(labelText: 'Nome', helperText: 'ajuda'),
      ),
      size: const Size(200, 90),
    ),
    CatalogEntry(
      'InputDecorator',
      (_) => const InputDecorator(
        decoration: InputDecoration(labelText: 'Rótulo', border: OutlineInputBorder()),
        child: Text('valor'),
      ),
      size: const Size(200, 70),
    ),
    CatalogEntry('LinearProgressIndicator', (_) => const Center(child: LinearProgressIndicator(value: 0.6))),
    CatalogEntry('CircularProgressIndicator', (_) => const Center(child: CircularProgressIndicator(value: 0.6))),
    CatalogEntry(
      'CircularProgressIndicator sem valor',
      (_) => const Center(child: CircularProgressIndicator()),
      support: Support.still,
      warnings: ['animação em andamento'],
      note: 'animação sem fim: sai como começa',
      compare: false,
    ),
    CatalogEntry(
      'CalendarDatePicker',
      (_) => CalendarDatePicker(
        initialDate: DateTime(2026, 11, 30),
        firstDate: DateTime(2026),
        lastDate: DateTime(2027),
        currentDate: DateTime(2026, 11, 2),
        onDateChanged: (_) {},
      ),
      size: const Size(320, 320),
      support: Support.cut,
      warnings: ['conteúdo com rolagem cortado'],
      note: 'só o mês visível',
    ),
  ],
  'Cupertino': [
    CatalogEntry(
      'CupertinoButton',
      (_) => _cupertino(const CupertinoButton.filled(onPressed: _noop, child: Text('Salvar'))),
    ),
    CatalogEntry(
      'CupertinoSwitch',
      (_) => const CupertinoSwitch(value: true, onChanged: _ignore),
      support: Support.partial,
      warnings: [_blur],
      note: 'a sombra do botão',
    ),
    CatalogEntry(
      'CupertinoTextField',
      (_) => _cupertino(CupertinoTextField(controller: TextEditingController(text: 'texto'))),
    ),
    CatalogEntry(
      'CupertinoListTile',
      (_) => _cupertino(const CupertinoListTile(title: Text('Pressão'), subtitle: Text('10 bar'))),
      size: const Size(240, 60),
    ),
    CatalogEntry('CupertinoActivityIndicator', (_) => const CupertinoActivityIndicator(animating: false, radius: 20)),
  ],
  'Gráfico': [
    CatalogEntry(
      'LineChart (fl_chart)',
      (_) => _chart,
      size: const Size(260, 140),
      note: 'vetor, com os textos dos eixos',
    ),
  ],
  'Animação': [
    CatalogEntry(
      'AnimatedContainer',
      (_) => AnimatedContainer(
        duration: const Duration(seconds: 1),
        color: _blue,
        padding: const EdgeInsets.all(10),
        child: _sample(),
      ),
    ),
    CatalogEntry(
      'AnimatedOpacity',
      (_) => AnimatedOpacity(opacity: 0.5, duration: const Duration(seconds: 1), child: _sample()),
    ),
    CatalogEntry(
      'AnimatedSwitcher',
      (_) => const AnimatedSwitcher(duration: Duration(seconds: 1), child: Text('Estado')),
    ),
    CatalogEntry(
      'AnimatedCrossFade',
      (_) => AnimatedCrossFade(
        firstChild: _box(_blue),
        secondChild: _box(_red),
        crossFadeState: CrossFadeState.showSecond,
        duration: const Duration(seconds: 1),
      ),
    ),
    CatalogEntry('AnimatedSize', (_) => AnimatedSize(duration: const Duration(seconds: 1), child: _sample())),
    CatalogEntry(
      'TweenAnimationBuilder',
      (_) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(seconds: 1),
        builder: (_, v, _) => Opacity(
          opacity: v,
          child: Padding(
            padding: EdgeInsets.only(left: 20 * v),
            child: _sample(),
          ),
        ),
      ),
      note: 'já no estado final',
    ),
    CatalogEntry('Hero', (_) => Hero(tag: 'a', child: _sample())),
    CatalogEntry('FadeTransition', (_) => FadeTransition(opacity: const AlwaysStoppedAnimation(0.5), child: _sample())),
    CatalogEntry(
      'AnimationController próprio',
      (_) => const _OwnAnimation(),
      support: Support.still,
      warnings: ['animação em andamento'],
      note: 'sai no estado inicial; no PDF, mostre o conteúdo sem a animação',
      compare: false,
    ),
  ],
  'Estado e contexto': [
    CatalogEntry('Builder', (_) => Builder(builder: (c) => Text('${MediaQuery.sizeOf(c).width.round()}'))),
    CatalogEntry('StatefulBuilder', (_) => StatefulBuilder(builder: (_, _) => const Text('estado'))),
    CatalogEntry(
      'FutureBuilder',
      (_) => FutureBuilder(future: _future, builder: (_, s) => Text(s.data ?? 'carregando')),
      note: 'espera o `Future` terminar',
    ),
    CatalogEntry(
      'StreamBuilder',
      (_) =>
          StreamBuilder<String>(initialData: 'inicial', stream: const Stream.empty(), builder: (_, s) => Text(s.data!)),
      note: 'só o dado inicial: não espera o `Stream`',
    ),
    CatalogEntry(
      'ValueListenableBuilder',
      (_) => ValueListenableBuilder(valueListenable: ValueNotifier('valor'), builder: (_, v, _) => Text(v)),
    ),
    CatalogEntry(
      'ListenableBuilder',
      (_) => ListenableBuilder(listenable: ValueNotifier(0), builder: (_, _) => const Text('ouvinte')),
    ),
    CatalogEntry(
      'Theme',
      (c) => Theme(
        data: ThemeData(colorSchemeSeed: _red, fontFamily: 'Montserrat'),
        child: const Center(
          child: FilledButton(onPressed: _noop, child: Text('Tema')),
        ),
      ),
    ),
    CatalogEntry(
      'MediaQuery',
      (c) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.5)),
        child: const Text('Maior'),
      ),
      note: '`size` é o da página',
    ),
    CatalogEntry('Localizations', (c) => Text(MaterialLocalizations.of(c).okButtonLabel)),
    CatalogEntry(
      'Form',
      (_) => Form(child: TextFormField(initialValue: 'campo')),
      size: const Size(200, 60),
    ),
    CatalogEntry('GestureDetector', (_) => GestureDetector(onTap: _noop, child: _sample())),
    CatalogEntry('IgnorePointer', (_) => IgnorePointer(child: _sample())),
    CatalogEntry('AbsorbPointer', (_) => AbsorbPointer(child: _sample())),
    CatalogEntry('MouseRegion', (_) => MouseRegion(child: _sample())),
    CatalogEntry('Semantics', (_) => Semantics(label: 'x', child: _sample())),
    CatalogEntry('Focus', (_) => Focus(autofocus: true, child: _sample())),
    CatalogEntry('Dismissible', (_) => Dismissible(key: const ValueKey(1), child: _sample())),
    CatalogEntry('Draggable', (_) => Draggable(feedback: _box(_red), child: _sample())),
    CatalogEntry('InteractiveViewer', (_) => InteractiveViewer(child: _sample())),
    CatalogEntry('CompositedTransformTarget', (_) => CompositedTransformTarget(link: _link, child: _sample())),
    CatalogEntry('PopScope', (_) => PopScope(child: _sample())),
  ],
};

const Widget _chart = _LineChartSample();

final Future<String> _future = Future.value('pronto');
final LayerLink _link = LayerLink();

class _OwnAnimation extends StatefulWidget {
  const _OwnAnimation();

  @override
  State<_OwnAnimation> createState() => _OwnAnimationState();
}

class _OwnAnimationState extends State<_OwnAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this, duration: const Duration(seconds: 1))
    ..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _controller, child: const Text('Entrada'));
}

class _FlowDelegate extends FlowDelegate {
  @override
  void paintChildren(FlowPaintingContext context) {
    for (var i = 0; i < context.childCount; i++) {
      context.paintChild(i, transform: Matrix4.translationValues(i * 40.0, i * 15.0, 0));
    }
  }

  @override
  bool shouldRepaint(FlowDelegate oldDelegate) => false;
}

class _MultiDelegate extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    for (final (i, id) in ['a', 'b'].indexed) {
      layoutChild(id, const BoxConstraints());
      positionChild(id, Offset(i * 60 + 10, i * 20 + 5));
    }
  }

  @override
  bool shouldRelayout(MultiChildLayoutDelegate oldDelegate) => false;
}

class _SingleDelegate extends SingleChildLayoutDelegate {
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(size.width - childSize.width - 10, 10);

  @override
  bool shouldRelayout(SingleChildLayoutDelegate oldDelegate) => false;
}

class _TriangleClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) => Path()
    ..moveTo(size.width / 2, 0)
    ..lineTo(size.width, size.height)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPath(
      Path()
        ..moveTo(0, size.height)
        ..cubicTo(size.width / 3, 0, size.width * 2 / 3, size.height, size.width, 0),
      Paint()
        ..color = _red
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(CustomPainter oldDelegate) => false;
}

/// Com as opções dos gráficos dos relatórios: grade, eixos, duas séries, área
/// embaixo da curva e limites tracejados.
class _LineChartSample extends StatelessWidget {
  const _LineChartSample();

  @override
  Widget build(BuildContext context) {
    AxisTitles titles(double size, double interval) => AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: size,
        interval: interval,
        getTitlesWidget: (v, _) => Text('${v.round()}', style: const TextStyle(fontSize: 8)),
      ),
    );
    return LineChart(
      LineChartData(
        minX: 0,
        maxX: 10,
        minY: 0,
        maxY: 100,
        gridData: FlGridData(
          horizontalInterval: 25,
          verticalInterval: 2,
          getDrawingHorizontalLine: (_) => const FlLine(color: Color(0xFFDDDDDD), strokeWidth: 0.5),
          getDrawingVerticalLine: (_) => const FlLine(color: Color(0xFFDDDDDD), strokeWidth: 0.5),
        ),
        borderData: FlBorderData(border: Border.all(color: const Color(0xFF888888))),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: titles(28, 25),
          bottomTitles: titles(16, 2),
        ),
        lineTouchData: const LineTouchData(enabled: false),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(y: 80, color: _red, strokeWidth: 1, dashArray: const [4, 3]),
          ],
        ),
        lineBarsData: [
          LineChartBarData(
            spots: const [FlSpot(0, 10), FlSpot(3, 60), FlSpot(6, 40), FlSpot(10, 90)],
            isCurved: true,
            color: _blue,
            belowBarData: BarAreaData(show: true, color: const Color(0x331E88E5)),
          ),
          LineChartBarData(
            spots: const [FlSpot(0, 80), FlSpot(5, 20), FlSpot(10, 30)],
            color: _green,
            barWidth: 1,
            dotData: const FlDotData(show: false),
          ),
        ],
      ),
    );
  }
}
