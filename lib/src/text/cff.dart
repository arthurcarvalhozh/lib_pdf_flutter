import 'dart:math' as math;
import 'dart:typed_data';

/// Contornos de uma fonte OpenType CFF (a tabela `CFF `, Type 2
/// charstrings): os ícones do MaterialIcons e as fontes CJK do sistema
/// Android são assim.
///
/// Só lê os contornos, em unidades da fonte (Y para cima). Métricas e mapa
/// de caracteres vêm das tabelas comuns, lidas pelo `TrueTypeFont`.
class CffOutlines {
  /// [offset] é o início da tabela `CFF ` dentro de [bytes].
  CffOutlines(Uint8List bytes, int offset) : _data = ByteData.sublistView(bytes), _base = offset {
    final headerSize = _data.getUint8(_base + 2);
    final names = _Index(_data, _base + headerSize);
    final topDicts = _Index(_data, names.next);
    final strings = _Index(_data, topDicts.next);
    _globalSubrs = _Index(_data, strings.next);
    if (topDicts.count == 0) throw const FormatException('CFF sem Top DICT');
    final top = _dict(topDicts.start(0), topDicts.stop(0));
    if ((top[_op(12, 6)]?.first ?? 2) != 2) throw const FormatException('CFF com charstrings que não são Type 2');
    final charStrings = top[17];
    if (charStrings == null) throw const FormatException('CFF sem CharStrings');
    _charStrings = _Index(_data, _base + charStrings.first.toInt());

    final fdArray = top[_op(12, 36)];
    final fdSelect = top[_op(12, 37)];
    if (fdArray != null && fdSelect != null) {
      // Fonte CID: cada glifo aponta para um Font DICT com o seu Private.
      final fds = _Index(_data, _base + fdArray.first.toInt());
      _localSubrs = [for (var i = 0; i < fds.count; i++) _privateSubrs(_dict(fds.start(i), fds.stop(i))[18])];
      _fdSelect = _readFdSelect(_base + fdSelect.first.toInt(), _charStrings.count);
    } else {
      _localSubrs = [_privateSubrs(top[18])];
    }
  }

  final ByteData _data;
  final int _base;
  late final _Index _globalSubrs;
  late final _Index _charStrings;
  late final List<_Index?> _localSubrs;
  Uint8List? _fdSelect;

  int get glyphCount => _charStrings.count;

  static int _op(int a, int b) => (a << 8) | b;

  _Index? _privateSubrs(List<num>? private) {
    if (private == null || private.length < 2) return null;
    final size = private[0].toInt();
    final start = _base + private[1].toInt();
    final subrs = _dict(start, start + size)[19];
    return subrs == null ? null : _Index(_data, start + subrs.first.toInt());
  }

  Uint8List _readFdSelect(int o, int glyphs) {
    final result = Uint8List(glyphs);
    final format = _data.getUint8(o);
    if (format == 0) {
      for (var g = 0; g < glyphs; g++) {
        result[g] = _data.getUint8(o + 1 + g);
      }
    } else if (format == 3) {
      final ranges = _data.getUint16(o + 1);
      for (var r = 0; r < ranges; r++) {
        final first = _data.getUint16(o + 3 + r * 3);
        final fd = _data.getUint8(o + 5 + r * 3);
        final next = _data.getUint16(o + 3 + (r + 1) * 3);
        for (var g = first; g < next && g < glyphs; g++) {
          result[g] = fd;
        }
      }
    } else {
      throw FormatException('FDSelect formato $format não suportado');
    }
    return result;
  }

  /// Um DICT: operador (com escape em `12 << 8 | x`) para os operandos.
  Map<int, List<num>> _dict(int start, int end) {
    final result = <int, List<num>>{};
    var operands = <num>[];
    var p = start;
    while (p < end) {
      final b0 = _data.getUint8(p);
      if (b0 <= 21) {
        var op = b0;
        p++;
        if (b0 == 12) {
          op = _op(12, _data.getUint8(p));
          p++;
        }
        result[op] = operands;
        operands = <num>[];
      } else if (b0 == 28) {
        operands.add(_data.getInt16(p + 1));
        p += 3;
      } else if (b0 == 29) {
        operands.add(_data.getInt32(p + 1));
        p += 5;
      } else if (b0 == 30) {
        final (value, next) = _real(p + 1);
        operands.add(value);
        p = next;
      } else if (b0 >= 32 && b0 <= 246) {
        operands.add(b0 - 139);
        p++;
      } else if (b0 >= 247 && b0 <= 250) {
        operands.add((b0 - 247) * 256 + _data.getUint8(p + 1) + 108);
        p += 2;
      } else if (b0 >= 251 && b0 <= 254) {
        operands.add(-(b0 - 251) * 256 - _data.getUint8(p + 1) - 108);
        p += 2;
      } else {
        p++; // reservado
      }
    }
    return result;
  }

