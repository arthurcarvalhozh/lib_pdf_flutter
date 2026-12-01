# Plano de desenvolvimento: lib de PDF própria para o diagnox e o ACTUALL (valvulas)

> **O que é:** a análise de como o `package:pdf` (com o `package:printing`) é usado hoje nos dois apps e o plano, dividido em etapas, para escrever uma lib de PDF nossa que o substitua
> **Para que serve:** alinhar a abordagem, a ordem de trabalho e as decisões em aberto antes de escrever código, e acompanhar o andamento etapa por etapa
> **Quando consultar:** antes de começar cada etapa (seção 7), e sempre que uma pergunta da seção 11 for respondida
> **Status:** 01/12/2026. Análise feita (seção 2); pilares definidos pelo usuário (seção 3); abordagem B confirmada pelo usuário (seção 4.2); etapa 1 concluída com a decisão de seguir com B ([prova-de-conceito.md](prova-de-conceito.md)); etapas 2 a 9 concluídas; a 10 está conferida no tablet, fora a troca dentro dos apps; a 11 começou pelo NOx e a 12 pelo EBS, os dois aprovados em teste (tabela da seção 7.1). Por decisão do usuário em 01/12/2026, a migração dos relatórios que faltam fica para depois, sem data. Fonte para chinês: Noto Sans SC dentro de cada app (pergunta 5 da seção 11). Plataforma: só Android (pergunta 6).

## 1. Contexto

Os dois apps geram o relatório de teste em PDF com o `package:pdf` e mostram, salvam e compartilham o arquivo com o `package:printing` e o `share_plus`. A lib nova se apoia em três pilares (seção 3):

1. **Personalização.** Muitos widgets do Flutter não existem na lib atual, e o time contorna a lib para chegar ao layout que quer.
2. **Sintaxe.** Escrever o PDF deve ser igual a escrever uma tela em Flutter, sem precisar aprender uma API nova.
3. **Gráficos.** Hoje o gráfico do teste é capturado da tela como PNG e colado no PDF: é uma prática ruim e deixa a geração lenta. O gráfico deve ser desenhado direto no PDF, em vetor.

**O visualizador de PDF fica como está hoje** (decisão do usuário em 27/11/2026). Os apps continuam mostrando o PDF no `PdfPreview` do `printing`, no mesmo `Dialog`, com os mesmos botões de baixar e compartilhar. A lib troca só a geração dos bytes; o operador não vê diferença no visualizador.

## 2. Como a lib atual é usada hoje

### 2.1 Inventário

| App | Arquivo | Linhas | O que faz |
|---|---|---|---|
| diagnox | `lib/src/core/services/pdf/relatorio_pdf_service_nox.dart` | 840 | Relatório do sensor de NOx |
| diagnox | `lib/src/core/services/pdf/relatorio_pdf_service_eficiencia.dart` | 1100 | Relatório de eficiência do catalisador (SCR) |
| diagnox | `lib/src/core/services/pdf/relatorio_pdf_service_bomba_arla.dart` | 1001 | Relatório da bomba de ARLA |
| diagnox | `lib/src/core/services/pdf/relatorio_pdf_service_testes_especiais.dart` | 997 | Relatório dos testes por rotinas (inclui temperatura) |
| diagnox | `lib/src/core/services/pdf/pdf_viewer_service.dart` | 342 | Escolhe o serviço, gera, mostra o `PdfPreview`, salva e compartilha |
| valvulas | `lib/src/features/app/relatorios/services/pdf/relatorio_pdf_service_generico.dart` | 1158 | Relatório único (EBS/ECA), com fallback de gráfico nativo |
| valvulas | `lib/src/features/app/relatorios/services/pdf/sections/relatorio_graph_pdf_section.dart` | 89 | Seção "Gráficos" montada com as capturas |
| valvulas | `lib/src/features/app/relatorios/services/pdf/relatorio_pdf_viewer_service.dart` | 551 | Gera, mostra o `PdfPreview`, salva e compartilha, com diagnóstico de erro |
| valvulas | `lib/src/features/app/relatorios/presentation/ui/pages/relatorio_detail_page.dart` | — | Captura e fatia as imagens dos gráficos (seção 2.4.3) |

Ao todo são cerca de 6.000 linhas nos arquivos de PDF. Dependências envolvidas: `pdf`, `printing`, `share_plus`, `path_provider`, `qr_flutter` (QR do cabeçalho), `fl_chart` (gráficos da tela que viram imagem) e, no valvulas, `image` (para fatiar as capturas).

### 2.2 O fluxo de geração

**diagnox** (botão PDF em `relatorio_floating_buttons_widget.dart:49`):

1. `captureGraphImage()` tira uma foto do `RepaintBoundary` do gráfico com `pixelRatio: 3.0` e gera um PNG (`relatorio_detail_widget.dart:320`).
2. `PdfViewerService.generateAndShowPdf` escolhe o serviço pelo tipo de teste numa cadeia de `if`, com `late final dynamic pdfService` (`pdf_viewer_service.dart:66`), e passa a largura e a altura da tela.
3. O serviço busca a empresa num Cubit, lê o logo do cliente do disco e o logo do diagnox do `rootBundle`, gera o QR como PNG via `QrPainter.toImageData` e monta a árvore de widgets do `package:pdf`.
4. `pdf.save()` grava o arquivo no diretório temporário, e o `PdfPreview` do `printing` o mostra num `Dialog`.

**valvulas** (`_generatePdf` em `relatorio_detail_page.dart`):

1. Para cada card de gráfico: rola a tela até ele, espera dois frames e mais 180 ms, e captura o PNG (seção 2.4.3).
2. Decodifica cada PNG em Dart, reduz para 1.600 px de largura no release, fatia em pedaços e codifica de novo em PNG.
3. `RelatorioPdfServiceGenerico.generatePdf` carrega a Montserrat, o logo e o QR e monta o `MultiPage`. Sem capturas, cai no gráfico nativo do `package:pdf` com um aviso no papel.
4. Salva no temporário e mostra no `PdfPreview`.

### 2.3 Sintaxe de uso

#### 2.3.1 Como o código fica

Uma linha da tabela "Dados da empresa" no diagnox (`relatorio_pdf_service_nox.dart:494`):

```dart
Table(
  border: TableBorder.all(),
  children: [
    TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.all(2),
          child: Text('${textoDoApp('app:relatorios.pdf.address')}: ${empresa?.rua ?? textoDoApp('common:label.none')}', style: const TextStyle(fontSize: 12)),
        ),
        Padding(
          padding: const EdgeInsets.all(2),
          child: Text('${textoDoApp('app:relatorios.pdf.number')}: ${empresa?.numero ?? textoDoApp('common:label.none')}', style: const TextStyle(fontSize: 12)),
        ),
      ],
    ),
  ],
),
```

Cada célula repete `Padding` + `Text` + `TextStyle`, e cada seção repete a mesma faixa de título. Contagem nos quatro serviços do diagnox:

| Padrão | nox | eficiência | bomba ARLA | testes especiais |
|---|---|---|---|---|
| `Padding(` | 52 | 53 | 46 | 29 |
| `TextStyle(fontSize: 12` | 43 | 41 | 39 | 23 |
| `TableBorder.all()` | 12 | 21 | 15 | 12 |
| `PdfColor.fromInt(0xD9E1F3)` (faixa de título) | 4 | 5 | 4 | 3 |
| `'common:label.none'` | 18 | 13 | 15 | 15 |

#### 2.3.2 Problemas encontrados

- **Duplicação entre relatórios.** Cabeçalho (`_buildDescricao`), QR (`_qrCode`), dados da empresa (`_buildEmpresaInfo`), dados do veículo e `_savePdf` estão copiados nos quatro serviços do diagnox, com pequenas diferenças entre as cópias (por exemplo, o tamanho máximo do logo do cliente: 100×80 no NOx, 80×60 na eficiência).
- **"Tabela" feita de várias tabelas.** Uma seção é um `Container` com borda, contendo um `Column` de várias `Table` empilhadas, cada uma com larguras fixas mágicas para parecer alinhada com a de cima (`FixedColumnWidth(249.5)`, `FixedColumnWidth(55.4)` em `relatorio_pdf_service_eficiencia.dart:694` e `:822`). Não há célula que ocupe várias colunas (colspan).
- **Altura de linha estimada por contagem de caracteres.** O valvulas calcula a altura da linha contando caracteres por linha (`_labelColumnCharsPerLine = 22`, `_valueColumnCharsPerLine = 48`) em `_resolveInfoRowHeight` e `_estimateLineCount` (`relatorio_pdf_service_generico.dart:313`). O layout não mede o texto para o código.
- **Armadilha 1: a mesma instância em dois lugares sai em branco.** Um widget do `package:pdf` guarda a própria caixa de layout. Usar a mesma instância em três células fez as duas primeiras saírem vazias no papel, e o teste não pegou porque lia a árvore, não o resultado (comentário em `relatorio_pdf_service_bomba_arla.dart:829`, visto em bancada em 21/10/2026).
- **Armadilha 2: só o primeiro nível quebra página.** No `MultiPage`, só os filhos de primeiro nível que são `SpanningWidget` se dividem entre páginas. Uma `Table` dentro de um `Column` não quebra, e uma carga de 30 etapas lançava `TooManyPagesException`: o cliente ficava sem relatório (`relatorio_pdf_service_bomba_arla.dart:862`). O contorno é devolver listas de widgets e espalhar com `...` no `MultiPage`.
- **Armadilha 3: manter junto é o contrário.** Para impedir que o título fique numa página e o gráfico na outra, o valvulas embrulha a seção em `pw.Inseparable`. Aí a seção não pode passar de uma página, senão o `MultiPage` lança exceção, e por isso a altura dos gráficos é fixa em 240 pt (`relatorio_graph_pdf_section.dart`).
- **Limites defensivos espalhados.** O valvulas tem tetos para não estourar o motor: `_maxPages = 100`, `_maxExecutions = 24`, `_maxParametersPerExecution = 40`, `_maxCellChars = 240`, `_maxNativeGraphPoints = 160` e outros (`relatorio_pdf_service_generico.dart:24`).
- **Nomes que colidem com o Flutter.** O diagnox importa `package:pdf/widgets.dart` sem prefixo, então `Text`, `Table`, `Image` e `Container` são os do PDF e o arquivo não pode usar os do Flutter. O valvulas usa o prefixo `pw.` em tudo. As cores são outra API (`PdfColors.green200` em vez de `Colors.green.shade200`), e o mesmo código mistura cor sem alfa (`0xD9E1F3`) com cor ARGB (`0xFFE2E8F0`).
- **Lógica de dados misturada com layout.** Os serviços leem Cubits (`EmpresaCubit`, `HistoricoCubit`, `SessionCubit`) e calculam mínimo, máximo e média no meio da montagem das tabelas. Isso não é culpa da lib, mas uma lib com componentes de relatório prontos ajudaria a separar as duas coisas.

