import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// O PDF não pôde ser gerado: o Flutter não conseguiu montar ou medir o
/// conteúdo.
class PdfBuildException implements Exception {
  const PdfBuildException(this.message, [this.details]);

  final String message;

  /// O erro do Flutter que causou a falha.
  final FlutterErrorDetails? details;

  @override
  String toString() => 'PdfBuildException: $message';
}

/// Recolhe os erros do Flutter durante a montagem e a pintura. O Flutter não
/// os lança: ele avisa o `FlutterError.onError` e segue. O do app continua
/// sendo avisado.
class PdfErrorCollector {
  final List<FlutterErrorDetails> errors = [];

  /// Um widget que falhou é trocado por uma caixa do tamanho do texto. A do
  /// Flutter tem 100.000 de altura: seriam mais de cem páginas.
  T guard<T>(T Function() body) {
    final onError = FlutterError.onError;
    final errorBuilder = ErrorWidget.builder;
    FlutterError.onError = (details) {
      errors.add(details);
      onError?.call(details);
    };
    ErrorWidget.builder = (details) => PdfErrorBox(kReleaseMode ? null : summary(details));
    try {
      return body();
    } finally {
      FlutterError.onError = onError;
      ErrorWidget.builder = errorBuilder;
    }
  }

  static String summary(FlutterErrorDetails details) {
    final text = details.exceptionAsString().trim();
    return text.split('\n').first.trim();
  }

  /// O erro impediu a medida: alguma parte da árvore ficou sem tamanho.
  static bool brokeLayout(FlutterErrorDetails details) {
    if (details.library != 'rendering library') return false;
    final context = details.context?.toDescription() ?? '';
    return context.contains('performLayout') || context.contains('performResize');
  }
}

/// O que aparece no lugar de um widget que falhou. Como na tela: com a
/// mensagem em desenvolvimento, e só uma caixa cinza no app do cliente.
class PdfErrorBox extends StatelessWidget {
  const PdfErrorBox(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final message = this.message;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFEEEEEE),
        border: message == null ? null : Border.all(color: const Color(0xFFD32F2F)),
      ),
      child: message == null
          ? const SizedBox(width: double.infinity, height: 20)
          : Padding(
              padding: const EdgeInsets.all(4),
              child: Text(
                message,
                textDirection: TextDirection.ltr,
                maxLines: 4,
                style: const TextStyle(fontSize: 8, color: Color(0xFFD32F2F)),
              ),
            ),
    );
  }
}