  (double, int) _real(int p) {
    final s = StringBuffer();
    while (true) {
      final b = _data.getUint8(p++);
      for (final nibble in [b >> 4, b & 0xF]) {
        switch (nibble) {
          case <= 9:
            s.write(nibble);
          case 0xA:
            s.write('.');
          case 0xB:
            s.write('E');
          case 0xC:
            s.write('E-');
          case 0xE:
            s.write('-');
          case 0xF:
            return (double.tryParse(s.toString()) ?? 0, p);
        }
      }
    }
  }

  /// O contorno do glifo, em unidades da fonte, como operadores de caminho
  /// do PDF (`m`, `l`, `c`, `h`), e a caixa que o contém. Null para glifo
  /// vazio (espaço).
  CffGlyph? glyph(int gid) {
    if (gid < 0 || gid >= _charStrings.count) return null;
    final local = _localSubrs[_fdSelect == null ? 0 : _fdSelect![gid]];
    final interpreter = _Type2(_data, _globalSubrs, local);
    interpreter.run(_charStrings.start(gid), _charStrings.stop(gid), 0);
    return interpreter.result();
  }
}

/// Deslocamento dos números de subrotina, que dependem do tamanho da lista.
int _subrBias(int count) => count < 1240 ? 107 : (count < 33900 ? 1131 : 32768);

/// Contorno de um glifo: operadores do PDF e a caixa, em unidades da fonte.
class CffGlyph {
  const CffGlyph(this.ops, this.bbox);
  final String ops;
  final List<double> bbox; // xMin yMin xMax yMax
}

/// Um INDEX do CFF: lista de trechos de bytes.
class _Index {
  _Index(this._data, int o) {
    count = _data.getUint16(o);
    if (count == 0) {
      _offsets = o + 2;
      _offSize = 0;
      _dataStart = o + 2;
      next = o + 2;
      return;
    }
    _offSize = _data.getUint8(o + 2);
    _offsets = o + 3;
    _dataStart = o + 3 + (count + 1) * _offSize - 1;
    next = _dataStart + _offset(count);
  }

  final ByteData _data;
  late final int count;
  late final int _offSize;
  late final int _offsets;
  late final int _dataStart;

  /// Onde começa o que vem depois do INDEX.
  late final int next;

  int _offset(int i) {
    var v = 0;
    for (var k = 0; k < _offSize; k++) {
      v = (v << 8) | _data.getUint8(_offsets + i * _offSize + k);
    }
    return v;
  }

  /// Início e fim do trecho [i].
  int start(int i) => _dataStart + _offset(i);
  int stop(int i) => _dataStart + _offset(i + 1);
}

/// Interpretador de Type 2 charstrings (Adobe TN #5177), só a parte que
/// desenha: as dicas (stems, hintmask) são lidas e descartadas.
class _Type2 {
  _Type2(this._data, this._global, this._local);

  final ByteData _data;
  final _Index _global;
  final _Index? _local;

  final List<double> _stack = [];
  final StringBuffer _ops = StringBuffer();
  double _x = 0, _y = 0;
  bool _open = false;
  bool _done = false;
  int _stems = 0;
  bool _haveWidth = false;
  double _minX = double.infinity,
      _minY = double.infinity,
      _maxX = double.negativeInfinity,
      _maxY = double.negativeInfinity;

  CffGlyph? result() {
    if (_open) _ops.write('h\n');
    if (_ops.isEmpty) return null;
    return CffGlyph(_ops.toString(), [_minX, _minY, _maxX, _maxY]);
  }

  static String _n(double v) {
    final r = (v * 100).round() / 100;
    return r == r.roundToDouble() ? r.toInt().toString() : r.toString();
  }