### 2.4 Como os gráficos chegam ao PDF hoje

#### 2.4.1 diagnox: NOx, eficiência (SCR) e bomba de ARLA — foto da tela

- Na tela, os gráficos são cards do `fl_chart` (`NoxGraphReport`, `CatalisadorGraphReport`, `BombaArlaGraphReport`) com fundo em SVG, título, valor atual e um `LineChart`: linha branca curva (`isCurved: true`, `barWidth: 2`), grade horizontal no intervalo configurado e, no card de tensão e corrente, **um segundo eixo Y** amarelo à direita, com a série secundária reescalada à mão para o eixo principal (`nox_grafico.dart`).
- Todos os tamanhos vêm do `MediaQuery`: o PNG muda de proporção conforme o aparelho.
- No PDF, a imagem entra com proporções diferentes em cada relatório:
  - NOx: `Image(MemoryImage(graphImage))` sem proporção definida (`relatorio_pdf_service_nox.dart:830`);
  - eficiência: `AspectRatio(aspectRatio: screenWidth / screenHeight * 2)` com `BoxFit.fill`, que **estica** a imagem (`relatorio_pdf_service_eficiencia.dart:909`);
  - bomba de ARLA: `AspectRatio(aspectRatio: screenWidth / screenHeight * 6)` com `BoxFit.fill` (`relatorio_pdf_service_bomba_arla.dart:725`).
- **Largura e altura estão trocadas na bomba de ARLA.** O `PdfViewerService` passa `(screenWidth, screenHeight)` (`pdf_viewer_service.dart:76`), mas o construtor de `RelatorioPdfServiceBombaArla` declara `(this.screenHeight, this.screenWidth)` (`relatorio_pdf_service_bomba_arla.dart:60`). O multiplicador `* 6` foi ajustado em cima desse valor trocado. O mesmo acontece com `RelatorioPdfServiceTestesEspeciais`, que porém não usa os dois campos.

#### 2.4.2 diagnox: testes especiais — já nativo, mas na unha

`_buildChartWidget` (`relatorio_pdf_service_testes_especiais.dart:616`) desenha o gráfico com `CustomPaint` e o `PdfGraphics` cru:

- origem do eixo Y **embaixo** (contrário do Flutter), então toda conta de posição é invertida à mão;
- rótulos do eixo Y feitos com um `Column` de cinco `Text` em `mainAxisAlignment.spaceBetween` e `fontSize: 5`, sem relação real com a escala;
- grade, borda, linha, área preenchida e o ponto final desenhados chamada a chamada (`moveTo`, `lineTo`, `strokePath`, `fillPath`);
- casas decimais decididas pela amplitude (`diff < 0.2 ? 2 : diff < 2 ? 1 : 0`);
- cards montados em linhas de três com `Expanded` e espaçadores vazios para completar a linha.

O resultado é vetorial e leve. Isso prova que o caminho nativo funciona; o problema é que não há componente de gráfico, só o canvas.

#### 2.4.3 valvulas — foto da tela, em pedaços

`relatorio_detail_page.dart:289` em diante:

1. Para cada card: `Scrollable.ensureVisible` (220 ms de animação), dois `endOfFrame` e mais 180 ms de espera. **Só as esperas fixas somam pelo menos 400 ms por card**, antes de qualquer captura.
2. `boundary.toImage` com tentativas decrescentes de `pixelRatio` (começa em até 3 no debug e até 1 no release, e desce até 0,45 se a captura falhar).
3. `_splitGraphImage`: decodifica o PNG com o `package:image`, reduz para 1.600 px no release, fatia em pedaços de proporção até 1,12 e codifica cada pedaço de novo em PNG.
4. No PDF, os pedaços entram em pares lado a lado, numa área de altura fixa de 240 pt com `BoxFit.contain` (`relatorio_graph_pdf_section.dart`). O `package:pdf` decodifica cada PNG mais uma vez para embuti-lo.

Quando não há captura, o relatório usa o `pw.Chart` do `package:pdf` (`relatorio_pdf_service_generico.dart:797`): `LineDataSet` azul fixo, cinco marcas por eixo, sem curva, sem área, reduzido a 160 pontos e **sem a série secundária** (`secondaryKey` do `RelatorioGraphConfig` é ignorado). Uma faixa no papel diz que são "gráficos nativos". O papel fica diferente da tela.

#### 2.4.4 Resumo dos problemas dos gráficos

- **Lento:** rolar, esperar, rasterizar, codificar, decodificar, fatiar, codificar de novo e decodificar mais uma vez no `package:pdf`.
- **Depende da tela:** o gráfico precisa estar montado e visível; a proporção muda com o aparelho; há parâmetros trocados ajustados com multiplicadores mágicos.
- **Qualidade:** imagem rasterizada (pixeliza no zoom e na impressão), esticada com `BoxFit.fill` em dois relatórios.
- **Tamanho do arquivo:** PNGs de até 1.600 px por pedaço, contra alguns KB de vetor.
- **Visual inconsistente:** quatro jeitos diferentes de pôr gráfico no papel (foto sem proporção, foto esticada, canvas na unha, `pw.Chart` genérico).

#### 2.4.5 O que o gráfico nativo precisa suportar (tirado das telas de hoje)

- Gráfico de linha com uma ou mais séries, X pelo índice da amostra.
- Linha reta ou curva, espessura e cor por série; área preenchida abaixo da linha; ponto no último valor.
- Eixo Y com `minY`, `maxY` e `interval` configuráveis (hoje vêm de `RelatorioGraphConfig` no valvulas e de `valorMinimoExibicao`/`valorMaximoExibicao` no diagnox), com escala automática quando não configurados.
- **Eixo Y secundário** com escala, intervalo, unidade e cor próprios (tensão × corrente).
- Grade horizontal no intervalo, linhas de eixo, rótulos com casas decimais configuráveis.
- Card em volta: título, valor atual com unidade, média, fundo colorido (no diagnox, o SVG do card).
- Séries longas sem precisar reduzir para 160 pontos (vetor aguenta milhares de pontos; redução, se houver, deve preservar picos).

### 2.5 Outros pontos observados

- **Fontes e idiomas.** O diagnox não carrega fonte no PDF e usa a Helvetica padrão do `package:pdf`. O valvulas carrega a Montserrat Regular e Bold (`_loadPdfTheme`, `relatorio_pdf_service_generico.dart:1076`). Os dois apps têm `zh-CN` entre os idiomas suportados, e nem a Helvetica padrão nem a Montserrat têm glifos chineses, então **o relatório em chinês provavelmente sai com o texto quebrado**. Não gerei um PDF em `zh-CN` para confirmar.
- **QR raster.** Os dois apps geram o QR como PNG de 100 px via `qr_flutter`. Um QR desenhado em vetor sai nítido em qualquer tamanho.
- **Preview, salvar e compartilhar** estão duplicados nos dois `*_viewer_service.dart`, com a mesma lógica de pasta de downloads e nome de arquivo sem repetição.
- **Plataformas.** O valvulas tem as pastas `web/`, `linux/` e `macos/`; o diagnox só `android/` e `ios/`. O PDF só precisa ser gerado no Android (pergunta 6 da seção 11).

### 2.6 O que da tela não pode ser reaproveitado no PDF

Evidência para o pilar de personalização (seção 3.1). Hoje nada do que o time já construiu para as telas entra no PDF como está:

- **Gráficos do `fl_chart`:** viram foto (seção 2.4).
- **SVG** (fundo dos cards de gráfico do diagnox, via `flutter_svg`): só chega ao papel dentro da foto.
- **QR:** a tela usa o widget `QrImageView`; o PDF precisa rasterizar o QR à parte com o `QrPainter`.
- **Componentes e tema do app:** `RelatorioSection`, `AppTextStyles`, `AppTheme.getColor`, `Theme.of(context)` não existem no `package:pdf`. As cores e os estilos são redeclarados à mão em cada serviço.
- **Widgets do Flutter sem equivalente** precisam de contorno: tabela com colspan vira várias tabelas empilhadas, altura de linha é estimada por caracteres, quebra de página exige espalhar listas no primeiro nível (seção 2.3.2).

## 3. Os três pilares

Definidos pelo usuário em 27/11/2026. Cada pilar tem um critério de pronto verificável; as etapas da seção 7 dizem qual pilar cada uma atende.

### 3.1 Personalização

**O problema:** muitos widgets do Flutter não existem no `package:pdf`, e o time contorna a lib para conseguir o layout que quer (seções 2.3.2 e 2.6).

**Pronto quando:**

- os widgets do Flutter usados nas telas de relatório dos dois apps funcionam no PDF sem adaptação (o catálogo é levantado na etapa 8);
- componentes próprios do app (`StatelessWidget`, `StatefulWidget` no estado inicial) e o `Theme` do app funcionam no PDF;
- o que não tiver equivalente vetorial em PDF tem um comportamento definido e documentado (seção 4.4), em vez de quebrar;
- nenhuma das armadilhas da seção 2.3.2 existe: a mesma instância pode aparecer em vários lugares, qualquer bloco quebra página em qualquer profundidade, e um bloco maior que a página quebra em vez de lançar exceção.

