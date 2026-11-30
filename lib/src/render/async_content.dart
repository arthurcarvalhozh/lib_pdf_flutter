import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../canvas/pdf_canvas.dart';
import '../vector/vector_graphic.dart';
import '../vector/vector_graphic_painter.dart';
import 'errors.dart';

/// Espera o que os widgets carregam de forma assíncrona antes da pintura:
/// imagens (`Image`, `DecorationImage`), desenhos vetoriais (`SvgPicture`) e
/// `FutureBuilder`.
///
/// Na tela, a imagem que ainda não carregou aparece num quadro seguinte. O
/// PDF tem um quadro só.
class PdfAsyncContent {
  PdfAsyncContent(this.resources, this.log, {required this.timeout});

  final PdfResources resources;
  final PdfLog log;

  /// Quanto esperar, no total de cada árvore. O que passar disso fica de
  /// fora, com aviso.
  final Duration timeout;

  /// Algum widget mostraria o conteúdo com uma transição (`FadeInImage`,
  /// `frameBuilder`) porque ele chegou depois do primeiro quadro. Montada de
  /// novo, com tudo já carregado, a árvore o mostra direto.
  bool needsRemount = false;

  /// Os render objects dos desenhos vetoriais da árvore atual.
  Map<RenderObject, PdfVectorGraphic> vectorGraphics = {};

  final Set<(ImageProvider, ImageConfiguration)> _requested = {};
  final Set<Future<Object?>> _futures = Set.identity();
  final List<void Function()> _cleanups = [];
  final Map<ByteData, Future<VectorGraphic?>> _graphics = Map.identity();

  /// Desenho de cada widget vetorial, por elemento. Null: não tem tradução,
  /// e o que o Flutter pintar é rasterizado.
  final Map<Element, VectorGraphic?> _vectorElements = Map.identity();
  final Map<(VectorGraphic, ColorFilter), Map<Color, Color>> _filtered = {};

  /// Famílias de fonte dos textos dos desenhos.
  Iterable<String> get fontFamilies => _vectorElements.values.expand((g) => g?.families ?? const <String>{});

  /// Monta tudo o que falta e chama [pump] até nada mais carregar.
  Future<void> settle(Element root, void Function() pump) async {
    final clock = Stopwatch()..start();
    // O limite de voltas segura um FutureBuilder que cria um Future novo a
    // cada build.
    for (var round = 0; round < 200; round++) {
      final pending = _scan(root);
      final remaining = timeout - clock.elapsed;
      if (remaining <= Duration.zero) {
        if (pending.isNotEmpty || _waitingForVector(root)) {
          log.add('conteúdo assíncrono não carregou em ${timeout.inMilliseconds} ms; pintado sem ele');
        }
        break;
      }
      var timedOut = false;
      if (pending.isNotEmpty) {
        await Future.wait(pending).timeout(
          remaining,
          onTimeout: () {
            timedOut = true;
            return const [];
          },
        );
      }
      final waitingForVector = _waitingForVector(root);
      await Future<void>.delayed(Duration(milliseconds: waitingForVector && pending.isEmpty ? 4 : 0));
      pump();
      if (timedOut) {
        log.add('conteúdo assíncrono não carregou em ${timeout.inMilliseconds} ms; pintado sem ele');
        break;
      }
      // Pelo menos três voltas: um build pode agendar outro.
      if (round >= 2 && pending.isEmpty && !waitingForVector) break;
    }
    await _bindVectors();
  }

  /// Avisa do que o Flutter não conseguiu montar.
  void reportErrors(List<FlutterErrorDetails> errors) {
    for (final e in errors) {
      log.add('erro ao montar um widget: ${PdfErrorCollector.summary(e)}');
    }
  }

  /// Solta as imagens. Chamar depois de escrever o arquivo.
  void dispose() {
    for (final cleanup in _cleanups) {
      cleanup();
    }
    _cleanups.clear();
  }

