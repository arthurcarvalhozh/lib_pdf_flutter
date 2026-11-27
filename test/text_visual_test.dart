// Comparação visual do texto (etapa 5), no mesmo esquema do
// canvas_visual_test.dart: o Flutter pinta o PNG, a lib o PDF, e o
// `tool/visual_diff.py` compara. Aqui também se confere que o texto do PDF
// pode ser copiado: o `pdftotext` (Poppler), quando instalado, tem que
// devolver as mesmas palavras.
//
//   flutter test test/text_visual_test.dart && python3 tool/visual_diff.py
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lib_pdf/lib_pdf.dart';

import 'support/test_fonts.dart';
import 'support/visual.dart';

void main() {
  late List<PdfFont> fonts;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    fonts = [...await loadTestFonts(), await loadChineseTestFont(), await loadMaterialIcons()];
  });

  final cases = <String, (Size, Widget Function(), List<String>)>{
    'texto_estilos': (const Size(320, 300), _styles, ['Regular 400 Ação válvula', 'Itálico sintético', 'amarelo']),
    'texto_decoracoes': (const Size(320, 230), _decorations, ['Sublinhado', 'Tachado', 'Ondulado']),
    'texto_layout': (
      const Size(320, 330),
      _layout,
      ['O sensor de NOx mede', 'Centro', 'Direita', 'Ícone', 'dentro do texto'],
    ),
    'texto_chines': (const Size(320, 200), _chinese, ['报告详情', '车辆数据', 'Scania R450', '测试负责人']),
    'texto_icones': (const Size(320, 110), _icons, ['Aprovado', 'Atenção']),
  };

  for (final MapEntry(key: name, value: (size, build, words)) in cases.entries) {
    testWidgets('caso visual: $name', (tester) async {
      final result = await runVisualCase(tester, name: name, size: size, build: build, fonts: fonts);
      // Todo o texto sai como texto, com fonte embutida.
      expect(result.rasterizedTextCount, 0, reason: '${result.warnings}');
      final copied = _pdftotext('build/visual/$name.pdf');
      if (copied == null) return;
      for (final w in words) {
        expect(copied, contains(w), reason: 'texto copiado do PDF:\n$copied');
      }
    });
  }
}

/// O texto que um leitor copiaria do PDF, com os espaços normalizados; null
/// sem o Poppler instalado.
String? _pdftotext(String path) {
  try {
    final r = Process.runSync('pdftotext', ['-enc', 'UTF-8', path, '-']);
    if (r.exitCode != 0) return null;
    return (r.stdout as String).replaceAll(RegExp(r'\s+'), ' ');
  } on ProcessException {
    return null;
  }
}

// ------------------------------------------------------------------ casos

const _blue = Color(0xFF1565C0);

Widget _styles() => Padding(
  padding: const EdgeInsets.all(8),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('Regular 400 Ação válvula', style: TextStyle(fontSize: 12)),
      const Text('SemiBold 600 Ação válvula', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      const Text('Bold 700 Ação válvula', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      const Text('Black 900 (negrito sintético)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900)),
      const Text('Medium 500 (cai na Regular)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
      const Text('Itálico sintético', style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
      const Text(
        'Negrito itálico',
        style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, fontWeight: FontWeight.w700),
      ),
      const Text('Espaçado entre letras', style: TextStyle(fontSize: 11, letterSpacing: 2)),
      const Text('Espaço entre as palavras', style: TextStyle(fontSize: 11, wordSpacing: 8)),
      const Text('Vermelho translúcido', style: TextStyle(fontSize: 14, color: Color(0x99D32F2F))),
      Text.rich(
        TextSpan(
          style: const TextStyle(fontSize: 12),
          children: [
            const TextSpan(text: 'Pequeno ', style: TextStyle(fontSize: 8)),
            const TextSpan(
              text: 'Grande',
              style: TextStyle(fontSize: 20, color: _blue, fontWeight: FontWeight.w700),
            ),
            const TextSpan(text: ' médio '),
            TextSpan(
              text: 'fundo amarelo',
              style: TextStyle(backgroundColor: Colors.yellow.shade300),
            ),
          ],
        ),
      ),
      const Text(
        'Sombra sem desfoque',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: Color(0xFF2E7D32),
          shadows: [Shadow(color: Color(0xFFBDBDBD), offset: Offset(1.5, 1.5))],
        ),
      ),
      const Text('Tamanho 28', style: TextStyle(fontSize: 28, height: 1.1)),
    ],
  ),
);

Widget _decorations() {
  TextStyle d(TextDecoration decoration, [TextDecorationStyle style = TextDecorationStyle.solid]) =>
      TextStyle(fontSize: 12, decoration: decoration, decorationStyle: style);
  return Padding(
    padding: const EdgeInsets.all(8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text('Sublinhado com descendentes: jpgq', style: d(TextDecoration.underline)),
        Text('Sobrelinha', style: d(TextDecoration.overline)),
        Text('Tachado', style: d(TextDecoration.lineThrough)),
        Text(
          'Sublinhado e tachado juntos',
          style: d(TextDecoration.combine([TextDecoration.underline, TextDecoration.lineThrough])),
        ),
        Text('Duplo', style: d(TextDecoration.underline, TextDecorationStyle.double)),
        Text('Pontilhado', style: d(TextDecoration.underline, TextDecorationStyle.dotted)),
        Text('Tracejado', style: d(TextDecoration.underline, TextDecorationStyle.dashed)),
        Text('Ondulado', style: d(TextDecoration.underline, TextDecorationStyle.wavy)),
        const Text(
          'Cor e espessura próprias',
          style: TextStyle(
            fontSize: 12,
            decoration: TextDecoration.underline,
            decorationColor: Color(0xFFD32F2F),
            decorationThickness: 2.5,
          ),
        ),
        const Text.rich(
          TextSpan(
            style: TextStyle(fontSize: 12),
            children: [
              TextSpan(text: 'Só '),
              TextSpan(
                text: 'esta parte',
                style: TextStyle(decoration: TextDecoration.underline, fontWeight: FontWeight.w700),
              ),
              TextSpan(text: ' sublinhada'),
            ],
          ),
        ),
        const Text(
          'Grande sublinhado',
          style: TextStyle(fontSize: 22, decoration: TextDecoration.underline, color: _blue),
        ),
      ],
    ),
  );
}