### 3.2 Sintaxe

**O problema:** a lib atual tem nomes parecidos com os do Flutter, mas é outra API (`PdfColors`, `pw.`, `TableBorder.all()` sem os mesmos parâmetros), com comportamentos diferentes, e exige muito código repetido.

**Pronto quando:**

- o relatório é escrito com os widgets do próprio Flutter (`import 'package:flutter/material.dart'`), e não com uma cópia de nomes parecidos;
- o que a lib acrescenta é pouco e com cara de Flutter: o documento, a página, cabeçalho e rodapé, quebra de página, manter junto e o registro das fontes;
- quem sabe Flutter escreve um relatório lendo uma página de guia.

### 3.3 Gráficos

**O problema:** o gráfico é capturado da tela como PNG e colado no PDF. É lento, depende da tela estar aberta e do tamanho do aparelho, pixeliza e aumenta o arquivo (seção 2.4).

**Pronto quando:**

- nenhum gráfico chega ao PDF como imagem: linhas, áreas, grade e rótulos são vetor e texto;
- o gráfico é gerado a partir dos dados, sem a tela do relatório estar aberta e sem rolar nada;
- o que as telas de hoje mostram é suportado (seção 2.4.5), incluindo o eixo Y secundário;
- o mesmo widget de gráfico pode ser usado na tela e no PDF;
- a geração do relatório fica mais rápida que a linha de base medida na etapa 0.

## 4. Abordagem

### 4.1 Duas formas de construir a lib

**A. Recriar os widgets com os nomes do Flutter.** É o que o `package:pdf` faz: um motor de layout próprio e uma coleção de widgets que imitam os do Flutter. Mesmo feito com mais cuidado, cada widget precisa ser reescrito, então o catálogo vive atrás do Flutter, e os widgets do app, o `fl_chart`, o `flutter_svg` e o `qr_flutter` continuam de fora. Resolve pouco do pilar 3.1.

**B. Usar os widgets do Flutter de verdade e trocar só o destino do desenho.** O Flutter monta e mede a árvore de widgets fora da tela, como já faz para qualquer tela. Na hora de pintar, em vez de virar pixels, cada comando de desenho (retângulo, caminho, texto, imagem) é traduzido para um comando vetorial do PDF. O layout é o do Flutter, então qualquer widget que pinta pelo canvas funciona.

### 4.2 Decisão

**Abordagem B, confirmada pelo usuário em 27/11/2026**, porque é a única que atende os três pilares de uma vez: a sintaxe é o próprio Flutter, os widgets do app funcionam, e os gráficos são pintados em vetor a partir dos dados, sem foto.

O risco técnico é maior, e por isso a **etapa 1 é uma prova de conceito que decide** se B se sustenta antes de qualquer outra coisa. Saídas possíveis da etapa 1:

- **B se sustenta:** segue o plano como está.
- **B se sustenta, mas o texto pintado dentro de painters de terceiros fica ruim** (seção 4.4): segue B, e os gráficos nativos da etapa 9 passam a ser obrigatórios antes da migração.
- **Desviar a pintura do Flutter não é viável:** volta para a abordagem A, e o plano é refeito a partir da etapa 2.

### 4.3 Como a abordagem B funciona

```
árvore de widgets do relatório (Flutter puro)
  → montagem e layout fora da tela, na largura da página    (Flutter)
  → paginação: escolha dos pontos de quebra seguros          (lib)
  → pintura de cada página num canvas que escreve PDF        (lib)
  → escritor PDF: fontes embutidas, imagens, compressão      (lib)
  → bytes do arquivo
```

A árvore não aparece na tela e não precisa de rolagem: a lib cria a própria árvore de renderização, fornece `MediaQuery`, `Directionality`, `Theme` e `Localizations`, espera as imagens carregarem e pinta.

### 4.4 Desafios conhecidos da abordagem B

| Ponto | O que acontece | Como a lib trata |
|---|---|---|
| Texto de `Text` e `RichText` | O Flutter pinta o texto com um `Paragraph` fechado, que não deixa ler o conteúdo | A lib lê o texto direto do widget de texto já medido, mantém as quebras de linha do Flutter e escreve texto real no PDF (copiável e pesquisável) |
| Texto pintado dentro de um `CustomPainter` | Mesmo `Paragraph` fechado, e aqui não há widget de onde ler o texto (é o caso dos rótulos do `fl_chart`) | Plano B: só aquele trecho de texto é rasterizado em alta resolução. Os gráficos da lib (etapa 9) escrevem texto real |
| Caminhos (`Path`) | O `dart:ui` não expõe os segmentos de um `Path` | Retângulo, retângulo arredondado, oval, círculo, arco e linha saem exatos. `Path` livre sai como polilinha amostrada em passo fino, invisível na impressão. Os gráficos da lib escrevem as curvas exatas |
| Fontes | O Flutter não entrega o arquivo da fonte que usou | O app registra os bytes de cada família usada (os mesmos arquivos do `pubspec.yaml`), com cadeia de fallback para chinês |
| Imagens | O Flutter entrega a imagem já decodificada | A lib espera o carregamento antes de pintar e embute os pixels comprimidos. JPEG vindo de asset ou arquivo entra sem decodificar |
| Opacidade, recorte, transformação, gradiente | Têm equivalente em PDF | Traduzidos para vetor |
| Blur, `BackdropFilter`, `ShaderMask`, alguns modos de mistura | Não têm equivalente em PDF | Só aquela subárvore é rasterizada, com aviso no log |
| Widgets que não fazem sentido no papel | Animação, rolagem, campo de texto, `PlatformView` | Animação sai no estado inicial; conteúdo rolável precisa ser montado sem rolagem (a etapa 8 documenta como); `PlatformView` não é suportado |
| Paginação | O layout do Flutter é uma faixa contínua, sem páginas | A lib monta o conteúdo como uma faixa na largura da página e escolhe pontos de quebra seguros (entre linhas de tabela, entre filhos de `Column`, entre linhas de texto; seção 7.9). Cada página é uma janela sobre essa faixa. Widgets da lib marcam "manter junto", "quebrar aqui" e "repetir este cabeçalho" |
| Motor do Flutter | A geração precisa do Flutter rodando | Gera na isolate da interface, como hoje, cedendo a vez entre páginas para não travar a tela. Testes com `flutter test`. Os dois apps estão no Flutter 3.47.1; a lib fixa essa versão e é retestada a cada atualização |

### 4.5 Fora do escopo (proposta)

Ler ou editar PDFs existentes, formulários preenchíveis, assinatura digital, texto com shaping complexo (árabe, devanágari).

## 5. Como fica o uso

Ilustração da intenção, não implementação: o relatório é uma árvore de widgets do Flutter, e a lib entra só no começo e no fim.

```dart
final bytes = await PdfDocument(
  fonts: fontesDoApp,
  pages: [
    MultiPage(
      header: (page) => CabecalhoDoRelatorio(relatorio),
      footer: (page) => Text('${page.number} de ${page.total}'),
      children: [
        RelatorioSection(title: 'Dados da empresa', child: ...), // widget do próprio app
        Table(...),                                              // Table do Flutter
        KeepTogether(child: CardDoGrafico(...)),
        const PageBreak(),
        LineGraph(...),                                          // gráfico da lib, o mesmo da tela
      ],
    ),
  ],
).build();
```

O que a lib acrescenta ao Flutter:

| Peça | Para que serve |
|---|---|
| `PdfDocument` | Junta páginas, fontes e metadados e gera os bytes |
| `SinglePage` / `MultiPage` | Página única ou conteúdo que flui por várias páginas, com formato e margens. `Page` já é do Flutter (Navigator), daí `SinglePage` |
| `header` e `footer` | Construídos por página, com número da página e total (`PdfPageInfo`) |
| `PageBreak`, `KeepTogether`, `KeepWithNext`, `RepeatOnEachPage` | Controle da paginação |
| registro de fontes | Liga o nome da família no `TextStyle` aos bytes da fonte |
| gráficos | Widgets de gráfico que funcionam na tela e no PDF (seção 6) |

## 6. Gráficos

- **São widgets do Flutter.** O mesmo `LineGraph` aparece na tela do relatório e no PDF. Na tela, pinta como qualquer widget; no PDF, a lib reconhece o gráfico e escreve curvas exatas e texto real. O nome é `LineGraph`, e não `LineChart`, para não colidir com o do `fl_chart`, que os apps ainda importam.
- **API inspirada no `fl_chart`**, que o time já conhece: séries (`LineSeries`), limites e intervalo (`GraphAxis`), eixo secundário, curva, área, ponto final, grade, rótulos e legenda. `GraphCard` é o cartão com aba, título e valor atual.
- **Escopo:** só linha (pergunta 3, respondida em 30/11/2026). Barra e outros tipos não serão feitos.
- **Caminho intermediário:** com a abordagem B, os gráficos de `fl_chart` que já existem também podem ser pintados no PDF fora da tela, com linhas em vetor e só os rótulos rasterizados (seção 4.4). Isso já elimina a captura da tela visível e a rolagem, e pode ser usado na migração enquanto os gráficos da lib não ficam prontos.

## 7. Etapas

Cada etapa termina com testes e com um PDF de exemplo conferido em quatro leitores: Chrome, Acrobat, o visualizador padrão do Android e o `PdfPreview` dos apps. Pilares: **P** personalização, **S** sintaxe, **G** gráficos.

### 7.1 Acompanhamento