  /// Procura o que falta carregar e devolve o que esperar.
  List<Future<void>> _scan(Element root) {
    final pending = <Future<void>>[];
    void image(ImageProvider provider, ImageConfiguration configuration, {bool transition = false}) {
      if (!_requested.add((provider, configuration))) return;
      pending.add(_loadImage(provider, configuration, transition: transition));
    }

    void visit(Element e) {
      final w = e.widget;
      if (w is Image) {
        final size = w.width != null && w.height != null ? Size(w.width!, w.height!) : null;
        image(w.image, createLocalImageConfiguration(e, size: size), transition: w.frameBuilder != null);
      } else if (w is FutureBuilder) {
        final future = w.future;
        if (future != null && _futures.add(future)) {
          pending.add(future.then((_) {}, onError: (Object _) {}));
        }
      } else if (e is StatefulElement && !_vectorElements.containsKey(e) && _DuckType.isVectorWidget(w)) {
        _vectorElements[e] = null;
        pending.add(_loadVector(e));
      }
      if (e is RenderObjectElement && e.renderObject is RenderDecoratedBox) {
        final box = e.renderObject as RenderDecoratedBox;
        final decoration = box.decoration;
        final decorationImage = switch (decoration) {
          BoxDecoration(:final image) => image,
          ShapeDecoration(:final image) => image,
          _ => null,
        };
        if (decorationImage != null && box.hasSize) {
          image(decorationImage.image, box.configuration.copyWith(size: box.size));
        }
      }
      e.visitChildElements(visit);
    }

    _vectorElements.removeWhere((e, _) => !e.mounted);
    visit(root);
    return pending;
  }

  // --------------------------------------------------------------- imagens

  Future<void> _loadImage(ImageProvider provider, ImageConfiguration configuration, {required bool transition}) async {
    final completer = Completer<ui.Image?>();
    final stream = provider.resolve(configuration);
    // Enquanto o ouvinte existir, o Flutter mantém a imagem viva: quem a
    // pedir na pintura a recebe na hora.
    final listener = ImageStreamListener(
      (info, synchronous) {
        if (completer.isCompleted) {
          info.dispose(); // Quadros seguintes de uma imagem animada.
          return;
        }
        if (!synchronous && transition) needsRemount = true;
        _cleanups.add(info.dispose);
        completer.complete(info.image);
      },
      onError: (error, _) {
        if (completer.isCompleted) return;
        log.add('imagem não carregada: $error');
        completer.complete(null);
      },
    );
    stream.addListener(listener);
    _cleanups.add(() => stream.removeListener(listener));
    final image = await completer.future;
    if (image == null) return;
    final bytes = await _encoded(provider, configuration);
    if (bytes != null && _isJpeg(bytes)) resources.encodedImages.add((image, bytes));
  }

  /// O arquivo original da imagem, quando dá para ler: JPEG vai para o PDF
  /// sem recomprimir. Imagens da rede e redimensionadas (`cacheWidth`) ficam
  /// com os pixels decodificados.
  static Future<Uint8List?> _encoded(ImageProvider provider, ImageConfiguration configuration) async {
    try {
      switch (provider) {
        case MemoryImage():
          return provider.bytes;
        case FileImage():
          return await provider.file.readAsBytes();
        case AssetBundleImageProvider():
          final key = await provider.obtainKey(configuration);
          final data = await key.bundle.load(key.name);
          return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        default:
          return null;
      }
    } on Object {
      return null; // Os pixels já foram decodificados: servem.
    }
  }

  static bool _isJpeg(Uint8List bytes) => bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8;

  // ------------------------------------------------------ desenhos vetoriais

  Future<void> _loadVector(Element e) async {
    final ByteData data;
    try {
      data = await _DuckType.loadBytes(e);
    } on Object catch (error) {
      log.add('desenho vetorial não carregado: $error');
      return;
    }
    final graphic = await (_graphics[data] ??= _decode(data));
    if (e.mounted) _vectorElements[e] = graphic;
    if (graphic != null && _DuckType.hasTransition(e.widget)) needsRemount = true;
  }

  Future<VectorGraphic?> _decode(ByteData data) async {
    final VectorGraphic graphic;
    try {
      graphic = VectorGraphic.parse(data);
    } on UnsupportedVectorGraphic catch (e) {
      log.add('SVG com ${e.reason} rasterizado');
      return null;
    }
    _cleanups.add(graphic.dispose);
    for (final MapEntry(key: id, value: bytes) in graphic.imageData.entries) {
      try {
        final codec = await ui.instantiateImageCodec(bytes);
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        graphic.images[id] = image;
        if (_isJpeg(bytes)) resources.encodedImages.add((image, bytes));
      } on Object catch (e) {
        log.add('imagem dentro de SVG não carregada: $e');
      }
    }
    return graphic;
  }

