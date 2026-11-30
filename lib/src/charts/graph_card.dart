import 'package:flutter/material.dart';

import '../canvas/pdf_path.dart';
import 'graph_paint.dart';
import 'graph_style.dart';
import 'line_graph.dart';

/// Cores e textos de um [GraphCard].
class GraphCardStyle {
  const GraphCardStyle({
    required this.body,
    required this.tab,
    required this.divider,
    this.dividerWidth = 1.2,
    this.radius = 8,
    this.titleStyle = const TextStyle(fontSize: 8, fontWeight: FontWeight.w600, color: Color(0xFFFFFFFF)),
    this.valueStyle = const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFFFFFFFF)),
    this.graph = _onDark,
  });

  /// Cinza, quase preto e branco: o cartão do relatório como sai na impressora
  /// preto e branco.
  static const grayscale = GraphCardStyle(body: Color(0xFF595959), tab: Color(0xFF1E1E1E), divider: Color(0xFFFFFFFF));

  /// As cores do app: o corpo na primária, a aba na secundária.
  factory GraphCardStyle.fromTheme(ThemeData theme) {
    final colors = theme.colorScheme;
    return GraphCardStyle(body: colors.primary, tab: colors.secondary, divider: colors.surface);
  }

  static const _onDark = LineGraphStyle(
    axisColor: Color(0xB3FFFFFF),
    gridColor: Color(0x73FFFFFF),
    strokes: [
      GraphStroke(Color(0xFFFFFFFF)),
      GraphStroke(Color(0xFFD0D0D0), dash: [4, 2]),
      GraphStroke(Color(0xFFFFFFFF), dash: [1.2, 1.6]),
      GraphStroke(Color(0xFFBDBDBD)),
    ],
    labelStyle: TextStyle(fontSize: 7, fontWeight: FontWeight.w600, color: Color(0xFFFFFFFF)),
    footerStyle: TextStyle(fontSize: 7, fontWeight: FontWeight.w500, color: Color(0xB8FFFFFF)),
    headroom: 0.35,
  );

  final Color body;
  final Color tab;

  /// A linha entre a aba e o corpo.
  final Color divider;
  final double dividerWidth;
  final double radius;
  final TextStyle titleStyle;
  final TextStyle valueStyle;

  /// Estilo dos gráficos dentro do cartão.
  final LineGraphStyle graph;

  /// O mesmo estilo com letras, linhas e cantos [factor] vezes maiores: os
  /// tamanhos são os do papel, e na tela o cartão costuma ser maior.
  GraphCardStyle scaled(double factor) => GraphCardStyle(
    body: body,
    tab: tab,
    divider: divider,
    dividerWidth: dividerWidth * factor,
    radius: radius * factor,
    titleStyle: scaleText(titleStyle, factor),
    valueStyle: scaleText(valueStyle, factor),
    graph: graph.scaled(factor),
  );
}

/// Cartão de gráfico: o título numa aba, o valor atual e o gráfico.
///
/// ```dart
/// GraphCard(
///   title: 'Posição do atuador',
///   value: '42,5',
///   unit: 'mm',
///   child: LineGraph(series: [LineSeries(posicao)]),
/// )
/// ```
///
/// A página nunca o corta. Se a altura é livre, é a largura dividida por
/// [aspectRatio].
class GraphCard extends StatelessWidget {
  const GraphCard({
    super.key,
    required this.title,
    required this.child,
    this.value,
    this.unit,
    this.style = GraphCardStyle.grayscale,
    this.aspectRatio = 1.45,
  }) : assert(aspectRatio > 0);

  final String title;

  /// Valor atual, à direita da aba.
  final String? value;
  final String? unit;

  /// O gráfico. Um `LineGraph` aqui segue o estilo do cartão.
  final Widget child;

  final GraphCardStyle style;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final valueStyle = base.merge(style.valueStyle);
    return AspectRatio(
      aspectRatio: aspectRatio,
      child: CustomPaint(
        painter: GraphCardPainter(style),
        child: CustomMultiChildLayout(
          delegate: _CardLayout(),
          children: [
            LayoutId(
              id: _Slot.title,
              // Até duas linhas; se não couberem, o título encolhe.
              child: LayoutBuilder(
                builder: (_, constraints) => Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                      child: Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textScaler: TextScaler.noScaling,
                        style: base.merge(style.titleStyle).copyWith(height: 1.1),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (value != null)
              LayoutId(
                id: _Slot.value,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text.rich(
                      TextSpan(
                        text: value,
                        children: [
                          if (unit != null)
                            TextSpan(
                              text: ' $unit',
                              style: TextStyle(
                                fontSize: (valueStyle.fontSize ?? 11) * 0.65,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                        ],
                      ),
                      maxLines: 1,
                      softWrap: false,
                      textScaler: TextScaler.noScaling,
                      style: valueStyle,
                    ),
                  ),
                ),
              ),
            LayoutId(
              id: _Slot.graph,
              child: GraphStyleScope(style: style.graph, child: child),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Slot { title, value, graph }

/// Medidas da aba, em partes da largura e da altura do cartão.
abstract final class _Tab {
  static const flatY = 0.16625;
  static const leftY = 0.26;
  static const curveX = 0.18;
  static const flatX = 0.42;
  static const endX = 0.58;
  static const marginX = 0.055;
}

class _CardLayout extends MultiChildLayoutDelegate {
  @override
  void performLayout(Size size) {
    final w = size.width, h = size.height;
    final header = h * _Tab.flatY, margin = w * _Tab.marginX, inset = header * 0.08;
    layoutChild(_Slot.title, BoxConstraints.tight(Size(w * (_Tab.flatX + 0.03) - margin, header - inset * 2)));
    positionChild(_Slot.title, Offset(margin, inset));
    if (hasChild(_Slot.value)) {
      final left = w * (_Tab.endX + 0.02);
      layoutChild(_Slot.value, BoxConstraints.tight(Size(w - margin - left, header)));
      positionChild(_Slot.value, Offset(left, 0));
    }
    final top = h * (_Tab.flatY + 0.05), bottom = h * 0.05;
    layoutChild(_Slot.graph, BoxConstraints.tight(Size(w - margin * 2, h - top - bottom)));
    positionChild(_Slot.graph, Offset(margin, top));
  }

  @override
  bool shouldRelayout(_CardLayout oldDelegate) => false;
}

/// O corpo, a aba e a linha entre os dois.
class GraphCardPainter extends CustomPainter {
  const GraphCardPainter(this.style);

  final GraphCardStyle style;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final body = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(style.radius));
    // A borda da aba, da esquerda para a direita.
    void edge(PdfPath path) => path
      ..cubicTo(w * 0.025, h * 0.22875, w * 0.075, h * _Tab.flatY, w * _Tab.curveX, h * _Tab.flatY)
      ..lineTo(w * _Tab.flatX, h * _Tab.flatY)
      ..cubicTo(w * 0.555, h * _Tab.flatY, w * 0.525, h * 0.06, w * _Tab.endX, 0);

    final tab = PdfPath()
      ..moveTo(0, 0)
      ..lineTo(0, h * _Tab.leftY);
    edge(tab);
    tab.close();
    final divider = PdfPath()..moveTo(0, h * _Tab.leftY);
    edge(divider);

    canvas
      ..drawRRect(body, Paint()..color = style.body)
      ..save()
      ..clipRRect(body);
    drawGraphPath(canvas, tab, Paint()..color = style.tab);
    drawGraphPath(
      canvas,
      divider,
      Paint()
        ..color = style.divider
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.dividerWidth,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(GraphCardPainter old) => old.style != style;
}