| Etapa | Nome | Pilares | Status |
|---|---|---|---|
| 0 | Linha de base | G | concluída em 27/11/2026 com um relatório de cada app ([linha-de-base.md](linha-de-base.md)) |
| 1 | Prova de conceito (decide a abordagem) | P S G | concluída em 27/11/2026: seguir com B ([resultado](prova-de-conceito.md)) |
| 2 | Fundação do pacote | — | concluída em 27/11/2026, com o CI verde no GitHub |
| 3 | Escritor PDF | — | concluída em 27/11/2026; o `qpdf --check` passou no CI. Acrobat e Android pendentes de conferência (seção 7.5) |
| 4 | Canvas PDF | P G | concluída em 27/11/2026: os 7 casos visuais batem com a pintura do Flutter no Poppler, no Ghostscript e no PDFium (seção 7.6) |
| 5 | Texto e fontes | P S | concluída em 27/11/2026: texto real em subset, fallback por caractere, fontes do pubspec, ícones e CJK em CFF; casos de texto batem com o Flutter nos três leitores (seção 7.7). Fonte do chinês: Noto Sans SC dentro do app (pergunta 5) |
| 6 | Imagens, SVG e QR | P | concluída em 30/11/2026: SVG e QR em vetor, JPEG sem decodificar, espera do carregamento; os SVGs e logos dos dois apps batem com o Flutter (seção 7.8). CI verde em `d9282da` |
| 7 | Paginação | P S | concluída em 30/11/2026: quebras em qualquer profundidade, cabeçalho de tabela repetido, cabeçalho e rodapé com número e total; a lista de ARLA de 30 etapas e os 100 parâmetros quebram certo (seção 7.9). CI verde em `8fef0d6` |
| 8 | Cobertura de widgets | P S | concluída em 30/11/2026, CI verde: 167 linhas na tabela, uma por teste ([widgets-suportados.md](widgets-suportados.md)), nenhuma "não suportado"; tema, textos e idioma da tela dentro do PDF (seção 7.10) |
| 9 | Gráficos nativos | G | concluída em 30/11/2026, com o visual aprovado pelo usuário no mesmo dia (seção 7.11) |
| 10 | Ligação com o visualizador atual | S | conferida em 30/11/2026 numa cópia dos visualizadores; a troca nos serviços dos apps fica para as etapas 11 e 12 (seção 7.12) |
| 11 | Migração do diagnox | P S G | em andamento: NOx testado no app pelo usuário em 30/11/2026 ("ficou bom"); as alterações de teste foram descartadas por ele, e nada foi commitado no diagnox. Adiada pelo usuário em 01/12/2026 (seção 7.13) |
| 12 | Migração do valvulas | P S G | em andamento: EBS testado e aprovado pelo usuário no tablet em 30/11/2026, fora a cor, numa branch do valvulas já apagada, sem commit; falta a migração para valer. Adiada pelo usuário em 01/12/2026 (seção 7.14) |
| 13 | Retirada do `pdf` e guia de uso | S | não iniciada |

### 7.2 Etapa 0: linha de base

**Objetivo:** ter os números de hoje para comparar depois.

- [x] Escolher o aparelho de referência (pergunta 9 da seção 11): o tablet SM-X133 ligado ao equipamento.
- [x] Medir nos dois apps o tempo do toque no botão até o preview aberto, separado em captura dos gráficos, montagem, `save()` e escrita do arquivo: bomba de ARLA (diagnox) e EBS automático (valvulas).
- [x] Registrar o tamanho do arquivo de cada relatório medido.
- [x] Guardar um PDF de referência de cada relatório medido (`benchmark/results/`, fora do git).
- [x] Registrar tudo em `docs/linha-de-base.md`.

**Pronto quando:** existe um número de tempo e de tamanho para um relatório de cada app. Os outros tipos (NOx, eficiência e testes especiais do diagnox, ECA do valvulas) ficaram de fora por decisão do usuário em 27/11/2026 e são medidos quando forem migrados (etapas 11 e 12).

### 7.3 Etapa 1: prova de conceito

**Objetivo:** provar ou descartar a abordagem B (seção 4.2) com o mínimo de código. O código da prova fica em `poc/`, separado do pacote, e é descartável: a etapa 2 cria o pacote de verdade e aproveita o que funcionou.

- [x] Montar fora da tela uma árvore com `Container`, `Row`, `Column`, `Padding`, `Text`, `Table` e um `CustomPaint`, dentro de um app Flutter de exemplo.
- [x] Desviar a pintura para um canvas que escreve um PDF de uma página com retângulos, linhas e caminhos em vetor.
- [x] Escrever o texto de um `Text` como texto real, com a Montserrat embutida, e confirmar que dá para copiar e pesquisar.
- [x] Pintar um gráfico do `fl_chart` que já existe (o card de NOx do diagnox) e ver como saem as linhas e os rótulos.
- [x] Medir o tempo da prova contra a captura de hoje.
- [x] Escrever o resultado em `docs/prova-de-conceito.md`, com a decisão.

**Pronto quando:** a decisão está registrada: seguir com B, seguir com B tornando a etapa 9 obrigatória antes da migração, ou voltar para a abordagem A.

### 7.4 Etapa 2: fundação do pacote

**Objetivo:** o pacote existe, compila e roda testes no CI.

- [x] `pubspec.yaml`, `analysis_options.yaml`, estrutura de pastas (seção 8).
- [x] App Flutter de exemplo em `example/`.
- [x] CI com `flutter analyze` e `flutter test` (`.github/workflows/ci.yml`): verde no GitHub em 27/11/2026, nos commits `dd47c95` e `7a8a1ce`.
- [x] Harness de benchmark que gera um relatório de exemplo e mede tempo e tamanho (`benchmark/run_android.sh`: no SM-X133, 572 a 596 ms com a lib contra 2.305 a 2.328 ms com o método atual).
- [x] Desmontagem segura da árvore fora da tela, inclusive quando o sistema avisa troca de fontes durante a geração (visto na prova de conceito).
- [x] Testes que travam os pontos em que a lib depende de detalhes internos do Flutter (como `updateCompositedLayer` no `Opacity`), para a atualização do Flutter quebrar o teste e não o relatório.

**Pronto quando:** o CI passa e o benchmark roda com o app de exemplo.

### 7.5 Etapa 3: escritor PDF

**Objetivo:** gerar um arquivo PDF válido a partir de objetos.

- [x] Documento, páginas, tabela xref, trailer com `/ID`, metadados (título, autor, assunto, palavras-chave, criador, datas de criação e modificação com fuso).
- [x] Streams de conteúdo comprimidos (Flate).
- [x] Formatos de página (A3, A4, A5, Carta, Legal e em milímetros), retrato e paisagem, um por `MultiPage`.
- [x] Nomes PDF escapados (`#xx`), strings em UTF-16BE quando não são ASCII, arquivo igual byte a byte para o mesmo documento e a mesma data.
- [x] Validador nos testes (`test/support/pdf_validator.dart`): todo PDF gerado por teste é conferido (xref, `/Length`, streams, referências, árvore de páginas, `q`/`Q` e `BT`/`ET`) e salvo em `build/pdfs/`.
- [x] `qpdf --check` no CI sobre todos os PDFs gerados pelos testes.

**Pronto quando:** um PDF gerado por teste abre nos três leitores e passa num validador de PDF.

**Conferido em 27/11/2026:** os 14 PDFs dos testes passam no validador dos testes, no Ghostscript em modo estrito (`-dPDFSTOPONERROR`) e no Poppler (`pdfinfo`, `pdftotext`, `pdftoppm`) sem nenhum aviso. O relatório de exemplo abre certo no leitor do Chrome (PDFium, o mesmo motor do `PdfRenderer` do Android, que o `PdfPreview` usa). O `qpdf --check` passou no CI (commit `7a8a1ce`). Falta abrir no Acrobat, que não roda nesta máquina, e no visualizador do Android, o que fica para a etapa 10, junto com o `PdfPreview`.

### 7.6 Etapa 4: canvas PDF

**Objetivo:** todo comando de desenho do canvas do Flutter tem tradução, vetorial ou rasterizada.

- [x] Retângulo, retângulo arredondado, retângulo duplo, oval, círculo, arco, linha, pontos, `RSuperellipse` (pelo caminho exato do Flutter).
- [x] `Path` livre por amostragem (o `Path` do 3.47 ainda não expõe os segmentos); tipo de preenchimento (par-ímpar e não-zero).
- [x] Cor, espessura, ponta e junção de linha. O `Paint` do Flutter não tem tracejado: tracejados (como os do `fl_chart`) já chegam como caminhos.
- [x] Opacidade como **grupo de transparência** (Form XObject): o conteúdo é composto antes do alfa, como na camada do Flutter. Com alfa objeto a objeto, o fundo aparecia através do texto.
- [x] Modos de mistura separáveis (`multiply`, `screen`, `overlay`... 15 modos) viram `/BM`. Os de Porter-Duff (`xor`, `dstIn`...) não existem em PDF: viram `srcOver`, com aviso.
- [x] Gradiente linear e radial (com foco, paradas, troca seca de cor e `GradientTransform`) em vetor, como shading do PDF.
- [x] Gradientes lidos no render object (`RenderDecoratedBox` com `BoxDecoration` ou `ShapeDecoration`), porque o shader do `dart:ui` é opaco.
- [x] Transformação, recorte (inclusive por diferença), `save`/`restore`/`saveLayer`, e `getLocalClipBounds` que acompanha recorte e transformação.
- [x] Camadas do Flutter: opacidade, recorte e transformação viram operadores; filtro de cor (`ColorFiltered`), máscara de shader (`ShaderMask`) e filtro de imagem (`ImageFiltered`) rasterizam só a subárvore, pelo próprio Flutter.
- [x] Sombra de elevação (`drawShadow`, de `Card`, `Material` e `PhysicalModel`) e desfoque (`BoxShadow`) rasterizados só em volta da forma.
- [x] O que não tem equivalente sai como imagem só naquele trecho, com aviso: gradiente de varredura, ~~cores com opacidades diferentes~~ (em vetor desde a etapa 6), shader pintado por painter (a borda continua vetorial, recortando a imagem), traço com shader, imagem com filtro de cor.
- [x] Imagens: `drawImage`, `drawImageRect`, `drawImageNine` (nove partes), `drawAtlas`, opacidade da tinta e suavização conforme o `filterQuality`.
- [x] Correção: o `RenderImage` descarta a imagem dele quando a árvore é desmontada, antes de a lib ler os pixels. Um `Image.asset` (como o logo dos relatórios) quebraria a geração; a lib agora guarda um clone do handle.