  bool _waitingForVector(Element root) => _vectorElements.entries.any(
    (e) => e.value != null && e.key.mounted && _DuckType.pictureRenderObject(e.key) == null,
  );

  Future<void> _bindVectors() async {
    vectorGraphics = {};
    for (final MapEntry(key: element, value: graphic) in _vectorElements.entries) {
      if (graphic == null || !element.mounted) continue;
      final renderObject = _DuckType.pictureRenderObject(element);
      if (renderObject == null) continue;
      final (filter, opacity, clip) = _DuckType.appearance(element.widget);
      vectorGraphics[renderObject] = PdfVectorGraphic(
        graphic,
        colorFilter: filter,
        filteredColors: filter == null
            ? const {}
            : _filtered[(graphic, filter)] ??= await _applyFilter(filter, graphic.colors.toList()),
        opacity: opacity,
        clip: clip,
      );
    }
  }

  /// Aplica [filter] a cada cor. O `ColorFilter` é opaco: pinta-se um pixel
  /// por cor e lê-se o resultado.
  static Future<Map<Color, Color>> _applyFilter(ColorFilter filter, List<Color> colors) async {
    if (colors.isEmpty) return const {};
    const columns = 256;
    final rows = (colors.length / columns).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    for (final (i, color) in colors.indexed) {
      canvas.drawRect(
        Rect.fromLTWH((i % columns).toDouble(), (i ~/ columns).toDouble(), 1, 1),
        Paint()
          ..color = color
          ..colorFilter = filter
          ..isAntiAlias = false,
      );
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(columns, rows);
    picture.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    return {
      for (final (i, color) in colors.indexed)
        color: Color.fromARGB(
          data!.getUint8(i * 4 + 3),
          data.getUint8(i * 4),
          data.getUint8(i * 4 + 1),
          data.getUint8(i * 4 + 2),
        ),
    };
  }
}

/// Reconhece os widgets do `vector_graphics` (o `SvgPicture` monta um) pelo
/// que eles oferecem, sem a lib depender do pacote nem de uma versão dele.
///
/// As chamadas são dinâmicas de propósito. Não usam nomes de tipo, que mudam
/// com `--obfuscate`; os nomes de membros são trocados nos dois lados, e o
/// compilador mantém todo membro chamado dinamicamente.
abstract final class _DuckType {
  static final Map<Type, bool> _widgets = {};
  static final Map<Type, bool> _renderObjects = {};

  /// Um widget com `loader`, que por sua vez sabe carregar os bytes
  /// compilados (`loadBytes`).
  static bool isVectorWidget(Widget w) => _widgets[w.runtimeType] ??= _probe(() {
    final dynamic loader = (w as dynamic).loader;
    return loader.loadBytes is Function;
  });

  static Future<ByteData> loadBytes(Element e) async {
    final dynamic loader = (e.widget as dynamic).loader;
    final Object? data = await (loader.loadBytes(e) as Future<Object?>);
    return data! as ByteData;
  }

  /// O render object que pinta o desenho, depois que ele carregou.
  static RenderObject? pictureRenderObject(Element e) {
    RenderObject? found;
    void visit(Element child) {
      if (found != null) return;
      if (child is RenderObjectElement) {
        final ro = child.renderObject;
        if (_renderObjects[ro.runtimeType] ??= _probe(() => (ro as dynamic).pictureInfo != null)) {
          found = ro;
          return;
        }
      }
      child.visitChildElements(visit);
    }

    e.visitChildElements(visit);
    return found;
  }

  /// Filtro de cor, opacidade e corte no viewBox do widget.
  static (ColorFilter?, double, bool) appearance(Widget w) {
    T? read<T>(Object? Function() get) {
      try {
        return get() as T?;
      } on Object {
        return null;
      }
    }

    final dynamic d = w;
    return (
      read<ColorFilter>(() => d.colorFilter as Object?),
      read<Animation<double>>(() => d.opacity as Object?)?.value ?? 1,
      read<bool>(() => d.clipViewbox as Object?) ?? true,
    );
  }

  static bool hasTransition(Widget w) => _probe(() => (w as dynamic).transitionDuration != null);

  static bool _probe(bool Function() test) {
    try {
      return test();
    } on Object {
      return false; // Sem o membro, ou com outro tipo: não é um deles.
    }
  }
}
