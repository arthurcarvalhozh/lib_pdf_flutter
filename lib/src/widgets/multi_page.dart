import 'package:flutter/widgets.dart';

import '../document/page_format.dart';

/// Em que página um cabeçalho ou rodapé está.
class PdfPageInfo {
  const PdfPageInfo({required this.number, required this.total});

  /// Número da página no documento, a partir de 1.
  final int number;

  /// Total de páginas do documento.
  final int total;

  bool get isFirst => number == 1;
  bool get isLast => number == total;
}

/// Monta o cabeçalho ou o rodapé de uma página.
typedef PdfPageFrameBuilder = Widget Function(PdfPageInfo page);

/// Uma parte do documento, com formato e margens próprios: [MultiPage] ou
/// [SinglePage].
sealed class PdfSection {
  const PdfSection({required this.format, required this.margin, this.header, this.footer});

  final PdfPageFormat format;
  final EdgeInsets margin;

  /// Cabeçalho de cada página, dentro das margens. A altura pode variar de uma
  /// página para outra: para não ter cabeçalho numa delas, devolva
  /// `SizedBox.shrink()`.
  final PdfPageFrameBuilder? header;

  /// Rodapé de cada página, dentro das margens.
  final PdfPageFrameBuilder? footer;

  /// Largura disponível para o conteúdo.
  double get contentWidth => format.width - margin.horizontal;

  /// Altura disponível em cada página para cabeçalho, conteúdo e rodapé.
  double get contentHeight => format.height - margin.vertical;
}

/// Conteúdo que flui por quantas páginas forem necessárias.
///
/// Os [children] são widgets comuns do Flutter, empilhados como numa
/// `Column` com `crossAxisAlignment: CrossAxisAlignment.stretch`. A lib mede
/// tudo na largura útil da página e escolhe onde quebrar, em qualquer
/// profundidade da árvore: entre linhas de texto, linhas de tabela, filhos de
/// `Column` e blocos. Nada é cortado ao meio, a não ser o que não cabe numa
/// página.
///
/// `KeepTogether`, `KeepWithNext`, `PageBreak` e `RepeatOnEachPage` controlam
/// a quebra.
class MultiPage extends PdfSection {
  const MultiPage({
    super.format = PdfPageFormat.a4,
    super.margin = const EdgeInsets.all(28),
    super.header,
    super.footer,
    this.keepTitles = true,
    required this.children,
  });

  /// Mantém um título na mesma página do começo do que vem depois dele. É
  /// título o filho de uma `Column` de até duas linhas, todo em negrito (600
  /// ou mais) ou ao menos 20 % maior que o texto padrão.
  final bool keepTitles;

  final List<Widget> children;
}

/// Uma página só, do tamanho exato da área útil.
///
/// Como numa tela, [child] recebe o espaço inteiro: `Center`, `Spacer` e
/// `Expanded` funcionam. O que não couber sai da página, com aviso.
class SinglePage extends PdfSection {
  const SinglePage({
    super.format = PdfPageFormat.a4,
    super.margin = const EdgeInsets.all(28),
    super.header,
    super.footer,
    required this.child,
  });

  final Widget child;
}