Sem tradução, com aviso: `drawVertices`, `drawPicture` (rasterizado desde a etapa 6), `BackdropFilter` (precisa do que está atrás) e `saveLayer` com filtro.

**Pronto quando:** um teste que pinta cada comando gera um PDF que, conferido nos três leitores, bate com a mesma pintura na tela.

**Conferido em 27/11/2026:** `test/canvas_visual_test.dart` pinta sete casos (formas, transformações e recortes, opacidade e mistura, gradientes, sombras, imagens e camadas) pelo Flutter (PNG) e pela lib (PDF). O `tool/visual_diff.py` rasteriza cada PDF com o Poppler e o Ghostscript e conta os pixels diferentes, perdoando a suavização de borda: no máximo 0,043 % por caso. Antes de corrigir, o mesmo script acusou a suavização indevida das imagens (2,6 %) e a fonte errada dentro de `Card` (5,7 %), então ele pega erro de verdade. No Chrome (PDFium, o motor do `PdfPreview` no Android) os casos saem iguais a olho. O CI roda a comparação a cada push e passou no commit `be78bdd` (a primeira execução, no `75402c8`, parou antes de comparar: o Python 3.14 do runner recusou um `%` solto no texto de ajuda do script). Os 39 PDFs dos testes passam no Ghostscript estrito e no Poppler sem aviso.

### 7.7 Etapa 5: texto e fontes

**Objetivo:** texto real no PDF, com as fontes do app.

- [x] Registro de fontes por família. As fontes declaradas no `pubspec.yaml` do app são carregadas sozinhas, pelo `FontManifest.json`, quando o texto pede a família: os apps não precisam listar fontes no `PdfDocument`. `PdfFont` fica para o que o app não declara (e aceita `.ttc` e arquivos do sistema, com `PdfFont.file`).
- [x] Peso e itálico como o Flutter escolhe: os gravados no arquivo da fonte (o `weight` do `pubspec.yaml` não muda nada no Flutter) e a regra de correspondência do CSS3, a mesma do Skia. Por isso `PdfFont` perdeu o parâmetro `weight`.
- [x] Leitura do TrueType, subset dos glifos usados (com os componentes dos acentuados, nome `ABCDEF+Nome`, `CIDToGIDMap`) e `ToUnicode` para copiar e pesquisar. Fontes registradas e não usadas ficam fora do arquivo.
- [x] Subset das fontes: o relatório de exemplo caiu de 469 KB para 49 KB.
- [x] Fontes OpenType CFF (o MaterialIcons e as fontes CJK do Android) vão como fontes Type 3: cada glifo usado é um desenho em vetor, e o `ToUnicode` mantém o texto copiável. Coleções `.ttc` com a face escolhida. Fonte variável CFF2 ainda não (aviso claro).
- [x] `Text` e `RichText` com as quebras, o alinhamento (inclusive justificado), o espaçamento e a altura de linha do Flutter: cada caractere vai para a posição que o Flutter calculou.
- [x] Peso, cor (com transparência), itálico e negrito sintéticos (quando a família não tem a face, com as mesmas regras e medidas do Skia), fundo do trecho, sombra sem desfoque (com desfoque: aviso).
- [x] Sublinhado, sobrelinha e tachado nos cinco estilos do Flutter (contínuo, duplo, pontilhado, tracejado, ondulado), com cor e espessura, nas posições que a fonte informa.
- [x] `maxLines`, corte e reticências (no fim da linha medida pelo Flutter, que estende a caixa do último caractere por cima delas).
- [x] `WidgetSpan`: o filho é pintado no lugar dele, dentro da linha. `Icon` sai em vetor.
- [x] Fallback por caractere: a família pedida, depois `fontFamilyFallback`, depois qualquer fonte registrada que tenha o glifo (como o Flutter faz com as fontes do sistema). Um caractere sem fonte nenhuma rasteriza o parágrafo, com aviso.
- [x] Família não registrada (decidido): fonte padrão e aviso, sem erro. E um aviso novo: se a largura dos glifos no PDF não bate com a que o Flutter mediu, a fonte do PDF não é a que o Flutter usou (texto sairia encavalado), e o aviso diz para carregar a mesma fonte nos dois.
- [x] Texto dentro de painters de terceiros (`drawParagraph`): rasterização só do trecho, como já fazia; os gráficos da lib (etapa 9) resolvem o caso principal.
- [x] Fonte para chinês nos apps: decidido em 27/11/2026 (pergunta 5 da seção 11), uma fonte chinesa TrueType dentro de cada app, usada na tela e no PDF. Em 01/12/2026 o usuário escolheu a Noto Sans SC. A lib já suporta isso como está; a configuração nos apps entra na migração.

**Pronto quando:** um relatório em português e um em chinês saem com o texto certo, copiável, e com as mesmas quebras de linha da tela.

**Conferido em 27/11/2026:** `test/text_visual_test.dart` pinta cinco casos (estilos, decorações, layout, chinês e ícones) pelo Flutter e pela lib, e o `tool/visual_diff.py` compara: no máximo 0,43 % de pixels por caso, e as marcas que sobram são o arredondamento da linha de base que o Skia faz para o pixel, não posição errada. Para isso a comparação passou a rasterizar os dois lados a 4 pixels por ponto e reduzir para 2, o que tira o ruído de grade sem afrouxar a tolerância. O caso em chinês usa os rótulos reais de relatório do diagnox em zh-CN (fonte de teste: subset da Droid Sans Fallback) e sai com as mesmas quebras de linha da tela, inclusive o negrito sintético. O `pdftotext` devolve o texto de cada caso (português, chinês e ícones). A comparação pegou dois erros que foram corrigidos: as reticências fora do lugar e o espaço do sublinhado duplo. Para pegar erros de posição que mudam poucos pixels, `test/pdf_text_test.dart` confere as contas exatas (posição das reticências, escolha da face, negrito e itálico sintéticos, subset). O PDFium (Chrome) mostra os casos iguais a olho, incluindo os ícones em Type 3. Os 58 PDFs dos testes passam no Ghostscript estrito e no Poppler, e todas as fontes saem embutidas, em subset e com `ToUnicode`. O relatório de exemplo saiu com o texto copiável e caiu para 49 KB.

No tablet (SM-X133), a fonte que o Flutter usa para chinês é a do sistema, `SECCJK-Regular.ttc` (Samsung, CFF), e o AOSP mais novo usa `NotoSansCJK-Regular.ttc` em CFF2 (fonte variável). Isso pesou na pergunta 5, respondida com uma fonte chinesa dentro do app.

### 7.8 Etapa 6: imagens, SVG e QR

**Objetivo:** o que o relatório mostra além de texto e formas.

- [x] `Image.asset`, `Image.memory`, `Image.file`, com espera do carregamento antes de pintar. Vale também para `DecorationImage`, `SvgPicture` e `FutureBuilder`, inclusive dentro de `LayoutBuilder`. `frameBuilder` e `FadeInImage` saem já prontos, sem a transição. O que não carrega em `loadTimeout` (15 s) ou dá erro fica de fora, com aviso. `Image.asset` usa a variante de maior resolução (3.0x).
- [x] JPEG sem decodificar (`DCTDecode`), inclusive com rotação no EXIF, que o Flutter aplica e o leitor de PDF não: a lib desenha o arquivo girado. CMYK e perfil de cor diferente do sRGB vão pelos pixels, para as cores não mudarem. Imagem da rede e `cacheWidth` também vão pelos pixels.
- [x] Demais formatos pelos pixels comprimidos sem perda: cinza, indexada (até 256 cores) ou RGB, com os filtros de linha do PNG quando compensam, e transparência como `SMask`. Imagem grande é comprimida em outra isolate, para não travar a tela.
- [x] `SvgPicture` (`flutter_svg`) em vetor, **sem a lib depender do pacote**. O `flutter_svg` pinta com `drawPicture`, que é opaco, mas o widget dele sabe devolver os bytes compilados (formato binário do `vector_graphics`): a lib pede os bytes por chamada dinâmica e os lê. Saem em vetor: caminhos com as curvas exatas, traços, gradientes (com transparência), recorte, máscara, opacidade de grupo, texto real, imagens embutidas e o filtro de cor do widget. O que não tem tradução (`pattern`, texto com contorno, filtro numa camada) é rasterizado inteiro, com aviso.
- [x] `QrImageView` (`qr_flutter`) em vetor, inclusive com imagem no meio.
- [x] Gradiente com opacidades diferentes passou a sair em vetor, com máscara de transparência, também nas decorações (antes rasterizava).
- [x] `drawPicture` de outros pacotes é rasterizado na área do widget, com aviso (antes era ignorado).

**Pronto quando:** o cabeçalho do diagnox (logo do diagnox, logo do cliente e QR) sai igual ao de hoje, com o QR nítido em qualquer zoom.

**Conferido em 30/11/2026:** `test/image_visual_test.dart` pinta sete casos (JPEG nas oito orientações, PNG, SVG, SVG com filtro de cor, SVG rasterizado, QR e um cabeçalho), no máximo 0,14 % de pixels diferentes. Com os arquivos reais, que não vão para este repositório (é público), os 25 SVGs dos dois apps e um cabeçalho com o logo do diagnox, um logo e o QR deram 0,000 % no Poppler e no Ghostscript, com o `flutter_svg` 2.1.0 e o `vector_graphics` 1.1.18 (as versões travadas nos apps) e com o 2.5.1. Tirando os traços de propósito, a comparação acusa até 16 %. O QR rasterizado a 150, 300 e 600 dpi bate módulo a módulo com a matriz codificada. O PDFium (Chrome) mostra os casos iguais a olho. Os 95 PDFs dos testes passam no Ghostscript estrito e no Poppler. Um dos SVGs é branco: os 25 foram comparados também em fundo azul, com as versões do 2.5.1, com 0,000 %. Não foi feito: abrir no Acrobat e no Android (etapa 10), ler o QR com um leitor e medir no tablet.

