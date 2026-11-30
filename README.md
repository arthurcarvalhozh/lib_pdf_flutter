# lib_pdf

> **O que é:** lib de PDF para Flutter: o relatório é escrito com widgets comuns do Flutter, e a lib desenha esses widgets direto em PDF, em vetor e com texto real
> **Para que serve:** substituir o `package:pdf` na geração dos relatórios do diagnox e do valvulas. O visualizador dos apps (`PdfPreview` do `printing`) continua o mesmo
> **Quando consultar:** para usar a lib, rodar os testes ou medir o desempenho
> **Status:** em desenvolvimento, ainda não usada nos apps. Andamento por etapa na seção 7.1 do [plano](docs/plano-de-desenvolvimento.md).

## Uso

```dart
import 'package:lib_pdf/lib_pdf.dart';

final bytes = await PdfDocument(
  context: context, // tema, textos traduzidos e idioma da tela
  title: 'Relatório',
  creator: 'diagnox 3.7.3',
  pages: [
    MultiPage(
      footer: (page) => Text('Página ${page.number} de ${page.total}'),
      children: [
        const Text('Relatório do sensor de NOx', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
        Table(
          border: TableBorder.all(),
          children: [
            const TableRow(children: [RepeatOnEachPage(child: Text('Parâmetro'))]), // repete em cada página
            ...
          ],
        ),
        GraphCard( // gráfico da lib; fl_chart, CustomPaint e o que a tela já usa também funcionam
          title: 'NOx',
          value: '348,6',
          unit: 'ppm',
          child: LineGraph(series: [LineSeries(nox)], axis: const GraphAxis(min: 0, max: 3000, interval: 500)),
        ),
      ],
    ),
  ],
).build();
```

- Os `children` são widgets do Flutter: `Text`, `Table`, `Row`, `Container`, `ClipRRect`, `Opacity`, `CustomPaint`, gráficos do `fl_chart`, `QrImageView`... [O que cada um vira no PDF](docs/widgets-suportados.md).
- Com `context`, o documento usa o tema e os textos da tela; `theme` troca o tema (um app escuro precisa de um claro) e `builder` envolve o conteúdo no que mais ele procure na árvore (`BlocProvider`, `Provider`).
- O que na tela é rolável (`ListView`, `GridView`, `SingleChildScrollView`) fica da altura do conteúdo e quebra pelas páginas.
- A lib quebra a página entre linhas de texto e de tabela, nunca no meio delas, e evita deixar uma linha de parágrafo sozinha ou um título longe do que ele apresenta (`keepTitles: false` desliga). O que não cabe numa página quebra em vez de dar erro; só um desenho ou uma imagem maior que a página é cortado, com aviso.
- `KeepTogether` mantém um bloco na mesma página, `KeepWithNext` o mantém com o seguinte, `PageBreak` começa outra página e `RepeatOnEachPage` repete o cabeçalho de uma tabela ou seção enquanto ela continuar. `header` e `footer` recebem o número da página e o total. `SinglePage` é uma página avulsa (uma capa).
- As fontes declaradas no `pubspec.yaml` do app são achadas sozinhas, pelo nome da família. `fonts: [PdfFont(...)]` é só para o que o app não declara (aceita TrueType, OpenType CFF e `.ttc`; `PdfFont.file` lê uma fonte do sistema). A fonte do PDF tem de ser a mesma que o Flutter usou para medir: se não for, a lib avisa.
- O texto sai como texto real, copiável, com as quebras de linha, o alinhamento e o espaçamento da tela, e as fontes vão em subset (só os glifos usados). Peso, itálico e negrito sintéticos, sublinhado e afins, fundo, sombra, reticências, `WidgetSpan` e `Icon` (em vetor) funcionam. Caractere que a família não tem sai na `fontFamilyFallback` ou em outra fonte registrada que o tenha.
- Os metadados (`title`, `author`, `subject`, `keywords`, `creator`, `creationDate`) aparecem nas propriedades do arquivo. `PdfPageFormat` tem A3, A4, A5, Carta e Legal, `.landscape`, `.portrait` e `PdfPageFormat.millimeters(largura, altura)`; cada `MultiPage` pode ter o seu.
- Com a mesma `creationDate`, o mesmo documento gera sempre os mesmos bytes.
- Gradientes lineares e radiais, opacidade (como grupo, igual à camada do Flutter), modos de mistura, recortes e transformações saem em vetor. Gradiente que termina transparente também. Sombras, desfoques, filtros de cor e gradientes de varredura saem como imagem só naquele trecho.
- Imagens (`Image`, `DecorationImage`), SVG (`SvgPicture`) e QR (`QrImageView`) entram como na tela: a lib espera carregarem antes de pintar, e também os `FutureBuilder`, por até `loadTimeout`. JPEG vai para o arquivo sem recomprimir. SVG e QR saem em vetor. A lib não depende do `flutter_svg`: reconhece o widget dele, na versão que o app usar.
- `LineGraph` e `GraphCard` são o gráfico de linha da lib, o mesmo na tela e no PDF: curvas exatas, números como texto, até dois eixos, legenda, área, tracejado e o último ponto marcado. Séries de milhares de pontos vão inteiras até a resolução da impressora (600 pontos por polegada), sem perder picos. `GraphCardStyle.grayscale` (padrão) tem as cores do relatório impresso em preto e branco; `fromTheme` usa as do app. `LineSeries` informa mínimo, máximo, média e último valor.
- `buildWithReport()` devolve, além dos bytes, os tempos e os avisos: o que não saiu em vetor ou não saiu fiel ao Flutter, como uma sombra rasterizada. Em modo debug, `build()` escreve esses avisos no console.

