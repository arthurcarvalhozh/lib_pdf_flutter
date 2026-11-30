import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../render/offscreen_tree.dart';
import '../widgets/multi_page.dart';
import 'content_strip.dart';
import 'paginator.dart';

/// Monta um widget fora da tela, com as fontes e imagens já carregadas.
typedef MountTree = Future<OffscreenTree> Function(Widget widget, PdfSection section, {double? height});

/// Uma parte do documento, medida e dividida em páginas.
class SectionLayout {
  SectionLayout._(this.section);

  final PdfSection section;

  late OffscreenTree _tree;
  late ContentStrip strip;
  List<PageSlice> slices = const [];
  _Frames? _frames;

  /// Altura mínima reservada para cabeçalho e rodapé, por página.
  final Map<int, double> _reserved = {};

  RenderBox get root => _tree.root;

  bool get _hasFrames => section.header != null || section.footer != null;

  /// O cabeçalho e o rodapé da página [page] desta parte (a contagem começa em 0).
  RenderBox? header(int page) => _frames?.header(page);
  RenderBox? footer(int page) => _frames?.footer(page);

  double headerHeight(int page) => _frames?.header(page)?.size.height ?? 0;
  double footerHeight(int page) => _frames?.footer(page)?.size.height ?? 0;

  /// Altura da página para o conteúdo. Cabeçalho e rodapé grandes demais não
  /// a levam a menos de um quinto da área útil.
  double bodyHeight(int page) {
    final frames = _frames;
    var taken = 0.0;
    if (frames != null) {
      // Páginas ainda não montadas: a altura da última.
      final p = math.min(page, frames.count - 1);
      taken = math.max(headerHeight(p) + footerHeight(p), _reserved[page] ?? 0);
    }
    return math.max(section.contentHeight - taken, section.contentHeight / 5);
  }

  /// Mede e divide em páginas todas as [sections]. [baseFontSize] é o tamanho
  /// do texto padrão; [warn] recebe os avisos.
  static Future<List<SectionLayout>> layout(
    List<PdfSection> sections, {
    required MountTree mount,
    required double Function() baseFontSize,
    required void Function(String message) warn,
  }) async {
    final layouts = <SectionLayout>[];
    try {
      for (final section in sections) {
        final layout = SectionLayout._(section);
        layout._tree = await switch (section) {
          MultiPage(:final children) => mount(
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            section,
          ),
          SinglePage(:final child) => mount(child, section, height: section.contentHeight),
        };
        layouts.add(layout);
        layout._measure(baseFontSize());
      }
      await _paginate(layouts, mount, warn);
      return layouts;
    } on Object {
      for (final layout in layouts) {
        layout.dispose();
      }
      rethrow;
    }
  }

  void _measure(double baseFontSize) {
    final section = this.section;
    strip = ContentStrip.measure(
      _tree.root,
      colored: _tree.coloredBoxes,
      pageHeight: section.contentHeight,
      baseFontSize: section is MultiPage && section.keepTitles ? baseFontSize : null,
    );
  }

  /// O cabeçalho pode mostrar o total de páginas, que só se sabe depois de
  /// dividir o conteúdo, que depende da altura do cabeçalho. Monta, divide e
  /// repete até o total não mudar; em geral, na segunda vez.
  static Future<void> _paginate(List<SectionLayout> layouts, MountTree mount, void Function(String) warn) async {
    var counts = List.filled(layouts.length, 1);
    for (var round = 0; ; round++) {
      final total = counts.fold(0, (a, b) => a + b);
      var first = 1;
      for (final (i, layout) in layouts.indexed) {
        if (layout._hasFrames) await layout._mountFrames(mount, first: first, count: counts[i], total: total);
        first += counts[i];
      }
      final messages = <String>[];
      for (final layout in layouts) {
        layout._divide(messages.add);
      }
      final found = [for (final l in layouts) l.slices.length];
      final stable = [for (var i = 0; i < counts.length; i++) counts[i] == found[i]].every((same) => same);
      if (stable || !layouts.any((l) => l._hasFrames)) {
        messages.forEach(warn);
        break;
      }
      // O total vai e volta entre dois valores (um cabeçalho que muda de
      // altura conforme o total): as alturas param de diminuir.
      if (round >= 2) {
        for (final layout in layouts) {
          layout._reserve();
        }
      }
      if (round == 12) {
        messages.forEach(warn);
        warn('a altura do cabeçalho ou do rodapé muda com o total de páginas; o total pode sair errado');
        break;
      }
      counts = found;
    }
    for (final layout in layouts) {
      layout._checkFit(warn);
    }
  }

  void _divide(void Function(String) warn) {
    if (section is MultiPage) {
      slices = paginate(strip, bodyHeight, warn: warn);
      return;
    }
    if (_tree.resize(height: bodyHeight(0))) _measure(0);
    slices = [PageSlice(start: 0, end: strip.height, lineFrom: double.negativeInfinity, lineTo: double.infinity)];
  }

  void _reserve() {
    final frames = _frames;
    if (frames == null) return;
    for (var p = 0; p < frames.count; p++) {
      _reserved[p] = math.max(_reserved[p] ?? 0, headerHeight(p) + footerHeight(p));
    }
  }

  Future<void> _mountFrames(MountTree mount, {required int first, required int count, required int total}) async {
    final slots = <RenderBox>[];
    final tree = await mount(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < count; i++)
            for (final builder in [section.header, section.footer])
              _FrameSlot(
                child: builder?.call(PdfPageInfo(number: first + i, total: total)) ?? const SizedBox.shrink(),
              ),
        ],
      ),
      section,
    );
    void find(RenderObject node) {
      if (node is _RenderFrameSlot) {
        slots.add(node);
      } else {
        node.visitChildren(find);
      }
    }

    find(tree.root);
    // A anterior sai só agora: ela mantém vivas as imagens já carregadas.
    _frames?.tree.dispose();
    _frames = _Frames(tree, slots);
  }

  void _checkFit(void Function(String) warn) {
    for (var p = 0; p < slices.length; p++) {
      if (headerHeight(p) + footerHeight(p) > section.contentHeight * 4 / 5 + 0.5) {
        warn('cabeçalho e rodapé ocupam mais de 80 % da página');
        break;
      }
    }
    if (section is SinglePage) {
      final rect = strip.extents[_tree.root];
      if (rect != null && rect.bottom > _tree.root.size.height + 0.5) {
        warn('o conteúdo da SinglePage passa do fim da página');
      }
    }
  }

  void dispose() {
    _frames?.tree.dispose();
    _tree.dispose();
  }
}

/// Os cabeçalhos e rodapés de todas as páginas de uma parte, numa árvore só.
class _Frames {
  _Frames(this.tree, this._slots);
  final OffscreenTree tree;

  /// Cabeçalho e rodapé da primeira página, da segunda...
  final List<RenderBox> _slots;

  int get count => _slots.length ~/ 2;

  RenderBox? header(int page) => page < count ? _slots[page * 2] : null;
  RenderBox? footer(int page) => page < count ? _slots[page * 2 + 1] : null;
}

class _FrameSlot extends SingleChildRenderObjectWidget {
  const _FrameSlot({super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFrameSlot();
}

class _RenderFrameSlot extends RenderProxyBox {}
