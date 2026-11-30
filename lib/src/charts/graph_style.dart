import 'package:flutter/painting.dart';

/// Cor e tracejado de uma linha.
class GraphStroke {
  const GraphStroke(this.color, {this.dash = const []});

  final Color color;

  /// Tamanho do traço e do vão; vazio, linha cheia.
  final List<double> dash;
}

TextStyle scaleText(TextStyle style, double factor) => style.fontSize == null
    ? style
    : style.copyWith(
        fontSize: style.fontSize! * factor,
        letterSpacing: style.letterSpacing == null ? null : style.letterSpacing! * factor,
      );

/// Como um `LineGraph` aparece. Os tamanhos são os do papel; para a tela, use
/// [scaled].
class LineGraphStyle {
  const LineGraphStyle({
    this.axisColor = const Color(0xFF616161),
    this.axisWidth = 0.5,
    this.gridColor = const Color(0xFFBDBDBD),
    this.gridWidth = 0.35,
    this.lineWidth = 1.2,
    this.strokes = _paper,
    this.labelStyle = const TextStyle(fontSize: 7, color: Color(0xFF424242)),
    this.footerStyle = const TextStyle(fontSize: 7, color: Color(0xFF616161)),
    this.headroom = 0,
    this.gap = 4,
  });

  /// Linhas escuras, para fundo claro.
  static const light = LineGraphStyle();

  static const _paper = [
    GraphStroke(Color(0xFF1E1E1E)),
    GraphStroke(Color(0xFF757575), dash: [4, 2]),
    GraphStroke(Color(0xFF1E1E1E), dash: [1.2, 1.6]),
    GraphStroke(Color(0xFF9E9E9E)),
  ];

  final Color axisColor;
  final double axisWidth;
  final Color gridColor;
  final double gridWidth;
  final double lineWidth;

  /// Linhas das séries que não dizem a cor, na ordem delas; depois da última,
  /// recomeça.
  final List<GraphStroke> strokes;

  /// Números dos eixos e legenda. Completa o estilo de texto em volta.
  final TextStyle labelStyle;

  /// Textos embaixo do gráfico.
  final TextStyle footerStyle;

  /// Folga acima da última marca, em intervalos.
  final double headroom;

  /// Distância entre o gráfico e os textos em volta.
  final double gap;

  /// O mesmo estilo com letras, linhas e distâncias [factor] vezes maiores.
  LineGraphStyle scaled(double factor) => LineGraphStyle(
    axisColor: axisColor,
    axisWidth: axisWidth * factor,
    gridColor: gridColor,
    gridWidth: gridWidth * factor,
    lineWidth: lineWidth * factor,
    strokes: [
      for (final s in strokes) GraphStroke(s.color, dash: [for (final d in s.dash) d * factor]),
    ],
    labelStyle: scaleText(labelStyle, factor),
    footerStyle: scaleText(footerStyle, factor),
    headroom: headroom,
    gap: gap * factor,
  );

  GraphStroke strokeOf(int index) =>
      strokes.isEmpty ? const GraphStroke(Color(0xFF1E1E1E)) : strokes[index % strokes.length];
}
