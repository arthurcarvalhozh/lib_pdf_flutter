import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Um eixo Y: os limites, o intervalo das marcas e como os números aparecem.
///
/// O que não for dito é escolhido pelos dados, com números redondos.
class GraphAxis {
  const GraphAxis({
    this.min,
    this.max,
    this.interval,
    this.divisions = 4,
    this.expand = true,
    this.headroom,
    this.decimals,
    this.format,
    this.unit,
    this.color,
    this.showLabels = true,
  }) : assert(divisions > 0);

  /// Limites. Sem [min], começa em zero, ou abaixo se houver valor negativo.
  final double? min;
  final double? max;

  /// Distância entre as marcas. Sem ele, o eixo se divide em [divisions]
  /// partes: iguais, se [min] e [max] foram dados; de tamanho redondo, se não.
  final double? interval;
  final int divisions;

  /// Um valor fora de [min] e [max] alarga o eixo, para nenhum pico ficar
  /// escondido. Com `false`, o que passa é cortado.
  final bool expand;

  /// Folga acima da última marca, em intervalos. Sem ela, a do estilo.
  final double? headroom;

  /// Casas decimais dos números. Sem elas, as que o intervalo precisa.
  final int? decimals;

  /// Como escrever um número, no lugar de [decimals].
  final String Function(double value)? format;

  /// Escrita no alto do eixo.
  final String? unit;

  /// Cor dos números e da linha do eixo. Sem ela, a do estilo; no eixo
  /// secundário, a da série dele.
  final Color? color;

  final bool showLabels;
}

/// Um [GraphAxis] com tudo resolvido.
class GraphScale {
  GraphScale._(this.min, this.max, this.top, this.interval, this._axis, this._decimals);

  /// A escala de [axis] para valores de [dataMin] a [dataMax] (null: não há
  /// valores).
  ///
  /// A folga é de [headroom] intervalos, se o eixo não diz outra; com
  /// [alignTo], a que põe a última marca na altura da última da outra escala.
  factory GraphScale.resolve(
    GraphAxis axis,
    double? dataMin,
    double? dataMax, {
    double headroom = 0,
    GraphScale? alignTo,
  }) {
    final low = dataMin ?? axis.min ?? 0, high = dataMax ?? axis.max ?? 1;
    final grewDown = axis.expand && axis.min != null && low < axis.min! - _eps(axis.min!);
    final grewUp = axis.expand && axis.max != null && high > axis.max! + _eps(axis.max!);
    final fixedMin = axis.min != null && !grewDown, fixedMax = axis.max != null && !grewUp;
    var min = fixedMin ? axis.min! : (axis.min == null ? math.min(0.0, low) : low);
    var max = fixedMax ? axis.max! : high;
    if (max <= min) max = min + (min == 0 || fixedMin ? 1 : min.abs());

    var step = axis.interval ?? 0;
    // Um intervalo que daria centenas de marcas é engano de configuração.
    if (step <= 0 || (max - min) / step > 100) {
      step = (max - min) / axis.divisions;
      if (!fixedMin || !fixedMax) step = _round(step);
    }
    if (!fixedMin) min = (min / step + 1e-9).floorToDouble() * step;
    if (!fixedMax) max = min + ((max - min) / step - 1e-9).ceilToDouble() * step;
    final room = axis.headroom == null && alignTo != null
        ? (max - min) * (alignTo.top - alignTo.max) / (alignTo.max - alignTo.min)
        : step * (axis.headroom ?? headroom);
    return GraphScale._(min, max, max + room, step, axis, axis.decimals ?? _decimalsFor(step, min));
  }

  final double min;

  /// Última marca possível; [top] é o fim do eixo, com a folga.
  final double max;
  final double top;
  final double interval;
  final GraphAxis _axis;
  final int _decimals;

  String? get unit => _axis.unit;
  Color? get color => _axis.color;

  late final List<double> ticks = [
    for (var i = 0; min + i * interval <= max + interval * 1e-6; i++) min + i * interval,
  ];

  List<String> get labels => _axis.showLabels ? [for (final t in ticks) _label(t)] : const [];

  String _label(double value) {
    if (_axis.format case final format?) return format(value);
    final text = value.toStringAsFixed(_decimals);
    // "-0" e "-0.00".
    return text.startsWith('-') && !text.contains(RegExp('[1-9]')) ? text.substring(1) : text;
  }

  /// Onde [value] fica no eixo: 0 embaixo, 1 no alto.
  double fraction(double value) => (value - min) / (top - min);

  static double _eps(double v) => math.max(v.abs(), 1) * 1e-9;

  /// O número redondo (1, 2, 2,5 ou 5 vezes uma potência de 10) que não é
  /// menor que [step].
  static double _round(double step) {
    final power = math.pow(10, (math.log(step) / math.ln10).floor()).toDouble();
    for (final k in const [1, 2, 2.5, 5]) {
      if (step <= power * k * (1 + 1e-9)) return power * k;
    }
    return power * 10;
  }

  static int _decimalsFor(double step, double min) {
    for (var d = 0; d < 6; d++) {
      final k = math.pow(10, d);
      if ([step, min].every((v) => ((v * k) - (v * k).roundToDouble()).abs() < 1e-6 * math.max(1, (v * k).abs()))) {
        return d;
      }
    }
    return 6;
  }
}
