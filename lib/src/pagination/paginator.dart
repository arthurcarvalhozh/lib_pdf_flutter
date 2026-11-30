import 'dart:math' as math;

import 'content_strip.dart';

/// O que uma página mostra da faixa de conteúdo.
class PageSlice {
  const PageSlice({
    required this.start,
    required this.end,
    required this.lineFrom,
    required this.lineTo,
    this.repeats = const [],
  });

  final double start;
  final double end;

  /// A página pinta as linhas de texto com o meio depois de [lineFrom] e até
  /// [lineTo]: cada linha sai em uma página só, e inteira, mesmo quando a
  /// faixa de duas páginas se sobrepõe.
  final double lineFrom;
  final double lineTo;

  /// Repetidos no topo da página, antes do conteúdo.
  final List<StripRepeat> repeats;

  double get repeatsHeight => _height(repeats);

  static double _height(List<StripRepeat> repeats) => repeats.fold(0, (h, r) => h + r.region.height);
}

/// Divide [strip] em páginas. [bodyHeight] dá a altura disponível em cada
/// uma, sem cabeçalho e rodapé (a contagem começa em 0).
///
/// [warn] recebe o que não deu para quebrar bem.
List<PageSlice> paginate(
  ContentStrip strip,
  double Function(int page) bodyHeight, {
  void Function(String message)? warn,
}) => _Paginator(strip, bodyHeight, warn ?? (_) {}).run();

/// Onde uma página termina e a seguinte começa.
class _Cut {
  const _Cut(this.end, this.next, this.lineTo);
  final double end;

  /// Null: não há mais nada.
  final double? next;
  final double lineTo;
}

class _Paginator {
  _Paginator(this.strip, this.bodyHeight, this.warn);

  final ContentStrip strip;
  final double Function(int page) bodyHeight;
  final void Function(String) warn;

  static const _eps = 0.05;

  /// Mais saltos que isto atrás de um lugar para quebrar é sinal de duas
  /// colunas desencontradas: não há lugar limpo por perto.
  static const _maxMoves = 14;
  static const _maxLineMoves = 6;

  List<PageSlice> run() {
    final slices = <PageSlice>[];
    var start = 0.0;
    var lineFrom = double.negativeInfinity;
    // O último PageBreak usado: a página seguinte pode começar antes dele.
    var lastForced = double.negativeInfinity;
    while (true) {
      final page = slices.length;
      final repeats = page == 0 ? const <StripRepeat>[] : _repeats(start, page);
      final available = bodyHeight(page) - PageSlice._height(repeats);
      final target = start + available;
      var forced = strip.forcedBreakAfter(math.max(start, lastForced));
      while (forced != null && !_hasContentBefore(forced, start)) {
        lastForced = forced;
        forced = strip.forcedBreakAfter(forced);
      }
      final _Cut cut;
      if (forced != null && forced <= target + _eps) {
        // Depois de um PageBreak o espaço em branco fica: foi pedido. Ao lado
        // dele, numa Row, pode haver texto que a quebra cortaria.
        cut = _splitLines(start, forced) ?? _Cut(forced, forced, forced);
        lastForced = forced;
      } else if (strip.inkBottom <= target + _eps) {
        cut = _Cut(math.max(strip.height, start), null, double.infinity);
      } else {
        cut = _cut(start, target, page, lineFrom);
      }
      final last = cut.next == null;
      slices.add(
        PageSlice(
          start: start,
          end: cut.end,
          lineFrom: lineFrom,
          lineTo: last ? double.infinity : cut.lineTo,
          repeats: repeats,
        ),
      );
      if (last) return slices;
      start = cut.next!;
      lineFrom = cut.lineTo;
    }
  }

  /// Se a página que começa em [start] tem algo a mostrar antes do `PageBreak`
  /// em [y]. Sem nada, ele não faz diferença.
  bool _hasContentBefore(double y, double start) {
    final ink = strip.nextInk(start);
    if (ink == null || ink >= y - _eps) return false;
    // Ao lado dele, a primeira linha de texto da página.
    return !strip.lines.any((l) => l.top <= start + _eps && l.bottom > y + _eps);
  }

