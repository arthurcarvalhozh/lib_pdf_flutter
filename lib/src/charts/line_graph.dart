import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../canvas/pdf_path.dart';
import 'graph_axis.dart';
import 'graph_paint.dart';
import 'graph_style.dart';
import 'line_series.dart';

/// Gráfico de linhas, o mesmo na tela e no PDF.
///
/// No PDF sai em vetor: as curvas exatas e os números como texto. Os pontos
/// vão todos, sem redução que se note no papel.
///
/// ```dart
/// LineGraph(
///   series: [
///     LineSeries(tensao, name: 'Tensão'),
///     LineSeries(corrente, name: 'Corrente', secondary: true),
///   ],
///   axis: const GraphAxis(min: 0, max: 30, interval: 5, unit: 'V'),
///   secondaryAxis: const GraphAxis(unit: 'A'),
///   footer: const ['Mín. 10,2 V', 'Máx. 27,9 V'],
/// )
/// ```
///
/// Ocupa a largura que tiver e, se a altura é livre, a largura dividida por
/// [aspectRatio].
class LineGraph extends StatelessWidget {
  const LineGraph({
    super.key,
    required this.series,
    this.axis = const GraphAxis(),
    this.secondaryAxis = const GraphAxis(),
    this.minX,
    this.maxX,
    this.footer = const [],
    this.legend = false,
    this.style,
    this.aspectRatio = 1.6,
  }) : assert(aspectRatio > 0);

  final List<LineSeries> series;

  /// O eixo da esquerda, e o da direita, que só aparece se alguma série o usa.
  final GraphAxis axis;
  final GraphAxis secondaryAxis;

  /// Limites do X. Sem eles, os dos pontos.
  final double? minX;
  final double? maxX;

  /// Textos embaixo, distribuídos de um lado ao outro do gráfico: mínimo,
  /// média, máximo.
  final List<String> footer;

  /// Mostra o nome e o traço das séries que têm nome.
  final bool legend;

  /// Sem ele, o do `GraphCard` em volta, ou [LineGraphStyle.light].
  final LineGraphStyle? style;

  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final style = this.style ?? GraphStyleScope.of(context) ?? LineGraphStyle.light;
    final inks = [
      for (var i = 0; i < series.length; i++)
        GraphStroke(
          series[i].color ?? style.strokeOf(i).color,
          dash: series[i].dash ?? (series[i].color == null ? style.strokeOf(i).dash : const []),
        ),
    ];
    final left = _scale(axis, style, secondary: false);
    final hasRight = series.any((s) => s.secondary);
    final right = hasRight ? _scale(secondaryAxis, style, secondary: true, alignTo: left) : null;
    final rightColor = secondaryAxis.color ?? (hasRight ? inks[series.indexWhere((s) => s.secondary)].color : null);
    final xs = [
      for (final s in series)
        for (final p in s.valid) p.dx,
    ];
    final plot = GraphPlot(
      series: series,
      inks: inks,
      left: left,
      right: right,
      leftColor: axis.color ?? style.axisColor,
      rightColor: rightColor ?? style.axisColor,
      minX: minX ?? xs.fold<double?>(null, (a, x) => a == null ? x : math.min(a, x)) ?? 0,
      maxX: maxX ?? xs.fold<double?>(null, (a, x) => a == null ? x : math.max(a, x)) ?? 1,
      style: style,
      pixel: 1 / (MediaQuery.maybeDevicePixelRatioOf(context) ?? 1),
    );

