import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../canvas/pdf_canvas.dart';
import '../document/pdf_build_result.dart';
import '../document/pdf_writer.dart';
import '../image/image_writer.dart';
import '../pagination/section_layout.dart';
import '../render/async_content.dart';
import '../render/environment.dart';
import '../render/errors.dart';
import '../render/offscreen_tree.dart';
import '../render/page_painter.dart';
import '../text/pdf_font.dart';
import '../text/pdf_text.dart';
import 'multi_page.dart';

/// Um documento PDF feito de widgets do Flutter.
///
/// ```dart
/// final bytes = await PdfDocument(
///   fonts: fonts,
///   pages: [
///     MultiPage(children: [
///       Text('Relatório', style: TextStyle(fontSize: 18)),
///       Table(...),
///       KeepTogether(child: MeuGrafico(...)),
///     ]),
///   ],
/// ).build();
/// ```
///
/// Os widgets são montados e medidos fora da tela pelo próprio Flutter, e o
/// desenho deles vai para o PDF em vetor: texto real, linhas e curvas.
class PdfDocument {
  PdfDocument({
    this.fonts = const [],
    required this.pages,
    this.title,
    this.author,
    this.subject,
    this.keywords,
    this.creator,
    this.creationDate,
    this.context,
    this.theme,
    this.textStyle,
    this.builder,
    this.bundle,
    this.loadTimeout = const Duration(seconds: 15),
  }) : assert(
         fonts.isNotEmpty || textStyle?.fontFamily != null || context != null || theme != null,
         'Passe o context, um theme, a família em textStyle ou uma fonte em fonts.',
       );

  /// Fontes além das declaradas no `pubspec.yaml` do app, que a lib carrega
  /// sozinha pelo nome da família. Sem [textStyle], a primeira é a padrão.
  ///
  /// Também servem de reserva: um caractere que a família pedida não tem
  /// (chinês num texto em Montserrat, por exemplo) sai na primeira fonte
  /// registrada que o tenha, como o Flutter faz com as fontes do sistema.
  final List<PdfFont> fonts;

  /// De onde ler o `FontManifest.json` e as fontes declaradas no app. Sem
  /// ele, o `rootBundle`.
  final AssetBundle? bundle;

  /// As partes do documento, na ordem: [MultiPage] ou [SinglePage].
  final List<PdfSection> pages;

  /// Metadados do arquivo, que os leitores mostram nas propriedades.
  final String? title;
  final String? author;
  final String? subject;
  final String? keywords;

  /// O app que criou o documento, por exemplo `diagnox 3.7.3`.
  final String? creator;

  /// Data de criação. Sem ela, a hora da geração.
  final DateTime? creationDate;

  /// De onde o documento herda o tema (`Theme.of`), os textos traduzidos
  /// (`Localizations.of`) e o idioma, como um diálogo aberto dali. Só é lido
  /// quando a geração começa.
  ///
  /// Não herda o resto: `MediaQuery` é o da página, e o que o app põe na
  /// árvore por conta própria (`BlocProvider`, `Provider`, um
  /// `InheritedWidget`) vai em [builder].
  final BuildContext? context;

  /// Tema do documento, no lugar do de [context]. Um app com tema escuro
  /// precisa de um claro: a página é branca.
  final ThemeData? theme;

  /// Estilo de texto padrão, como um `DefaultTextStyle` em volta de tudo.
  ///
  /// Com [context] ou [theme], completa o `bodyMedium` do tema, que é o padrão
  /// na tela. Sem eles: a família da primeira fonte de [fonts], tamanho 10,
  /// preto.
  final TextStyle? textStyle;

  /// Envolve o conteúdo, como o `builder` do `MaterialApp`. Para o que os
  /// widgets procuram na árvore e o [context] não traz:
  ///
  /// ```dart
  /// builder: (context, child) => BlocProvider.value(value: cubit, child: child),
  /// ```
  ///
  /// É chamado mais de uma vez: para cada parte do documento e para os
  /// cabeçalhos e rodapés.
  final TransitionBuilder? builder;