  void _point(double x, double y) {
    _minX = math.min(_minX, x);
    _maxX = math.max(_maxX, x);
    _minY = math.min(_minY, y);
    _maxY = math.max(_maxY, y);
  }

  void _moveTo(double dx, double dy) {
    if (_open) _ops.write('h\n');
    _x += dx;
    _y += dy;
    _ops.write('${_n(_x)} ${_n(_y)} m\n');
    _point(_x, _y);
    _open = true;
  }

  void _lineTo(double dx, double dy) {
    _x += dx;
    _y += dy;
    _ops.write('${_n(_x)} ${_n(_y)} l\n');
    _point(_x, _y);
  }

  void _curveTo(double dx1, double dy1, double dx2, double dy2, double dx3, double dy3) {
    final x1 = _x + dx1, y1 = _y + dy1;
    final x2 = x1 + dx2, y2 = y1 + dy2;
    _x = x2 + dx3;
    _y = y2 + dy3;
    _ops.write('${_n(x1)} ${_n(y1)} ${_n(x2)} ${_n(y2)} ${_n(_x)} ${_n(_y)} c\n');
    _point(x1, y1);
    _point(x2, y2);
    _point(_x, _y);
  }

  /// A largura opcional vem antes dos argumentos do primeiro operador que
  /// limpa a pilha; aqui só é descartada.
  void _width(bool hasExtra) {
    if (!_haveWidth && hasExtra && _stack.isNotEmpty) _stack.removeAt(0);
    _haveWidth = true;
  }

  void _stemHints() {
    _width(_stack.length.isOdd);
    _stems += _stack.length ~/ 2;
    _stack.clear();
  }

  void run(int start, int end, int depth) {
    if (depth > 10) throw const FormatException('CFF: subrotinas aninhadas demais');
    var p = start;
    while (p < end && !_done) {
      final b0 = _data.getUint8(p);
      p++;
      if (b0 >= 32 || b0 == 28) {
        if (b0 == 28) {
          _stack.add(_data.getInt16(p).toDouble());
          p += 2;
        } else if (b0 <= 246) {
          _stack.add((b0 - 139).toDouble());
        } else if (b0 <= 250) {
          _stack.add(((b0 - 247) * 256 + _data.getUint8(p) + 108).toDouble());
          p++;
        } else if (b0 <= 254) {
          _stack.add((-(b0 - 251) * 256 - _data.getUint8(p) - 108).toDouble());
          p++;
        } else {
          _stack.add(_data.getInt32(p) / 65536.0);
          p += 4;
        }
        continue;
      }
      final s = _stack;
      switch (b0) {
        case 1 || 3 || 18 || 23: // hstem vstem hstemhm vstemhm
          _stemHints();
        case 19 || 20: // hintmask cntrmask
          _stemHints();
          p += (_stems + 7) ~/ 8;
        case 21: // rmoveto
          _width(s.length > 2);
          _moveTo(s[s.length - 2], s[s.length - 1]);
          s.clear();
        case 22: // hmoveto
          _width(s.length > 1);
          _moveTo(s.last, 0);
          s.clear();
        case 4: // vmoveto
          _width(s.length > 1);
          _moveTo(0, s.last);
          s.clear();
        case 5: // rlineto
          for (var i = 0; i + 1 < s.length; i += 2) {
            _lineTo(s[i], s[i + 1]);
          }
          s.clear();
        case 6 || 7: // hlineto vlineto
          var horizontal = b0 == 6;
          for (var i = 0; i < s.length; i++) {
            horizontal ? _lineTo(s[i], 0) : _lineTo(0, s[i]);
            horizontal = !horizontal;
          }
          s.clear();
        case 8: // rrcurveto
          for (var i = 0; i + 5 < s.length; i += 6) {
            _curveTo(s[i], s[i + 1], s[i + 2], s[i + 3], s[i + 4], s[i + 5]);
          }
          s.clear();
        case 24: // rcurveline
          var i = 0;
          for (; i + 5 < s.length - 2; i += 6) {
            _curveTo(s[i], s[i + 1], s[i + 2], s[i + 3], s[i + 4], s[i + 5]);
          }
          _lineTo(s[i], s[i + 1]);
          s.clear();
        case 25: // rlinecurve
          var i = 0;
          for (; i + 1 < s.length - 6; i += 2) {
            _lineTo(s[i], s[i + 1]);
          }
          _curveTo(s[i], s[i + 1], s[i + 2], s[i + 3], s[i + 4], s[i + 5]);
          s.clear();
        case 26: // vvcurveto
          var i = 0;
          var dx1 = 0.0;
          if (s.length.isOdd) dx1 = s[i++];
          for (; i + 3 < s.length; i += 4) {
            _curveTo(dx1, s[i], s[i + 1], s[i + 2], 0, s[i + 3]);
            dx1 = 0;
          }
          s.clear();
        case 27: // hhcurveto
          var i = 0;
          var dy1 = 0.0;
          if (s.length.isOdd) dy1 = s[i++];
          for (; i + 3 < s.length; i += 4) {
            _curveTo(s[i], dy1, s[i + 1], s[i + 2], s[i + 3], 0);
            dy1 = 0;
          }
          s.clear();
        case 30 || 31: // vhcurveto hvcurveto
          var horizontal = b0 == 31;
          var i = 0;
          while (i + 3 < s.length) {
            final last = s.length - i == 5;
            final extra = last ? s[i + 4] : 0.0;
            if (horizontal) {
              _curveTo(s[i], 0, s[i + 1], s[i + 2], extra, s[i + 3]);
            } else {
              _curveTo(0, s[i], s[i + 1], s[i + 2], s[i + 3], extra);
            }
            i += last ? 5 : 4;
            horizontal = !horizontal;
          }
          s.clear();
        case 10: // callsubr
          final local = _local;
          if (local == null || s.isEmpty) throw const FormatException('CFF: callsubr sem Subrs');
          final i = s.removeLast().toInt() + _subrBias(local.count);
          run(local.start(i), local.stop(i), depth + 1);
        case 29: // callgsubr
          if (s.isEmpty) throw const FormatException('CFF: callgsubr sem argumento');
          final i = s.removeLast().toInt() + _subrBias(_global.count);
          run(_global.start(i), _global.stop(i), depth + 1);
        case 11: // return
          return;
        case 14: // endchar
          _width(s.length == 1 || s.length == 5);
          s.clear();
          _done = true;
        case 12:
          final b1 = _data.getUint8(p);
          p++;
          _escape(b1);
        default:
          s.clear();
      }
    }
  }