    final label = DefaultTextStyle.of(context).style.merge(style.labelStyle);
    // Sem lugar para o texto, ele encolhe.
    Widget text(String value, TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(value, style: style, maxLines: 1, softWrap: false, textScaler: TextScaler.noScaling),
    );
    final leftStyle = axis.color == null ? label : label.copyWith(color: axis.color);
    final rightStyle = rightColor == null ? label : label.copyWith(color: rightColor);
    final footerStyle = DefaultTextStyle.of(context).style.merge(style.footerStyle);
    final hasLeft = plot.hasLeft;
    final leftLabels = hasLeft ? left.labels : const <String>[], rightLabels = right?.labels ?? const <String>[];
    final named = legend
        ? [
            for (var i = 0; i < series.length; i++)
              if (series[i].name != null) i,
          ]
        : const <int>[];
    return _LineGraphBody(
      plot: plot,
      aspectRatio: aspectRatio,
      leftLabels: leftLabels.length,
      rightLabels: rightLabels.length,
      footers: footer.length,
      leftUnit: hasLeft && left.unit != null,
      rightUnit: right?.unit != null,
      legend: named.isNotEmpty,
      children: [
        for (final l in leftLabels) text(l, leftStyle),
        for (final l in rightLabels) text(l, rightStyle),
        for (final f in footer) text(f, footerStyle),
        if (left.unit case final unit? when hasLeft) text(unit, leftStyle),
        if (right?.unit case final unit?) text(unit, rightStyle),
        if (named.isNotEmpty)
          Wrap(
            spacing: style.gap * 2.5,
            runSpacing: style.gap / 2,
            alignment: WrapAlignment.center,
            children: [
              for (final i in named)
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomPaint(
                        size: Size(style.gap * 3.5, style.gap * 1.5),
                        painter: _SwatchPainter(inks[i], series[i].width ?? style.lineWidth),
                      ),
                      SizedBox(width: style.gap),
                      text(series[i].name!, label),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
  }

  GraphScale _scale(GraphAxis axis, LineGraphStyle style, {required bool secondary, GraphScale? alignTo}) {
    final own = series.where((s) => s.secondary == secondary);
    final mins = own.map((s) => s.min).nonNulls, maxs = own.map((s) => s.max).nonNulls;
    return GraphScale.resolve(
      axis,
      mins.isEmpty ? null : mins.reduce(math.min),
      maxs.isEmpty ? null : maxs.reduce(math.max),
      headroom: style.headroom,
      alignTo: alignTo,
    );
  }
}

/// O estilo dos gráficos que estão abaixo.
class GraphStyleScope extends InheritedWidget {
  const GraphStyleScope({super.key, required this.style, required super.child});

  final LineGraphStyle style;

  static LineGraphStyle? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GraphStyleScope>()?.style;

  @override
  bool updateShouldNotify(GraphStyleScope oldWidget) => style != oldWidget.style;
}

/// O que o gráfico desenha, com as escalas resolvidas.
class GraphPlot {
  GraphPlot({
    required this.series,
    required this.inks,
    required this.left,
    required this.right,
    required this.leftColor,
    required this.rightColor,
    required this.minX,
    required this.maxX,
    required this.style,
    required this.pixel,
  });

  final List<LineSeries> series;
  final List<GraphStroke> inks;
  final GraphScale left;
  final GraphScale? right;
  final Color leftColor;
  final Color rightColor;
  final double minX;
  final double maxX;
  final LineGraphStyle style;

  /// Tamanho de um pixel da tela.
  final double pixel;

  /// Se o eixo da esquerda mede alguma linha. Sem linha nenhuma, aparece ele.
  bool get hasLeft => right == null || series.any((s) => !s.secondary);

  double _dotRadius(LineSeries series) => (series.width ?? style.lineWidth) * 1.6;

  /// Raio do maior ponto que marca o fim de uma série; zero se nenhuma o tem.
  double get dotRadius => [
    for (final s in series)
      if (s.lastPoint) _dotRadius(s),
  ].fold(0, math.max);

  static double y(GraphScale scale, double value, Rect area) => area.bottom - scale.fraction(value) * area.height;

  void paint(Canvas canvas, Rect area) {
    if (area.width <= 0 || area.height <= 0) return;
    _grid(canvas, area);
    final resolution = graphResolution(canvas, pixel);
    final traces = [
      for (final s in series)
        SeriesTrace(
          s,
          // Um X só: no meio, e não numa divisão por zero.
          (p) => Offset(
            maxX > minX ? area.left + (p.dx - minX) / (maxX - minX) * area.width : area.center.dx,
            y(s.secondary ? right! : left, p.dy, area),
          ),
          resolution: resolution,
        ),
    ];
    for (var i = 0; i < series.length; i++) {
      final width = series[i].width ?? style.lineWidth;
      canvas.save();
      // A folga deixa inteira a linha que corre no limite do gráfico.
      canvas.clipRect(area.inflate(width / 2));
      if (series[i].fill case final fill?) {
        drawGraphPath(canvas, traces[i].area(area.bottom), Paint()..color = fill);
      }
      drawGraphPath(
        canvas,
        traces[i].line(),
        Paint()
          ..color = inks[i].color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeCap = inks[i].dash.isEmpty ? StrokeCap.round : StrokeCap.butt
          ..strokeJoin = StrokeJoin.round,
        dash: inks[i].dash,
      );
      for (final p in traces[i].isolated) {
        canvas.drawCircle(p, width, Paint()..color = inks[i].color);
      }
      canvas.restore();
    }
    // Por cima de todas as linhas, e sem corte: o último ponto fica na borda.
    for (var i = 0; i < series.length; i++) {
      final last = traces[i].last;
      if (!series[i].lastPoint || last == null || !area.inflate(0.01).contains(last)) continue;
      canvas.drawCircle(last, _dotRadius(series[i]), Paint()..color = inks[i].color);
    }
  }

  void _grid(Canvas canvas, Rect area) {
    final grid = Paint()
      ..color = style.gridColor
      ..strokeWidth = style.gridWidth;
    final scale = hasLeft ? left : right!;
    for (final tick in scale.ticks) {
      final at = y(scale, tick, area);
      // A de baixo é o próprio eixo.
      if (at < area.bottom - 0.01) canvas.drawLine(Offset(area.left, at), Offset(area.right, at), grid);
    }
    final axis = Paint()..strokeWidth = style.axisWidth;
    canvas
      ..drawLine(area.topLeft, area.bottomLeft, axis..color = leftColor)
      ..drawLine(area.bottomLeft, area.bottomRight, axis..color = style.axisColor);
    if (right != null) canvas.drawLine(area.topRight, area.bottomRight, axis..color = rightColor);
  }
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.ink, this.width);

  final GraphStroke ink;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final path = PdfPath()
      ..moveTo(0, size.height / 2)
      ..lineTo(size.width, size.height / 2);
    drawGraphPath(
      canvas,
      path,
      Paint()
        ..color = ink.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
      dash: ink.dash,
    );
  }

  @override
  bool shouldRepaint(_SwatchPainter old) => old.ink != ink || old.width != width;
}

class _LineGraphBody extends MultiChildRenderObjectWidget {
  const _LineGraphBody({
    required this.plot,
    required this.aspectRatio,
    required this.leftLabels,
    required this.rightLabels,
    required this.footers,
    required this.leftUnit,
    required this.rightUnit,
    required this.legend,
    required super.children,
  });

