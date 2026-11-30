import 'dart:convert';
import 'dart:typed_data';

/// O que o PDF precisa saber de um arquivo JPEG para embuti-lo como está
/// (`DCTDecode`), sem decodificar.
class JpegInfo {
  const JpegInfo({
    required this.width,
    required this.height,
    required this.components,
    required this.orientation,
    required this.hasForeignProfile,
  });

  /// Tamanho gravado no arquivo, antes da rotação do EXIF.
  final int width;
  final int height;

  /// 1 (cinza), 3 (cor) ou 4 (CMYK).
  final int components;

  /// Orientação do EXIF, de 1 (normal) a 8. As fotos de celular costumam
  /// vir deitadas, com a rotação só aqui; o Flutter aplica a rotação ao
  /// decodificar, e o leitor de PDF, não.
  final int orientation;

  /// Tem perfil de cor que não é o sRGB (Display P3, Adobe RGB). O Flutter
  /// converte para sRGB ao decodificar; embutido como está, as cores
  /// mudariam.
  final bool hasForeignProfile;

  bool get swapsAxes => orientation >= 5;

  /// Tamanho depois da rotação: o que o Flutter informa na imagem.
  int get displayWidth => swapsAxes ? height : width;
  int get displayHeight => swapsAxes ? width : height;

  /// Se o leitor de PDF mostra este JPEG com as mesmas cores do Flutter.
  /// CMYK fica de fora: cada leitor converte do seu jeito.
  bool get canEmbed => (components == 1 || components == 3) && !hasForeignProfile;

  /// Lê o cabeçalho, ou devolve null se não é um JPEG que o `DCTDecode`
  /// aceita (só linha de base e progressivo, de 8 bits).
  static JpegInfo? parse(Uint8List bytes) {
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) return null;
    var orientation = 1;
    final profile = <int, Uint8List>{};
    var i = 2;
    while (i + 4 <= bytes.length) {
      if (bytes[i] != 0xFF) return null;
      final marker = bytes[i + 1];
      if (marker == 0xFF) {
        i++; // Preenchimento antes do marcador.
        continue;
      }
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD8)) {
        i += 2; // Marcadores sem tamanho.
        continue;
      }
      if (marker == 0xD9 || marker == 0xDA) return null; // Dados antes do quadro.
      final length = bytes[i + 2] << 8 | bytes[i + 3];
      final start = i + 4, end = i + 2 + length;
      if (length < 2 || end > bytes.length) return null;
      switch (marker) {
        case 0xC0 || 0xC1 || 0xC2:
          if (length < 8 || bytes[start] != 8) return null;
          final components = bytes[start + 5];
          return JpegInfo(
            height: bytes[start + 1] << 8 | bytes[start + 2],
            width: bytes[start + 3] << 8 | bytes[start + 4],
            components: components,
            orientation: orientation,
            hasForeignProfile: profile.isNotEmpty && !_isSrgb(profile),
          );
        // Sem perda, hierárquico ou aritmético: o DCTDecode não lê.
        case 0xC3 || 0xC5 || 0xC6 || 0xC7 || 0xC9 || 0xCA || 0xCB || 0xCD || 0xCE || 0xCF:
          return null;
        case 0xE1:
          orientation = _exifOrientation(Uint8List.sublistView(bytes, start, end)) ?? orientation;
        case 0xE2:
          const tag = 'ICC_PROFILE\u0000';
          if (end - start > 14 && latin1.decode(bytes.sublist(start, start + 12)) == tag) {
            profile[bytes[start + 12]] = Uint8List.sublistView(bytes, start + 14, end);
          }
      }
      i = end;
    }
    return null;
  }

  /// O nome do perfil está na etiqueta `desc`, em ASCII ou em UTF-16.
  static bool _isSrgb(Map<int, Uint8List> chunks) {
    final data = BytesBuilder();
    for (final key in chunks.keys.toList()..sort()) {
      data.add(chunks[key]!);
    }
    final text = latin1.decode(data.takeBytes()).replaceAll('\u0000', '');
    return text.contains('sRGB');
  }

  static int? _exifOrientation(Uint8List segment) {
    if (segment.length < 14 || latin1.decode(segment.sublist(0, 6)) != 'Exif\u0000\u0000') return null;
    final tiff = ByteData.sublistView(segment, 6);
    final order = tiff.getUint16(0);
    if (order != 0x4949 && order != 0x4D4D) return null;
    final endian = order == 0x4949 ? Endian.little : Endian.big;
    final ifd = tiff.getUint32(4, endian);
    if (ifd + 2 > tiff.lengthInBytes) return null;
    final count = tiff.getUint16(ifd, endian);
    for (var n = 0; n < count; n++) {
      final at = ifd + 2 + n * 12;
      if (at + 12 > tiff.lengthInBytes) return null;
      if (tiff.getUint16(at, endian) != 0x0112) continue;
      final value = tiff.getUint16(at + 8, endian);
      return value >= 1 && value <= 8 ? value : null;
    }
    return null;
  }

  /// Matriz do PDF que leva o quadrado unitário do JPEG deitado ao quadrado
  /// unitário da imagem em pé. No espaço de imagem do PDF a linha 0 fica no
  /// topo (y = 1).
  List<int> get orientationMatrix => switch (orientation) {
    2 => const [-1, 0, 0, 1, 1, 0], // espelho horizontal
    3 => const [-1, 0, 0, -1, 1, 1], // 180°
    4 => const [1, 0, 0, -1, 0, 1], // espelho vertical
    5 => const [0, -1, -1, 0, 1, 1], // transposta
    6 => const [0, -1, 1, 0, 0, 1], // 90° horário
    7 => const [0, 1, 1, 0, 0, 0], // transversa
    8 => const [0, 1, -1, 0, 1, 0], // 90° anti-horário
    _ => const [1, 0, 0, 1, 0, 0],
  };
}