A conferência em AOT (app Linux em modo profile com `--obfuscate`) achou um erro que os testes não pegam, porque rodam em debug: `Image.debugDisposed` lança exceção fora do debug e quebraria todo PDF com imagem. Corrigido, com um teste que barra membros só de debug, e o CI passou a rodar a lib em AOT (`tool/aot_check.sh`, job `aot`): compila um app descartável, gera um PDF e falha se der erro, aviso novo ou imagem a mais. Repondo o erro de propósito, o script falha; trocando o reconhecimento do SVG por nome de classe, também. Na primeira rodada ele já achou outro: com `--obfuscate`, os avisos de camada saíam com o nome trocado (`camada XF`), corrigido.

O QR expôs três erros da etapa 4, corrigidos: o getter `Paint.strokeMiterLimit` devolve o valor menos 4 (todo canto vivo de traço saía chanfrado), raio de `RRect` maior que metade do lado não encolhia, e forma de alfa 0 saía preta no Ghostscript.

### 7.9 Etapa 7: paginação

**Objetivo:** conteúdo de qualquer tamanho flui pelas páginas sem armadilha.

- [x] `SinglePage` e `MultiPage` com formato e margens, misturadas no mesmo documento. A página única se chama `SinglePage` porque `Page` já é do Flutter.
- [x] Pontos de quebra seguros: entre linhas de `Table`, entre filhos de `Column`, entre linhas de texto, em qualquer profundidade. A lib percorre a árvore já medida e anota o que não pode ser cortado e o que é melhor não cortar (linha de parágrafo sozinha, borda de um cartão longe do conteúdo, título). Em cada página, escolhe a quebra mais baixa que respeita tudo e só abre mão, na ordem, do que for preciso.
- [x] `KeepTogether`, `PageBreak` e cabeçalho de tabela repetido na página seguinte (`RepeatOnEachPage`, também fora de tabela), mais `KeepWithNext`.
- [x] Cabeçalho e rodapé por página (`header`, `footer`), com número da página e total. A altura pode variar de página para página, e o número corre por todas as partes do documento.
- [x] Bloco maior que a página quebra em vez de lançar exceção. Só desenho e imagem maiores que a página são cortados, com aviso.
- [x] Título mantido com o conteúdo seguinte, reconhecido sozinho (texto curto todo em negrito ou 20 % maior que o padrão); `keepTitles: false` desliga.
- [x] O que está fora da página não é calculado nem escrito. Sem isso, cada página pagava pela tabela inteira.

**Pronto quando:** a lista de 30 etapas da bomba de ARLA (o caso que derrubava o relatório, seção 2.3.2) e um relatório com 100 parâmetros quebram página corretamente, com o cabeçalho da tabela repetido.

**Conferido em 30/11/2026:**

- `test/pagination_test.dart` (42 testes, com os dois casos do "pronto quando") lê o PDF com o `pdftotext` e confere em que página e altura cada palavra saiu.
- `test/pagination_random_test.dart` gera documentos aleatórios (textos, tabelas, colunas, blocos, cabeçalhos) e confere que nada some, repete, sai da área útil ou se sobrepõe. Rodam 40 por vez; `PAGINATION_SEEDS=30000-36000` muda o intervalo. Ele achou erros que os testes escritos à mão não viam. Com o código final, 6.000 documentos novos passaram.
- Para saber se os testes pegam erros, a paginação foi estragada de 54 formas, uma por vez. Na primeira rodada passaram 9 sem ninguém notar, e os testes foram completados. No fim só uma passou, a de um filtro que não mudava o resultado e foi retirado.
- Os 178 PDFs dos testes passam no Ghostscript estrito e no Poppler; os casos visuais das etapas 4 a 6 continuam iguais (no máximo 0,43 %). A lista de ARLA e os 100 parâmetros foram vistos também no PDFium (Chrome), e o app em AOT passou a usar as peças desta etapa.
- Tempo de pintura de uma tabela de quatro colunas no computador, em debug, antes e depois: 250 linhas, 408 → 71 ms; 1.000 linhas (24 páginas), 7,1 → 0,22 s; 2.000 linhas (47 páginas), 25 → 0,5 s. O layout não mudou.

**Limites:** colunas lado a lado sem um ponto de quebra em comum quebram entre linhas de texto, então uma linha de uma coluna pode descer sozinha. A borda de um bloco que quebra fica aberta na quebra. Canto vivo de `Path` livre continua aproximado (seção 4.4). Não foi feito: abrir no Acrobat e no Android (etapa 10) e medir no tablet.

### 7.10 Etapa 8: cobertura de widgets

**Objetivo:** fechar o pilar de personalização com uma lista verificada.

- [x] Levantar o catálogo de widgets usados nas telas de relatório dos dois apps (incluindo os componentes próprios do app).
- [x] Um teste por widget, comparando PDF e tela (`test/widgets_test.dart`, a partir de `test/support/widget_catalog.dart`).
- [x] Publicar a tabela de suporte em [widgets-suportados.md](widgets-suportados.md), com a alternativa para cada caso. Um teste confere que ela é igual ao catálogo; `UPDATE_DOCS=1` a regenera.
- [x] Documentar como montar conteúdo que na tela é rolável (no mesmo arquivo).
- [x] Tema do app dentro do PDF (`context`, `theme`, `builder`): a árvore do PDF não enxerga o `Theme` do app, então `Card`, `Material`, `ListTile` e afins usam o tema padrão (fonte Roboto, cores padrão). Visto na etapa 4: o texto de um `Card` saiu na fonte padrão. O `PdfDocument` recebe o tema, ou o herda do `context` de quem gera, com os textos traduzidos e o idioma.

**Pronto quando:** todo widget do catálogo está na tabela, e nenhum dos usados nos relatórios atuais está como "não suportado".

**Conferido em 30/11/2026:**

- 167 widgets, um teste cada: o PDF é comparado com a pintura do Flutter por pixel e por bloco de cor. Os 183 casos visuais passam (no pior, 0,21 % de pixels e 0,68 % de blocos).
- Os componentes de verdade dos relatórios dos dois apps (cartões, campos, botão, gráficos de `fl_chart`, `BlocBuilder`) rodaram numa cópia particular, comparados com a tela no Poppler e no Ghostscript: batem nos dois, menos a grade de linhas de 1 px de um gráfico, que o Poppler desenha com outro alinhamento (1,5 % de blocos; 0,11 % no Ghostscript). Nenhum componente do app entra no repositório.
- 461 testes passam, e o app em AOT também, com a parte nova desta etapa (`context`, campo de texto, rolagem, animação, erro num widget). Os 418 PDFs dos testes passam no Ghostscript estrito e no Poppler.
- Achados no caminho, já corrigidos: todo texto saía até 1 pt fora do lugar na vertical (desde a etapa 5); o sublinhado saía alto; as sombras de elevação mudavam de tamanho com a tela; um `GlobalKey` da tela era tirado dela em silêncio (agora é erro).
- O código novo foi estragado de 45 formas, uma por vez. Na primeira rodada 8 passaram despercebidas, e os testes foram completados; no fim, 44 são pegas e a outra era de uma linha sem efeito (`PrimaryScrollController.none`), que saiu. Os testes que faltavam acharam dois erros na devolução de um widget com `GlobalKey` à tela, corrigidos: o widget criado fora de um `build` sumia dela, e o rodapé do documento fechava o quadro antes da hora. Na paginação, 4.001 documentos aleatórios novos passaram.
- Custo: o layout ficou de 1 a 26 ms mais caro por documento (tabela de 1.000 linhas: 168 → 191 ms); a pintura não mudou.

**Limites:** sombra de elevação e desfoque viram imagem e custam caro: um relatório de 32 cartões com sombra levou 1,1 s e 133 KB, contra 0,16 s e 46 KB com as sombras desligadas (uma medida de cada, no computador, em debug). Se pesar no tablet, reaproveitar a mesma sombra fica para a etapa 11. Animação sem fim sai parada. Widget com rolagem horizontal não cresce. Não foi feito: abrir no Acrobat e no Android (etapa 10) e medir no tablet.


### 7.11 Etapa 9: gráficos nativos

**Objetivo:** o gráfico de linha da lib, na tela e no PDF.

- [x] `LineGraph` com várias séries (`LineSeries`), reta ou curva, área, ponto no último valor. O nome evita a colisão com o `LineChart` do `fl_chart`.
- [x] Eixo Y (`GraphAxis`) com `min`, `max`, `interval` e escala automática; casas decimais configuráveis, ou `format`.
- [x] Eixo Y secundário com escala, unidade e cor próprias, alinhado com o principal.
- [x] Grade, linhas de eixo, rótulos e legenda. Números que não cabem são omitidos, um a cada tantos.
- [x] No PDF: curvas exatas e texto real (nenhuma imagem).
- [x] Séries longas (milhares de pontos) sem reduzir para 160 pontos: vão até 600 pontos por polegada, e além disso guardam o maior e o menor valor de cada coluna, e nenhum pico se perde.
- [x] Cartão (`GraphCard`) com título na aba, valor atual e unidade; mínimo, média e máximo no rodapé do gráfico.
- [x] Cores da foto do relatório impresso (pergunta 3): cinza no padrão, cores do app em `GraphCardStyle.fromTheme`.

**Pronto quando:** os gráficos de NOx, O₂, tensão × corrente (diagnox) e de um relatório EBS (valvulas) saem no PDF sem nenhuma imagem e com o visual aprovado pelo usuário.

**Amostra, aprovada pelo usuário em 30/11/2026:** `test/graph_sample_test.dart` gera `build/pdfs/amostra_dos_graficos.pdf`, com dados inventados: a página do Actuall (2 cartões por linha, faixas de seção), a mesma com as cores do tema, o teste de NOx, o de EBS e um gráfico claro. Zero imagens, zero textos rasterizados, zero avisos.

**Conferido (30/11/2026):**