  final GraphPlot plot;
  final double aspectRatio;
  final int leftLabels;
  final int rightLabels;
  final int footers;
  final bool leftUnit;
  final bool rightUnit;
  final bool legend;

  @override
  RenderLineGraph createRenderObject(BuildContext context) => RenderLineGraph().._read(this);

  @override
  void updateRenderObject(BuildContext context, RenderLineGraph renderObject) => renderObject.._read(this);
}

class _GraphParentData extends ContainerBoxParentData<RenderBox> {
  /// Falso num número que não coube entre os vizinhos.
  bool visible = true;
}

/// Mede os textos em volta do gráfico, dá a ele o que sobra e o desenha.
class RenderLineGraph extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GraphParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GraphParentData> {
  late _LineGraphBody _config;
  late Rect _area;

  double get _gap => _config.plot.style.gap;

  void _read(_LineGraphBody config) {
    _config = config;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GraphParentData) child.parentData = _GraphParentData();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final width = constraints.hasBoundedWidth ? constraints.maxWidth : 300.0;
    final height = constraints.hasBoundedHeight ? constraints.maxHeight : width / _config.aspectRatio;
    return constraints.constrain(Size(width, height));
  }

  @override
  double computeMinIntrinsicHeight(double width) => width.isFinite ? width / _config.aspectRatio : 0;
  @override
  double computeMaxIntrinsicHeight(double width) => computeMinIntrinsicHeight(width);
  @override
  double computeMinIntrinsicWidth(double height) => 0;
  @override
  double computeMaxIntrinsicWidth(double height) => height.isFinite ? height * _config.aspectRatio : 0;