### No visualizador dos apps

`build()` devolve os bytes do PDF, que é o que o `PdfPreview` do `printing`, o botão de baixar e o de compartilhar já usam. No serviço de PDF do app só muda quem produz os bytes:

```dart
Future<File> generatePdf(BuildContext context, Relatorio relatorio) async {
  final bytes = await PdfDocument(context: context, pages: [...]).build();
  final dir = await getTemporaryDirectory();
  return File('${dir.path}/relatorio.pdf').writeAsBytes(bytes);
}
```

Num arquivo que ainda importe `package:pdf/pdf.dart`, três nomes se repetem (`PdfDocument`, `PdfFont` e `PdfPageFormat`): dê um prefixo a um dos imports (`import 'package:lib_pdf/lib_pdf.dart' as lp;`). Com `package:pdf/widgets.dart as pw` e com o `printing` não há repetição.

O que ainda falta (a configuração da fonte chinesa nos apps) está nas etapas do plano.

## Desenvolvimento

O Flutter está fixado em 3.47.1 (`.fvmrc`), a mesma versão do diagnox e do valvulas.

```
fvm flutter test                    # testes do pacote; PDFs em build/pdfs/ e build/visual/
python3 tool/visual_diff.py         # compara build/visual/ com a pintura do Flutter (precisa de pdftoppm ou gs e do Pillow)
cd example && fvm flutter test      # gera example/build/exemplo/relatorio_exemplo.pdf
tool/aot_check.sh                   # gera um PDF com a lib compilada em AOT, sem abrir janela (Linux)
tool/android_check.sh               # desenha os PDFs dos testes num aparelho Android, como o PdfPreview, e compara
benchmark/run_android.sh            # mede num aparelho Android conectado (instala e desinstala o app de exemplo)
```

`test/flutter_contract_test.dart` trava os pontos em que a lib depende de detalhes internos do Flutter. Se ele falhar depois de atualizar o Flutter, a lib precisa de ajuste antes de a versão nova ir para os apps.

| Pasta | Conteúdo |
|---|---|
| `lib/` | O pacote. API pública em `lib/lib_pdf.dart` |
| `example/` | App de exemplo com um relatório no molde do relatório de NOx, também usado para medir |
| `benchmark/` | Script de medida em aparelho |
| `tool/` | Comparação visual dos PDFs com a pintura do Flutter (`visual_diff.py`), no Android (`android_check.sh`), subset de fontes (`subset_font.dart`) e imagens (`make_image_fixtures.py`) para os testes |
| `docs/` | [Widgets suportados](docs/widgets-suportados.md), [plano](docs/plano-de-desenvolvimento.md), [resultado da prova de conceito](docs/prova-de-conceito.md) e [linha de base](docs/linha-de-base.md) |
| `poc/` | Prova de conceito da etapa 1, mantida só como referência |