- As cores do cartão padrão, na foto do relatório impresso, têm a luminância de `primary` (roxo), `secondary` (azul-escuro) e das faixas do tema do valvulas: as cores do app e a versão cinza imprimem iguais na impressora preto e branco.
- 539 testes passam, e o app em AOT com `--obfuscate` também, com o gráfico no documento do app (`AOT_OK`).
- A comparação visual dos 8 casos novos (cartão, dois eixos, tema, claro, falhas na coleta, série longa, corte, ampliado) fica no pior em 0,12 % de pixels e 0,38 % de blocos nos dois leitores.
- Os 450 PDFs dos testes passam no Ghostscript estrito e no Poppler.
- 81 mutações no código novo, uma por vez: na primeira rodada 19 sobreviveram; com testes novos, sobra uma, que não tem efeito (a guarda de um trecho de um ponto só, que dá o mesmo resultado sem ela). A regra que impede a página de cortar o gráfico também tem teste: sem ela, um teste falha.
- 3.000 documentos aleatórios de paginação, agora com gráficos, sem falha.
- Custo: 24 cartões com 180 pontos levam de 62 a 83 ms e 95 KB no computador, em debug (3 páginas); com 10 mil pontos por gráfico, 330 a 340 ms e 953 KB.

**Limites:** só linhas. Os tamanhos são os do papel: na tela, maior, use `scaled`. Arredondar as coordenadas para centésimos de ponto economizaria de 13 % a 31 % do tamanho, e não foi feito: seria mais código para um ganho pequeno num relatório de verdade. Um gráfico sozinho com 100 mil pontos leva 60 ms e 104 KB. Não foi feito: abrir no Acrobat e no Android, medir no tablet e trocar os gráficos dos apps (etapas 10 a 12).

### 7.12 Etapa 10: ligação com o visualizador atual

**Objetivo:** os bytes da lib entram no visualizador de hoje sem mudar nada do que o operador vê (seção 1).

- [ ] Os serviços de PDF dos dois apps devolvem os bytes da lib no lugar do `pw.Document`, e o `PdfPreview` recebe esses bytes como hoje. O visualizador não precisa mudar: ele recebe um `File`. Falta a troca nos serviços, que acontece relatório por relatório nas etapas 11 e 12.
- [x] Conferir que o `PdfPreview` (que no Android desenha o PDF com o pdfium) mostra os PDFs da lib iguais aos outros leitores: fontes embutidas, transparência, recortes.
- [x] Baixar e compartilhar continuam funcionando, com os mesmos nomes de arquivo (conferido numa cópia dos visualizadores, não nos apps).

**Pronto quando:** visualizador, baixar e compartilhar funcionam com o PDF da lib nos dois apps, sem diferença visível para o operador.

**O que a conferência achou:** o Android desenha a página sobre um fundo transparente, e por isso opacidade e cores com transparência saíam desbotadas (um azul a 40 % virava ciano, a área do gráfico sumia). 14 dos 191 casos visuais saíam errados no tablet, e nenhum leitor do computador mostrava isso (um 15º diferia só porque a referência do teste era pintada sobre fundo transparente). Cada página agora começa por um papel branco opaco. Com isso, os modos de mistura aplicados direto sobre a página se misturam com o branco.

**Conferido (30/11/2026), no tablet SM-X133 com Android 16:**

- `tool/android_check.sh` desenha todos os PDFs dos testes com o `Printing.raster`, o mesmo do `PdfPreview`, a 216 dpi. Casos visuais, contra a pintura do Flutter: 191 de 191 dentro do limite, pior em 0,13 % de pixels e 0,56 % de blocos. Páginas dos testes, contra o Poppler e o Ghostscript: 568 de 568 (563 de 563 na rodada da 5.15.0, anterior ao teste novo).
- O `printing` 5.13.4 (diagnox) e o 5.15.0 (valvulas) desenham igual: as 754 páginas comuns às duas rodadas são idênticas byte a byte.
- A comparação das páginas dos testes foi ajustada depois de ver os resultados: sem desfoque, 6 de 563 páginas passavam do limite, por linhas finas cuja tinta cada leitor espalha de um jeito. Para não afrouxar demais, o limite foi apertado e medido com imagens estragadas de propósito em 60 páginas sorteadas: acusa a palavra apagada em 44 de 44, a página desbotada em 54 de 58, a faixa apagada em 53 de 56 e o deslocamento de 2 pontos em 57 de 58. Não vê o de 1 ponto (5 de 58).
- Os arquivos dos visualizadores dos dois apps, sem nenhuma mudança, rodaram em apps descartáveis com id próprio: o relatório abre no topo, com todas as páginas; baixar duas vezes cria o arquivo e o "(1)"; compartilhar abre a folha do Android com o nome certo; a tela de impressão mostra as páginas. Um PDF baixado do tablet passa no Ghostscript estrito, e o texto é copiável.
- Um documento de 2 páginas com 8 cartões de gráfico leva de 120 a 156 ms até o arquivo, em release. Não se compara com a linha de base, que é de relatórios reais e em debug.
- `test/pdf_document_test.dart` trava o papel branco em todos os formatos; 4 mutações nele, todas pegas. 540 testes, AOT com `--obfuscate`, 451 PDFs no Ghostscript estrito e no Poppler, 1.000 documentos aleatórios de paginação: sem falha.

**Limites:** a conferência usou um aparelho e uma versão do Android. Não foi feito: rodar dentro dos apps reais, imprimir no papel, abrir no Acrobat.

**Página em branco no leitor do Google Drive:** às vezes esse leitor (que não é o dos apps) abre o arquivo com metade ou toda a página em branco, sem registrar erro. Nos dois casos em que se esperou mais 12 s, continuou assim. Aconteceu em 4 de 70 aberturas do PDF da lib (2 delas em 5 aberturas com o Drive encerrado à força logo antes, condição que só o PDF da lib passou), em 2 de 66 do mesmo conteúdo reescrito pelo Ghostscript ou pelo Cairo, e em 0 de 33 de uma página mais simples do `package:pdf`. Num sorteio de 100 aberturas, 25 por gerador, foi 0 na lib, 1 no Ghostscript, 1 no Cairo e 0 no `package:pdf`. Não é exclusivo da lib; se depende do conteúdo da página, não se sabe. Não apareceu no `PdfPreview`.

### 7.13 Etapa 11: migração do diagnox

**Objetivo:** os quatro relatórios do diagnox na lib nova, sem captura de tela.

**Adiada (01/12/2026):** o usuário quer a lib em todos os relatórios que faltam, mas não agora. A cópia do serviço do NOx está em `build/nox_diagnox/`, fora do git: um `flutter clean` a apaga.

- [ ] Noto Sans SC no app: no `pubspec.yaml`, no tema e nos geradores (pergunta 5).
- [ ] NOx (o menor): escrito, conferido no computador e visto no app pelo usuário ("ficou bom"). O teste foi descartado por ele; falta a migração para valer.
- [ ] Eficiência do catalisador.
- [ ] Bomba de ARLA.
- [ ] Testes especiais.
- [ ] Remover `captureGraphImage`, o `RepaintBoundary` do gráfico e os parâmetros de tamanho da tela.
- [ ] Comparar tempo, tamanho e linhas de código com a linha de base.

**Pronto quando:** os quatro relatórios saem pela lib nova, aprovados lado a lado com o PDF de referência da etapa 0.

**NOx em teste (30/11/2026):**

- O serviço tem a mesma assinatura: o visualizador não mudou. De 840 para 542 linhas, com os gráficos dentro dele (antes vinham de uma foto da tela, de outros arquivos). Na tela do relatório, a foto deixou de ser tirada para o NOx.
- Com os mesmos dados inventados (180 leituras), o PDF foi de 141,7 KB para 48,9 KB, e os gráficos, de imagem para vetor. Só o logo é imagem.
- 20 casos gerados nas duas versões (idiomas, campos vazios, leituras nulas, fora da escala, logo ausente ou corrompido, textos longos, 10 mil leituras). Onde as duas geram, todas as palavras são iguais, fora os números e títulos dos gráficos, que antes eram imagem; o chinês não dá para comparar. Em 4 casos a antiga dá erro e a nova gera: leitura de tensão nula, logo corrompido e dois textos que não cabem numa página.
- Os 1.212 testes do diagnox passam, a análise do app está limpa e o app compila em AOT com `--obfuscate`.
- Achou um defeito da lib, corrigido: texto sem cor que vira imagem saía branco.
- Diferenças visíveis: a fonte (Montserrat, 11, no lugar da Helvetica, 12) e a aba do cartão, mais alta.
- Não medido: o tempo no tablet. Não visto: o chinês com a fonte do Android.

### 7.14 Etapa 12: migração do valvulas

**Objetivo:** o relatório genérico na lib nova, sem captura nem fatiamento.

**Adiada (01/12/2026):** o usuário quer a lib em todos os relatórios que faltam, mas não agora. O patch do EBS está em `build/ebs_valvulas/`, fora do git: um `flutter clean` o apaga. Em 01/12/2026 ele ainda aplicava na `feature/m10` (`a3a22d1b`).

- [ ] Noto Sans SC no app: no `pubspec.yaml`, no tema (no lugar do `GoogleFonts.notoSansSc()`) e nos geradores (pergunta 5).
- [ ] EBS: escrito, conferido no computador e aprovado pelo usuário no tablet, fora a cor (pergunta 3). A branch de teste foi apagada a pedido dele; falta a migração para valer.
- [ ] ECA: continua no serviço de hoje.
- [ ] Remover a captura por card, o fatiamento, o `package:image` do fluxo e o fallback `pw.Chart`.
- [ ] Comparar tempo, tamanho e linhas de código com a linha de base.

**Pronto quando:** o relatório sai pela lib nova, aprovado lado a lado com o PDF de referência.

**EBS em teste (30/11/2026):**