  void _escape(int op) {
    final s = _stack;
    switch (op) {
      case 35: // flex
        _curveTo(s[0], s[1], s[2], s[3], s[4], s[5]);
        _curveTo(s[6], s[7], s[8], s[9], s[10], s[11]);
      case 34: // hflex
        _curveTo(s[0], 0, s[1], s[2], s[3], 0);
        _curveTo(s[4], 0, s[5], -s[2], s[6], 0);
      case 36: // hflex1
        _curveTo(s[0], s[1], s[2], s[3], s[4], 0);
        _curveTo(s[5], 0, s[6], s[7], s[8], -(s[1] + s[3] + s[7]));
      case 37: // flex1
        final dx = s[0] + s[2] + s[4] + s[6] + s[8];
        final dy = s[1] + s[3] + s[5] + s[7] + s[9];
        final horizontal = dx.abs() > dy.abs();
        _curveTo(s[0], s[1], s[2], s[3], s[4], s[5]);
        _curveTo(s[6], s[7], s[8], s[9], horizontal ? s[10] : -dx, horizontal ? -dy : s[10]);
      case 9: // abs
        s.add(s.removeLast().abs());
        return;
      case 10: // add
        final b = s.removeLast();
        s.add(s.removeLast() + b);
        return;
      case 11: // sub
        final b = s.removeLast();
        s.add(s.removeLast() - b);
        return;
      case 12: // div
        final b = s.removeLast();
        s.add(s.removeLast() / b);
        return;
      case 14: // neg
        s.add(-s.removeLast());
        return;
      case 18: // drop
        s.removeLast();
        return;
      case 24: // mul
        final b = s.removeLast();
        s.add(s.removeLast() * b);
        return;
      case 26: // sqrt
        s.add(math.sqrt(s.removeLast()));
        return;
      case 27: // dup
        s.add(s.last);
        return;
      case 28: // exch
        final b = s.removeLast();
        final a = s.removeLast();
        s
          ..add(b)
          ..add(a);
        return;
      default:
        throw FormatException('CFF: operador 12 $op não suportado');
    }
    s.clear();
  }
}