  /// Quanto esperar pelas imagens, SVGs e `FutureBuilder`s. O que não
  /// carregar a tempo fica de fora, com aviso.
  final Duration loadTimeout;

  /// Gera o PDF e devolve os bytes.
  ///
  /// Em modo debug, escreve no console o que não saiu fiel ao Flutter.
  Future<Uint8List> build() async {
    final result = await buildWithReport();
    if (kDebugMode && result.warnings.isNotEmpty) {
      debugPrint('lib_pdf: ${result.warnings.entries.map((e) => '${e.key} ×${e.value}').join('; ')}');
    }
    return result.bytes;
  }

  /// Gera o PDF e devolve também os avisos, os tempos e as contagens.
  Future<PdfBuildResult> buildWithReport() async {
    // Antes de qualquer espera: depois, o context pode já ter saído da tela.
    final environment = PdfEnvironment(
      context: context,
      theme: theme,
      textStyle: textStyle,
      fallbackFamily: fonts.isEmpty ? null : fonts.first.family,
      builder: builder,
    );
    final log = PdfLog();
    final resources = PdfResources();
    final content = PdfAsyncContent(resources, log, timeout: loadTimeout);
    try {
      return await _build(log, resources, content, environment);
    } finally {
      content.dispose();
    }
  }

  Future<PdfBuildResult> _build(
    PdfLog log,
    PdfResources resources,
    PdfAsyncContent content,
    PdfEnvironment environment,
  ) async {
    final registry = PdfFontRegistry(resources, log);
    for (final f in fonts) {
      registry.register(f.family, f.bytes, faceIndex: f.faceIndex);
    }
    final paragraphs = PdfParagraphPainter(registry, log);

    final pageOps = <(PdfSection, String)>[];
    final sw = Stopwatch()..start();

    // 1. Monta e mede tudo fora da tela, e escolhe as quebras de página.
    final layouts = await SectionLayout.layout(
      pages,
      mount: (widget, section, {height}) async {
        final tree = await OffscreenTree.mount(
          widget,
          width: section.contentWidth,
          height: height,
          mediaSize: section.format.size,
          environment: environment,
          content: content,
        );
        final family = environment.style.fontFamily;
        registry.defaultFamily = family;
        // Famílias usadas no texto e ainda não registradas: do pubspec do app.
        await registry.loadFromManifest({
          ?family,
          ...PdfParagraphPainter.familiesIn(tree.root),
          ...content.fontFamilies,
        }, bundle ?? rootBundle);
        return tree;
      },
      baseFontSize: () => environment.style.fontSize ?? 14,
      warn: log.add,
    );
    final layoutTime = sw.elapsed;
    if (environment.inheritedDarkTheme) {
      log.add('o tema do app é escuro e a página é branca: passe um tema claro em PdfDocument.theme');
    }

    // 2. Pinta cada página como uma janela sobre o conteúdo contínuo.
    sw.reset();
    final errors = PdfErrorCollector();
    try {
      for (final layout in layouts) {
        for (var i = 0; i < layout.slices.length; i++) {
          final size = layout.section.format.size;
          final width = PdfWriter.num(size.width), height = PdfWriter.num(size.height);
          final canvas = PdfCanvas(resources, log, visibleWindow: Offset.zero & size)
            // O papel branco. Sem ele, o leitor do Android (que o PdfPreview
            // usa) desenha sobre um fundo transparente, e as cores com
            // transparência saem desbotadas.
            ..writeRaw('q 1 g 0 0 $width $height re f Q\n')
            ..writeRaw('1 0 0 -1 0 $height cm\n');
          errors.guard(() => PagePainter(canvas, paragraphs, log, content.vectorGraphics).paint(layout, i));
          pageOps.add((layout.section, canvas.ops.toString()));
        }
      }
    } finally {
      for (final layout in layouts) {
        layout.dispose();
      }
    }
    final paintTime = sw.elapsed;
    for (final error in errors.errors) {
      log.add('erro ao pintar um widget: ${PdfErrorCollector.summary(error)}');
    }

    // 3. Escreve o arquivo.
    sw
      ..reset()
      ..start();
    final w = PdfWriter();
    final catalog = w.reserve();
    final pagesRef = w.reserve();
    final resourcesRef = w.reserve();
    final fontRefs = <String, Object>{
      for (final font in resources.fonts.values)
        if (font.isUsed) ...font.write(w),
    };
    final xobjects = <String, Object>{};
    for (final pending in resources.images) {
      xobjects[pending.name] = await writeImage(
        w,
        pending.image,
        interpolate: pending.interpolate,
        encoded: resources.encodedOf(pending.image),
      );
      // Clones e imagens criadas pela lib: são dela para descartar.
      pending.image.dispose();
    }
    // Grupos de transparência: usam os mesmos recursos das páginas.
    for (final form in resources.forms) {
      final b = form.bbox;
      xobjects[form.name] = w.addStream({
        'Type': const PdfName('XObject'),
        'Subtype': const PdfName('Form'),
        'BBox': [b.left, b.top, b.right, b.bottom],
        'Group': <String, Object>{
          'Type': const PdfName('Group'),
          'S': const PdfName('Transparency'),
          if (form.isMask) ...{'CS': const PdfName('DeviceRGB'), 'I': true},
        },
        'Resources': resourcesRef,
      }, latin1.encode(form.ops));
    }
    w.set(resourcesRef, <String, Object>{
      if (fontRefs.isNotEmpty) 'Font': fontRefs,
      if (resources.graphicsStates.isNotEmpty || resources.softMasks.isNotEmpty)
        'ExtGState': <String, Object>{
          ...resources.graphicsStates,
          for (final mask in resources.softMasks)
            mask.name: <String, Object>{
              'Type': const PdfName('ExtGState'),
              'SMask': <String, Object>{
                'Type': const PdfName('Mask'),
                'S': PdfName(mask.luminosity ? 'Luminosity' : 'Alpha'),
                'G': xobjects[mask.form]!,
              },
            },
        },
      if (resources.shadings.isNotEmpty) 'Shading': resources.shadings,
      if (xobjects.isNotEmpty) 'XObject': xobjects,
    });
    final kids = <PdfRef>[];
    for (final (spec, ops) in pageOps) {
      final contents = w.addStream({}, latin1.encode(ops));
      kids.add(
        w.add(<String, Object>{
          'Type': const PdfName('Page'),
          'Parent': pagesRef,
          'MediaBox': [0, 0, spec.format.width, spec.format.height],
          'Contents': contents,
          'Resources': resourcesRef,
        }),
      );
    }
    w.set(pagesRef, <String, Object>{'Type': const PdfName('Pages'), 'Kids': kids, 'Count': kids.length});
    w.set(catalog, <String, Object>{'Type': const PdfName('Catalog'), 'Pages': pagesRef});
    final created = PdfWriter.date(creationDate ?? DateTime.now());
    final info = w.add(<String, Object>{
      if (title != null) 'Title': PdfString(title!),
      if (author != null) 'Author': PdfString(author!),
      if (subject != null) 'Subject': PdfString(subject!),
      if (keywords != null) 'Keywords': PdfString(keywords!),
      if (creator != null) 'Creator': PdfString(creator!),
      'Producer': const PdfString('lib_pdf'),
      'CreationDate': created,
      'ModDate': created,
    });
    final bytes = w.build(root: catalog, info: info);
    final writeTime = sw.elapsed;

    return PdfBuildResult(
      bytes: bytes,
      pageCount: kids.length,
      warnings: Map.unmodifiable(log.entries),
      layoutTime: layoutTime,
      paintTime: paintTime,
      writeTime: writeTime,
      imageCount: resources.images.length,
      rasterizedTextCount: resources.images.where((i) => i.isTextFallback).length,
    );
  }
}