const _long =
    'O sensor de NOx mede a concentração de óxidos de nitrogênio no escapamento. '
    'Quando o valor passa do limite, o sistema reduz a potência do motor até a correção.';

Widget _layout() => Padding(
  padding: const EdgeInsets.all(8),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(width: 145, child: Text(_long, textAlign: TextAlign.justify)),
          const SizedBox(width: 10),
          Expanded(child: Text(_long, style: const TextStyle(fontSize: 9, height: 1.6))),
        ],
      ),
      Container(
        color: const Color(0xFFE3F2FD),
        width: double.infinity,
        child: const Text('Centro', textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
      ),
      Container(
        color: const Color(0xFFE3F2FD),
        width: double.infinity,
        child: const Text('Direita', textAlign: TextAlign.right, style: TextStyle(fontSize: 12)),
      ),
      const SizedBox(width: 200, child: Text(_long, maxLines: 2, overflow: TextOverflow.ellipsis)),
      const SizedBox(
        width: 200,
        child: Text(_long, softWrap: false, overflow: TextOverflow.clip, style: TextStyle(fontSize: 11)),
      ),
      const Text('Escala de texto 1,3', textScaler: TextScaler.linear(1.3)),
      Text.rich(
        TextSpan(
          style: const TextStyle(fontSize: 11),
          children: [
            const TextSpan(text: 'Ícone '),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                width: 14,
                height: 14,
                decoration: const BoxDecoration(color: Color(0xFF43A047), shape: BoxShape.circle),
              ),
            ),
            const TextSpan(text: ' dentro do texto e '),
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                color: const Color(0xFFFFE082),
                child: const Text('um selo', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700)),
              ),
            ),
            const TextSpan(text: ' na mesma linha.'),
          ],
        ),
      ),
    ],
  ),
);

const _zh = TextStyle(fontFamily: 'Montserrat', fontFamilyFallback: ['DroidSansFallback']);

Widget _chinese() => Padding(
  padding: const EdgeInsets.all(8),
  child: DefaultTextStyle.merge(
    style: _zh,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        const Text('报告详情', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const Text('车辆数据: Scania R450 — 2024', style: TextStyle(fontSize: 12)),
        const Text('测试负责人: Ana Souza', style: TextStyle(fontSize: 12)),
        Table(
          border: TableBorder.all(color: const Color(0xFF9E9E9E), width: 0.5),
          columnWidths: const {0: FixedColumnWidth(90)},
          children: [
            for (final (label, value) in [('日期/时间', '27/11/2026 10:30'), ('操作员', 'Carlos'), ('公司', '常规信息')])
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(3),
                    child: Text(label, style: const TextStyle(fontSize: 10)),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(3),
                    child: Text(value, style: const TextStyle(fontSize: 10)),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(width: 150, child: Text('检测到可能的催化器堵塞，扫描以访问在线报告。', style: TextStyle(fontSize: 11))),
      ],
    ),
  ),
);

Widget _icons() => Padding(
  padding: const EdgeInsets.all(8),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      const Row(
        spacing: 8,
        children: [
          Icon(Icons.check_circle, color: Color(0xFF2E7D32), size: 32),
          Icon(Icons.warning_amber, color: Color(0xFFF9A825), size: 32),
          Icon(Icons.speed, color: _blue, size: 24),
          Icon(Icons.thermostat, size: 18),
          Icon(Icons.local_gas_station, color: Color(0xFFD32F2F), size: 40),
          Icon(Icons.qr_code_2, size: 40),
        ],
      ),
      Text.rich(
        TextSpan(
          style: const TextStyle(fontSize: 12),
          children: [
            const WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(Icons.check, size: 14, color: Color(0xFF2E7D32)),
            ),
            const TextSpan(text: ' Aprovado   '),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(Icons.error_outline, size: 14, color: Colors.red.shade700),
            ),
            const TextSpan(text: ' Atenção'),
          ],
        ),
      ),
    ],
  ),
);