  @override
  void performLayout() {
    size = computeDryLayout(constraints);
    final children = getChildrenAsList();
    var next = 0;
    List<RenderBox> take(int n) => children.sublist(next, next += n);
    final left = take(_config.leftLabels);
    final right = take(_config.rightLabels);
    final footers = take(_config.footers);
    final leftUnit = take(_config.leftUnit ? 1 : 0).firstOrNull;
    final rightUnit = take(_config.rightUnit ? 1 : 0).firstOrNull;
    final legend = take(_config.legend ? 1 : 0).firstOrNull;

    final side = BoxConstraints(maxWidth: size.width * 0.35);
    var leftWidth = 0.0, rightWidth = 0.0, label = 0.0, unit = 0.0;
    for (final child in [...left, ?leftUnit]) {
      child.layout(side, parentUsesSize: true);
      leftWidth = math.max(leftWidth, child.size.width + _gap);
    }
    for (final child in [...right, ?rightUnit]) {
      child.layout(side, parentUsesSize: true);
      rightWidth = math.max(rightWidth, child.size.width + _gap);
    }
    for (final child in [...left, ...right]) {
      label = math.max(label, child.size.height);
    }
    for (final child in [?leftUnit, ?rightUnit]) {
      unit = math.max(unit, child.size.height);
    }
    // Lugar para o último ponto, que fica na borda.
    rightWidth = math.max(rightWidth, _config.plot.dotRadius);
    final plotWidth = math.max(0.0, size.width - leftWidth - rightWidth);
    var footer = 0.0;
    for (final child in footers) {
      child.layout(BoxConstraints(maxWidth: plotWidth / footers.length), parentUsesSize: true);
      footer = math.max(footer, child.size.height);
    }
    legend?.layout(BoxConstraints(maxWidth: size.width), parentUsesSize: true);
    final legendHeight = legend == null ? 0.0 : legend.size.height + _gap;

    final bottom = size.height - legendHeight - (footers.isEmpty ? label / 2 : math.max(footer + _gap, label / 2));
    // O número da última marca passa dela pela metade da altura dele, se a
    // folga do eixo não for maior que isso.
    final scale = _config.plot.left;
    final rooms = [scale, ?_config.plot.right].map((s) => (s.top - s.max) / (s.top - s.min));
    final room = (bottom - unit) * rooms.reduce(math.min);
    final top = unit + math.max(0.0, label / 2 - room);
    _area = Rect.fromLTRB(leftWidth, top, leftWidth + plotWidth, math.max(top, bottom));

    _placeLabels(left, scale, (child) => _area.left - _gap - child.size.width);
    if (_config.plot.right case final scale?) _placeLabels(right, scale, (_) => _area.right + _gap);
    for (var i = 0; i < footers.length; i++) {
      // O primeiro à esquerda, o último à direita e os outros entre eles.
      final t = footers.length == 1 ? 0.0 : i / (footers.length - 1);
      final free = _area.width - footers[i].size.width;
      _put(footers[i], Offset(_area.left + free * t, _area.bottom + _gap));
    }
    if (leftUnit != null) _put(leftUnit, Offset(_area.left - _gap - leftUnit.size.width, 0));
    if (rightUnit != null) _put(rightUnit, Offset(_area.right + _gap, 0));
    if (legend != null) {
      _put(legend, Offset((size.width - legend.size.width) / 2, size.height - legend.size.height));
    }
  }

  void _placeLabels(List<RenderBox> labels, GraphScale scale, double Function(RenderBox) x) {
    if (labels.isEmpty) return;
    final height = labels.map((l) => l.size.height).reduce(math.max);
    final spacing = _area.height * scale.interval / (scale.top - scale.min);
    // Sem lugar para todos, aparece um a cada tantos.
    final every = spacing <= 0 ? labels.length : math.max(1, (height / spacing).ceil());
    for (var i = 0; i < labels.length; i++) {
      final at = GraphPlot.y(scale, scale.ticks[i], _area);
      _put(labels[i], Offset(x(labels[i]), at - labels[i].size.height / 2), visible: i % every == 0);
    }
  }

  static void _put(RenderBox child, Offset offset, {bool visible = true}) => (child.parentData! as _GraphParentData)
    ..offset = offset
    ..visible = visible;

  static bool _isVisible(RenderObject child) => (child.parentData! as _GraphParentData).visible;

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_isVisible(child)) {
      super.applyPaintTransform(child, transform);
    } else {
      transform.setZero();
    }
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) => visitChildren((c) {
    if (_isVisible(c)) visitor(c);
  });

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) {
    _config.plot.paint(context.canvas, _area.shift(offset));
    visitChildren((child) {
      if (_isVisible(child)) context.paintChild(child, offset + (child.parentData! as _GraphParentData).offset);
    });
  }
}