  List<StripRepeat> _repeats(double start, int page) {
    final repeats = strip.repeatsAt(start);
    if (PageSlice._height(repeats) <= bodyHeight(page) / 2) return repeats;
    warn('conteúdo a repetir (RepeatOnEachPage) maior que metade da página; não repetido');
    return const [];
  }

  /// Altura livre numa página [page] que comece em [start].
  double _capacity(double start, int page) {
    final body = bodyHeight(page);
    final repeats = PageSlice._height(strip.repeatsAt(start));
    return repeats <= body / 2 ? body - repeats : body;
  }

  _Cut _cut(double start, double target, int page, double lineFrom) {
    // Só o que resiste e cabe inteiro na página seguinte: o que não cabe vai
    // ser cortado de qualquer jeito.
    final all = [
      for (final h in strip.holds)
        if (h.top < target && h.bottom > start + _eps) h,
    ];
    final holds = [
      for (final h in all)
        if (h.height <= _capacity(h.top, page + 1) + _eps) h,
    ];

    for (var level = StripHold.orphan; level <= StripHold.ink; level++) {
      final y = _search(holds, start, target, level);
      if (y != null) return _clean(y, all);
      if (level < StripHold.block) continue;
      // Não cabe nesta página nem no topo dela, mas cabe na seguinte, que é
      // maior (o cabeçalho desta é alto, por exemplo): esta fica em branco.
      if (_capacity(start, page + 1) > target - start + _eps) {
        final blocked = holds.any((h) => h.level == level && h.top <= start + _eps && h.bottom > target + _eps);
        if (blocked) return _Cut(start, start, lineFrom);
      }
      // Não há lugar limpo: duas colunas lado a lado desencontradas, ou as
      // células de uma linha de tabela maior que a página. Os blocos ficam
      // inteiros, e as linhas de texto são repartidas.
      final blocks = _search(holds, start, target, level, lines: false);
      if (blocks == null) continue;
      final split = _splitLines(start, blocks);
      if (split != null) return split;
      if (!_crossesLine(blocks)) return _clean(blocks, all);
    }
    return _splitLines(start, target) ?? _clean(target, all);
  }

  /// O maior y até [target] que não corta nenhum trecho de [level] ou mais.
  double? _search(List<StripHold> holds, double start, double target, int level, {bool lines = true}) {
    var y = target;
    var moves = 0, lineMoves = 0;
    while (true) {
      double? top;
      var onlyLines = true;
      for (final h in holds) {
        if (h.level < level || (h.isLine && !lines)) continue;
        if (h.top >= y - _eps || h.bottom <= y + _eps) continue;
        top = math.min(top ?? h.top, h.top);
        if (!h.isLine) onlyLines = false;
      }
      if (top == null) return y;
      if (top <= start + _eps) return null;
      y = top;
      if (++moves > _maxMoves || (onlyLines && ++lineMoves > _maxLineMoves)) return null;
    }
  }

  _Cut _clean(double y, List<StripHold> all) {
    final sliced = all.any((h) => h.level == StripHold.ink && h.top < y - _eps && h.bottom > y + _eps);
    if (!sliced) return _Cut(y, strip.nextInk(y), y);
    warn('conteúdo maior que a página cortado');
    return _Cut(y, y, y);
  }

  bool _crossesLine(double y) => strip.lines.any((l) => l.top < y - _eps && l.bottom > y + _eps);

  /// Quebra em [y] um lugar com linhas de texto atravessadas. Cada linha vai
  /// inteira para uma das páginas, e as duas mostram um pedaço em comum do que
  /// está em volta delas (fundo, bordas). Null se não há o que repartir.
  _Cut? _splitLines(double start, double y) {
    var crossed = false;
    var limit = double.infinity;
    for (final line in strip.lines) {
      // As que passam de y e as que começam depois dele vão para a outra
      // página. Um meio só separa todas, mesmo com alturas diferentes.
      if (line.bottom <= y + _eps || line.top <= start + _eps) continue;
      if (line.top < y - _eps) crossed = true;
      limit = math.min(limit, line.center);
    }
    if (!crossed) return null;
    final lineTo = limit - _eps;
    var next = y;
    for (final line in strip.lines) {
      if (line.center > lineTo && line.top < next) next = line.top;
    }
    return next <= start + _eps ? null : _Cut(y, next, lineTo);
  }
}