- O EBS ganhou um gerador próprio (701 linhas, com os gráficos), e o ECA continua no genérico, que serve aos dois hoje. O visualizador escolhe pelo mesmo critério que dá o título do relatório, e a página só fotografa os cartões quando o gerador pede.
- Escala, curva e textos dos gráficos são os da tela: reusa as funções dos cartões (`relatorio_graph_utils.dart`). No teste, as cores foram as da foto (`GraphCardStyle.grayscale`); na migração, são as da tela (pergunta 3).
- Mesmos dados inventados (4 gráficos de 110 amostras): de 376,7 KB (fotos como em debug) ou 199,4 KB (como em release) para 68,9 KB. Só o logo é imagem, e em 432 ppp em vez de 1.218.
- Sem os limites de hoje (24 testes, 40 parâmetros, 240 e 700 caracteres, 36 gráficos).
- 42 casos gerados nas duas versões: fora o chinês, que não dá para comparar, e o aviso do limite de testes, nenhuma palavra falta. Dois casos que hoje dão erro agora geram: 70 parâmetros num teste e 60 informações do sistema.
- Defeito do relatório de hoje: a altura da linha é estimada e limitada, e o texto que não cabe é cortado sem aviso. De 650 caracteres em Observações, saem 461. Por decisão do usuário, não se corrige no gerador de hoje: a migração resolve. O ECA usa o mesmo código e deve ter o mesmo defeito.
- Os 1.392 testes do valvulas passam, a análise está limpa, e o app compila em AOT com `--obfuscate`.
- Não medido: o tempo no tablet (a linha de base é 7,1 s, dos quais 4,3 s das fotos, que deixam de existir).

### 7.15 Etapa 13: retirada do `pdf` e guia de uso

- [ ] Remover o `pdf` dos `pubspec.yaml` dos dois apps. O `printing` fica, porque é o visualizador (seção 1); ele continua trazendo o `package:pdf` como dependência indireta, mas o código dos apps deixa de usá-lo.
- [ ] Guia de uso em `docs/guia-de-uso.md`, escrito para quem já sabe Flutter.

**Pronto quando:** nenhum dos dois apps importa mais o `package:pdf`; o `printing` fica só para o visualizador.

## 8. Estrutura proposta do repositório

```
lib_pdf/
  lib/
    lib_pdf.dart          API pública
    src/
      document/           escritor PDF: objetos, xref, compressão
      canvas/             tradução dos comandos de desenho para PDF
      text/               fontes, subset, texto real
      image/              imagens: JPEG como está, pixels comprimidos
      vector/             leitura e pintura de SVG (formato do vector_graphics)
      render/             montagem e layout fora da tela
      pagination/         análise da faixa, pontos de quebra, cabeçalho e rodapé
      widgets/            PdfDocument, MultiPage, SinglePage, PageBreak, KeepTogether...
      charts/             LineGraph, GraphCard, eixos e séries
  test/
  example/                app Flutter de exemplo
  benchmark/
  docs/
```

## 9. Como medir

| Pilar | Medida | Fonte |
|---|---|---|
| Personalização | Widgets do catálogo suportados em vetor, rasterizados e não suportados | Etapa 8 |
| Sintaxe | Linhas de código por relatório (hoje de 840 a 1.158); quantidade de peças novas que o time precisa aprender (seção 5) | Etapas 11 e 12 |
| Gráficos | Tempo de geração e tamanho do arquivo contra a linha de base; zero imagens de gráfico no PDF | Etapas 0, 11 e 12 |

## 10. Riscos

- **A pintura não poder ser desviada por completo.** É o maior risco da abordagem B, e a etapa 1 existe para descobri-lo cedo.
- **Texto em painters de terceiros.** Sai rasterizado (seção 4.4). Os gráficos da lib resolvem o caso principal; outros painters ficam com texto em imagem.
- **Acoplamento à versão do Flutter.** A lib usa a montagem e a pintura do Flutter por dentro, e uma atualização pode mudar algo. Mitigação: fixar a versão (hoje 3.47.1 nos dois apps) e rodar a suíte de testes a cada atualização.
- **Tela travando durante a geração.** A geração roda na isolate da interface. Mitigação: ceder a vez entre páginas e medir com relatórios grandes.
- **Fontes.** O app precisa registrar os bytes de cada fonte usada; fonte baixada em tempo de execução (`google_fonts`) precisa de tratamento à parte.
- **Paridade visual.** O cliente conhece o papel atual. Mudança de visual precisa ser aprovada antes de migrar cada relatório.
- **Tamanho do trabalho.** Escritor PDF, canvas, texto e paginação são muitas peças. A ordem das etapas põe a prova de conceito primeiro e o relatório de NOx de pé o quanto antes.

## 11. Perguntas em aberto

1. ~~**Abordagem:** você confirma a abordagem B (seção 4.2), com a etapa 1 decidindo se ela se sustenta?~~ **Respondida em 27/11/2026:** sim, abordagem B.
2. ~~**Dependências:** a lib pode depender de outros pacotes (por exemplo `share_plus` e `path_provider` para compartilhar), ou deve depender só do Flutter?~~ **Respondida em 30/11/2026:** ao máximo só o Flutter; o `flutter_svg` pode entrar se não houver outro jeito. Não foi preciso: ele e o `qr_flutter` são só `dev_dependencies`, para os testes.
3. **Gráficos:** além de linha, quais tipos são necessários (barra, pizza, gauge)? O visual no papel deve ser igual ao da tela (card colorido, linha branca) ou próprio para papel (fundo branco)? **Respondida em 30/11/2026:** só gráficos de linha, com as cores da foto do relatório do Actuall impresso (cartão cinza escuro, aba quase preta, linha branca, faixa do título cinza-claro). Na impressora preto e branco do usuário, as cores do tema do app (roxo e azul-escuro) saem nesses mesmos cinzas; o padrão do cartão é o cinza, e `GraphCardStyle.fromTheme` usa as cores do app. **Revista em 30/11/2026, depois dos testes nos apps:** as cores acompanham as da tela, azul no diagnox e roxo no valvulas. Cada gerador diz as suas, e a lib não muda: no diagnox, `GraphCardStyle(body: Color(0xFF2290FF), tab: Color(0xFF2563EB), divider: Color(0xFFD9D9D9))`, as do SVG do cartão; no valvulas, `GraphCardStyle(body: AppColors.primary, tab: AppColors.secondary, divider: AppColors.surface)`. Conferido no valvulas: o corpo e a aba saem no PDF com os mesmos valores do cartão da tela.
4. ~~**Preview, salvar e compartilhar:** ficam na lib ou em cada app?~~ **Respondida em 27/11/2026:** o visualizador fica como está hoje, em cada app (`PdfPreview` do `printing`); a lib não tem preview próprio.
5. ~~**Fontes:** quais famílias os PDFs vão usar? De onde vem a fonte para chinês?~~ **Respondida em 27/11/2026:** opção (b) abaixo, uma fonte chinesa TrueType dentro de cada app, declarada no `pubspec.yaml` e usada como `fontFamilyFallback` no tema, para a tela e o PDF usarem a mesma fonte. A configuração nos apps entra na migração (etapas 11 e 12). **Fonte escolhida em 01/12/2026:** Noto Sans SC.
   *Contexto da decisão.* As famílias são as do `pubspec.yaml` de cada app (Montserrat nos dois, mais a DigitalFont no diagnox), carregadas pela lib sozinhas. Faltava decidir a fonte do chinês. O diagnox não tem fonte chinesa: na tela, o Android usa a dele (no tablet, a `SECCJK` da Samsung). O PDF precisa da mesma fonte que o Flutter usou para medir. Duas saídas:
   - **(a) fonte do próprio aparelho:** a lib lê a fonte chinesa do sistema em `/system/fonts` (o `PdfFont.file` já lê `.ttc` e CFF; falta só achar o arquivo sozinha pelo `fonts.xml`, o que seria feito com esta escolha). Sem aumentar o app, e o PDF fica igual à tela daquele aparelho. Depende do aparelho: funciona com fontes TrueType e CFF, como a do tablet; aparelhos com a Noto CJK variável (CFF2) precisariam de suporte a CFF2, que ainda não existe. PDFs gerados em aparelhos diferentes podem sair com fontes diferentes.
   - **(b) fonte chinesa no app**, que a lib já suporta como está (por exemplo a Noto Sans SC estática, TrueType, licença OFL; ou a Droid Sans Fallback, Apache 2.0, 3,9 MB): declarada no `pubspec.yaml` e usada como `fontFamilyFallback` no tema, para a tela e o PDF usarem a mesma. O PDF sai igual em todo aparelho e na tela, mas o app cresce alguns MB.
   - **Recomendação:** (b), porque o relatório é um documento e deve sair igual em qualquer tablet; (a) fica como alternativa se o tamanho do app pesar. **Escolhida: (b).**

   *Correção e cuidados para a migração (01/12/2026).* Este documento dizia que nenhum dos apps tinha fonte chinesa. O tema do valvulas tem: `GoogleFonts.notoSansSc().fontFamily` como fallback (`app_typography.dart:12`). O arquivo não está no projeto, e o `google_fonts` 6.3.3 o baixa da internet na primeira vez e guarda no aparelho. Lido no código dele e no da lib, sem testar nos apps:
   - A família que o `google_fonts` registra é `NotoSansSC_regular`, carregada em tempo de execução, e a lib só acha sozinha as do `pubspec.yaml`. Por isso o fallback do tema e o dos geradores precisa ser a família declarada (`NotoSansSC`), também no valvulas.
   - Os arquivos são TrueType estáticos, com 10,5 MB por peso. Só o Regular basta: a lib e o Flutter engrossam o negrito por conta própria. O Bold em arquivo daria um negrito melhor por mais 10,5 MB. O tamanho no APK não foi medido.
6. ~~**Plataformas:** o PDF precisa ser gerado também no web e no desktop do valvulas?~~ **Respondida em 01/12/2026:** só Android.
7. **Componentes de relatório:** com a abordagem B, cada app pode usar os próprios componentes de tela no PDF. Ainda vale ter componentes compartilhados (cabeçalho, seção, tabela chave/valor) na lib?
8. **Nome e distribuição:** nome do pacote e como os apps vão depender dele (git, pub privado).
9. ~~**Aparelho de referência** para a linha de base (etapa 0).~~ **Respondida em 27/11/2026:** o tablet SM-X133 ligado ao equipamento.
10. **Paridade visual:** o papel pode mudar de visual na migração, ou deve ficar igual ao de hoje?
