import 'dart:convert';
import 'dart:io' show ZLibEncoder;
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../document/pdf_writer.dart';
import 'jpeg.dart';

/// Embute uma imagem que o Flutter já decodificou.
///
/// Se [encoded] é o arquivo original e é um JPEG que o PDF mostra igual, ele
/// vai como está, sem decodificar nem recomprimir. Os outros formatos vão
/// pelos pixels, comprimidos sem perda; a transparência vira uma máscara
/// (`SMask`).
///
/// [interpolate] pede ao leitor que suavize a imagem ao ampliá-la.
Future<PdfRef> writeImage(PdfWriter w, ui.Image image, {bool interpolate = true, Uint8List? encoded}) async {
  final jpeg = encoded == null ? null : JpegInfo.parse(encoded);
  // Tamanho diferente: a imagem foi reduzida ao decodificar (cacheWidth).
  if (jpeg != null && jpeg.canEmbed && jpeg.displayWidth == image.width && jpeg.displayHeight == image.height) {
    return _writeJpeg(w, encoded!, jpeg, interpolate);
  }
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  final rgba = data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  final width = image.width, height = image.height;
  final pixels = width * height > _isolateThreshold
      ? await _encodeInIsolate(rgba, width, height)
      : _encodePixels(rgba, width, height);
  return _writePixels(w, pixels, width, height, interpolate);
}

/// A partir de quantos pixels a compressão vai para outra isolate. Comprimir
/// um logo grande leva centenas de milissegundos, e a tela travaria.
const _isolateThreshold = 64 * 1024;

Future<_Pixels> _encodeInIsolate(Uint8List rgba, int width, int height) =>
    Isolate.run(() => _encodePixels(rgba, width, height));

PdfRef _writeJpeg(PdfWriter w, Uint8List bytes, JpegInfo jpeg, bool interpolate) {
  final ref = w.addStream(
    {
      'Type': const PdfName('XObject'),
      'Subtype': const PdfName('Image'),
      'Width': jpeg.width,
      'Height': jpeg.height,
      'ColorSpace': PdfName(jpeg.components == 1 ? 'DeviceGray' : 'DeviceRGB'),
      'BitsPerComponent': 8,
      if (interpolate) 'Interpolate': true,
      'Filter': const PdfName('DCTDecode'),
    },
    bytes,
    compress: false,
  );
  if (jpeg.orientation == 1) return ref;
  // Foto deitada: um formulário do tamanho da imagem (o quadrado unitário)
  // a desenha girada, e quem usa a imagem não precisa saber.
  return w.addStream({
    'Type': const PdfName('XObject'),
    'Subtype': const PdfName('Form'),
    'BBox': [0, 0, 1, 1],
    'Matrix': jpeg.orientationMatrix,
    'Resources': <String, Object>{
      'XObject': <String, Object>{'Im': ref},
    },
  }, latin1.encode('/Im Do'));
}

/// Amostras comprimidas, com ou sem os filtros de linha do PNG.
class _Samples {
  const _Samples(this.data, {required this.predicted});
  final Uint8List data;
  final bool predicted;
}

/// Os pixels prontos para escrever: cor (cinza, indexada ou RGB) e, se houver
/// transparência, o alfa.
class _Pixels {
  const _Pixels(this.color, this.channels, this.palette, this.alpha);
  final _Samples color;
  final int channels;

  /// Cores da imagem indexada, em hexadecimal.
  final List<int>? palette;
  final _Samples? alpha;
}

_Pixels _encodePixels(Uint8List rgba, int width, int height) {
  final n = width * height;
  final alpha = Uint8List(n);
  var opaque = true;
  for (var i = 0; i < n; i++) {
    alpha[i] = rgba[i * 4 + 3];
    if (alpha[i] != 255) opaque = false;
  }
  _Samples? mask;
  if (!opaque) {
    mask = _compress(alpha, width, height, 1);
    // Numa cópia: os bytes podem ser só de leitura.
    rgba = Uint8List.fromList(rgba);
    _bleedColors(rgba, width, height);
  }

  var gray = true;
  final palette = <int, int>{};
  for (var i = 0; i < n; i++) {
    final r = rgba[i * 4], g = rgba[i * 4 + 1], b = rgba[i * 4 + 2];
    if (gray && (r != g || g != b)) gray = false;
    if (palette.length <= 256) palette.putIfAbsent(r << 16 | g << 8 | b, () => palette.length);
    if (!gray && palette.length > 256) break;
  }
  if (gray) {
    final samples = Uint8List(n);
    for (var i = 0; i < n; i++) {
      samples[i] = rgba[i * 4];
    }
    return _Pixels(_compress(samples, width, height, 1), 1, null, mask);
  }
  // Até 256 cores (logos, ícones): um byte por pixel e uma tabela de cores.
  // A suavização fica a cargo do leitor, que interpola as cores, não os
  // índices.
  if (palette.length <= 256) {
    final samples = Uint8List(n);
    for (var i = 0; i < n; i++) {
      samples[i] = palette[rgba[i * 4] << 16 | rgba[i * 4 + 1] << 8 | rgba[i * 4 + 2]]!;
    }
    return _Pixels(_compress(samples, width, height, 1), 1, palette.keys.toList(), mask);
  }
  final samples = Uint8List(n * 3);
  for (var i = 0; i < n; i++) {
    samples[i * 3] = rgba[i * 4];
    samples[i * 3 + 1] = rgba[i * 4 + 1];
    samples[i * 3 + 2] = rgba[i * 4 + 2];
  }
  return _Pixels(_compress(samples, width, height, 3), 3, null, mask);
}

