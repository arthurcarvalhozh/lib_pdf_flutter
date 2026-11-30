import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../canvas/pdf_canvas.dart';
import '../document/pdf_build_result.dart';
import '../document/pdf_writer.dart';
import '../image/image_writer.dart';
import '../pagination/page_breaks.dart';
import '../render/async_content.dart';
import '../render/offscreen_tree.dart';
import '../render/pdf_painting_context.dart';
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
    this.textStyle,
    this.bundle,
    this.loadTimeout = const Duration(seconds: 15),
  }) : assert(
         fonts.isNotEmpty || textStyle?.fontFamily != null,
         'Diga a família padrão em textStyle ou registre uma fonte em fonts.',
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

  final List<MultiPage> pages;

  /// Metadados do arquivo, que os leitores mostram nas propriedades.
  final String? title;
  final String? author;
  final String? subject;
  final String? keywords;

  /// O app que criou o documento, por exemplo `diagnox 3.7.3`.
  final String? creator;

  /// Data de criação. Sem ela, a hora da geração.
  final DateTime? creationDate;

  /// Estilo de texto padrão, como um `DefaultTextStyle` em volta de tudo.
  /// Sem ele: a família da primeira fonte de [fonts], tamanho 10, preto.
  final TextStyle? textStyle;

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
    final log = PdfLog();
    final resources = PdfResources();
    final content = PdfAsyncContent(resources, log, timeout: loadTimeout);
    try {
      return await _build(log, resources, content);
    } finally {
      content.dispose();
    }
  }

  Future<PdfBuildResult> _build(PdfLog log, PdfResources resources, PdfAsyncContent content) async {
    final registry = PdfFontRegistry(resources, log);
    for (final f in fonts) {
      registry.register(f.family, f.bytes, faceIndex: f.faceIndex);
    }
    final paragraphs = PdfParagraphPainter(registry, log);
    final style = textStyle?.fontFamily != null
        ? textStyle!
        : TextStyle(fontFamily: fonts.first.family, fontSize: 10, color: const Color(0xFF000000)).merge(textStyle);
    registry.defaultFamily = style.fontFamily;

    final pageOps = <(MultiPage, String)>[];
    var layoutTime = Duration.zero;
    var paintTime = Duration.zero;
    final sw = Stopwatch();

    for (final spec in pages) {
      // 1. Monta e mede a árvore fora da tela.
      sw
        ..reset()
        ..start();
      final tree = await OffscreenTree.mount(
        DefaultTextStyle(
          style: style,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: spec.children,
          ),
        ),
        width: spec.contentWidth,
        mediaSize: spec.format.size,
        content: content,
      );
      final root = tree.root;
      // Famílias usadas no texto e ainda não registradas: do pubspec do app.
      await registry.loadFromManifest({
        style.fontFamily!,
        ...PdfParagraphPainter.familiesIn(root),
        ...content.fontFamilies,
      }, bundle ?? rootBundle);
      final contentHeight = root.size.height;
      final starts = computePageStarts(root, contentHeight, spec.contentHeight);
      layoutTime += sw.elapsed;

      // 2. Pinta cada página como uma janela sobre o conteúdo contínuo.
      sw
        ..reset()
        ..start();
      final margin = spec.margin;
      for (var i = 0; i < starts.length; i++) {
        final start = starts[i];
        final end = i + 1 < starts.length ? starts[i + 1] : contentHeight;
        final window = Rect.fromLTWH(margin.left, margin.top, spec.contentWidth, end - start);
        final canvas = PdfCanvas(resources, log, visibleWindow: window)
          ..writeRaw('1 0 0 -1 0 ${PdfWriter.num(spec.format.height)} cm\n')
          ..save()
          ..clipRect(window)
          ..translate(margin.left, margin.top - start);
        PdfPaintingContext(canvas, paragraphs, log, Offset.zero & root.size, vectorGraphics: content.vectorGraphics)
          ..paintChild(root, Offset.zero)
          ..dispose();
        canvas.restore();
        pageOps.add((spec, canvas.ops.toString()));
      }
      paintTime += sw.elapsed;
      tree.dispose();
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
