import 'package:flutter/services.dart';

/// Uma fonte TrueType para embutir no PDF.
///
/// O `TextStyle` dos widgets continua escolhendo a fonte pelo nome da
/// família, pelo peso e pelo estilo, como na tela: a lib liga essa escolha
/// aos bytes. O peso e o itálico de cada arquivo são os gravados nele, que
/// são também os que o Flutter usa (o `weight` do `pubspec.yaml` não muda a
/// escolha do Flutter).
///
/// As fontes declaradas no `pubspec.yaml` do app não precisam ser
/// registradas: a lib as carrega sozinha, pelo nome da família. Registre
/// aqui o que o app não declara. Para medir o texto igual ao PDF, a fonte
/// precisa estar carregada também no Flutter (no `pubspec.yaml` ou com um
/// `FontLoader`).
class PdfFont {
  const PdfFont({required this.family, required this.bytes});

  /// Lê a fonte de um asset do app.
  static Future<PdfFont> asset(String path, {required String family}) async {
    final data = await rootBundle.load(path);
    return PdfFont(family: family, bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
  }

  final String family;
  final Uint8List bytes;
}