PdfRef _writePixels(PdfWriter w, _Pixels pixels, int width, int height, bool interpolate) {
  PdfRef write(_Samples samples, int channels, Object colorSpace, [PdfRef? smask]) => w.addStream(
    {
      'Type': const PdfName('XObject'),
      'Subtype': const PdfName('Image'),
      'Width': width,
      'Height': height,
      'BitsPerComponent': 8,
      'ColorSpace': colorSpace,
      'SMask': ?smask,
      if (interpolate) 'Interpolate': true,
      'Filter': const PdfName('FlateDecode'),
      if (samples.predicted)
        'DecodeParms': <String, Object>{'Predictor': 15, 'Colors': channels, 'BitsPerComponent': 8, 'Columns': width},
    },
    samples.data,
    compress: false,
  );

  final alpha = pixels.alpha;
  final smask = alpha == null ? null : write(alpha, 1, const PdfName('DeviceGray'));
  final palette = pixels.palette;
  final Object colorSpace;
  if (palette != null) {
    final table = palette.map((c) => c.toRadixString(16).padLeft(6, '0')).join();
    colorSpace = [const PdfName('Indexed'), const PdfName('DeviceRGB'), palette.length - 1, PdfRaw('<$table>')];
  } else {
    colorSpace = PdfName(pixels.channels == 1 ? 'DeviceGray' : 'DeviceRGB');
  }
  return write(pixels.color, pixels.channels, colorSpace, smask);
}

/// O pixel totalmente transparente não tem cor (o Flutter devolve preto), mas
/// o leitor suaviza cor e transparência em separado: a borda do desenho
/// sairia com um contorno escuro. Cada pixel transparente recebe a cor do
/// vizinho visível mais próximo na linha, e as linhas vazias, a da linha ao
/// lado.
void _bleedColors(Uint8List rgba, int width, int height) {
  void copy(int from, int to) {
    rgba[to] = rgba[from];
    rgba[to + 1] = rgba[from + 1];
    rgba[to + 2] = rgba[from + 2];
  }

  final empty = List<bool>.filled(height, false);
  for (var y = 0; y < height; y++) {
    final row = y * width * 4;
    var last = -1;
    for (var x = 0; x < width; x++) {
      final at = row + x * 4;
      if (rgba[at + 3] != 0) {
        // Os transparentes antes do primeiro visível recebem a cor dele.
        if (last < 0) {
          for (var k = 0; k < x; k++) {
            copy(at, row + k * 4);
          }
        }
        last = at;
      } else if (last >= 0) {
        copy(last, at);
      }
    }
    empty[y] = last < 0;
  }
  void copyRow(int from, int to) => rgba.setRange(to * width * 4, (to + 1) * width * 4, rgba, from * width * 4);
  var filled = empty.indexOf(false);
  if (filled < 0) return;
  for (var y = filled - 1; y >= 0; y--) {
    copyRow(filled, y);
  }
  for (var y = filled; y < height; y++) {
    if (empty[y]) {
      copyRow(filled, y);
    } else {
      filled = y;
    }
  }
}

/// Comprime sem filtro ou com os filtros de linha do PNG (que ajudam fotos e
/// degradês), o que der menor.
_Samples _compress(Uint8List samples, int width, int height, int channels) {
  final encoder = ZLibEncoder(level: 6);
  final plain = encoder.convert(samples);
  final filtered = encoder.convert(_pngFilter(samples, width, height, channels));
  final predicted = filtered.length < plain.length;
  return _Samples(Uint8List.fromList(predicted ? filtered : plain), predicted: predicted);
}

/// Filtro de linha do PNG: em cada linha, o dos cinco que deixa a menor soma
/// das diferenças.
Uint8List _pngFilter(Uint8List samples, int width, int height, int bpp) {
  final stride = width * bpp;
  final out = Uint8List((stride + 1) * height);
  final candidates = List.generate(5, (_) => Uint8List(stride));
  for (var y = 0; y < height; y++) {
    final row = y * stride;
    var best = 0;
    var bestSum = -1;
    for (var type = 0; type < 5; type++) {
      final line = candidates[type];
      var sum = 0;
      for (var x = 0; x < stride; x++) {
        final a = x >= bpp ? samples[row + x - bpp] : 0;
        final b = y > 0 ? samples[row + x - stride] : 0;
        final predictor = switch (type) {
          1 => a,
          2 => b,
          3 => (a + b) >> 1,
          4 => _paeth(a, b, x >= bpp && y > 0 ? samples[row + x - stride - bpp] : 0),
          _ => 0,
        };
        final v = (samples[row + x] - predictor) & 0xFF;
        line[x] = v;
        sum += v < 128 ? v : 256 - v;
        if (bestSum >= 0 && sum >= bestSum) break;
      }
      if (bestSum < 0 || sum < bestSum) {
        best = type;
        bestSum = sum;
      }
    }
    final at = y * (stride + 1);
    out[at] = best;
    out.setRange(at + 1, at + 1 + stride, candidates[best]);
  }
  return out;
}

int _paeth(int a, int b, int c) {
  final p = a + b - c;
  final pa = (p - a).abs(), pb = (p - b).abs(), pc = (p - c).abs();
  return pa <= math.min(pb, pc) ? a : (pb <= pc ? b : c);
}
