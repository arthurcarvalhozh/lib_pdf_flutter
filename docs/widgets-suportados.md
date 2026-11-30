# Widgets suportados

> **O que é:** o que cada widget do Flutter vira no PDF e, quando sai diferente da tela, o que usar no lugar
> **Para que serve:** saber, antes de escrever um relatório, se um widget serve para o papel
> **Quando consultar:** ao montar um relatório, ou quando um aviso aparecer em `warnings` do `buildWithReport()`
> **Como se mantém certo:** a tabela é gerada do catálogo de testes (`test/support/widget_catalog.dart`), e cada linha é um teste que compara o PDF com a pintura do Flutter. Para atualizá-la: `UPDATE_DOCS=1 flutter test test/widgets_test.dart`

## Como ler a tabela

- **vetor**: linhas, curvas e texto de verdade, igual à tela.
- **vetor, com um trecho em imagem**: o widget sai em vetor, menos o efeito que o PDF não tem (sombra, desfoque, filtro de cor), que vira imagem só naquele trecho.
- **imagem**: sai inteiro como imagem.
- **parado**: no papel não há animação, e o que depende do que está atrás não tem o efeito. Sai como está no primeiro quadro.
- **só o que está visível**: a parte que não cabe não aparece.

Nada está como "não suportado": o que não sai em vetor sai em imagem, parado ou cortado, e `warnings` diz qual.

## Tema, textos e dependências do app

A árvore do PDF é separada da tela. Ela recebe o que o `PdfDocument` der:

```dart
PdfDocument(
  context: context, // tema (Theme.of), textos (Localizations.of) e idioma da tela
  theme: temaClaro, // no lugar do tema do context: a página é branca
  builder: (context, child) => BlocProvider.value(value: cubit, child: child),
  pages: [...],
)
```

- **`context`** traz o tema, os textos traduzidos e o idioma, como um diálogo aberto dali. É lido quando a geração começa: gere antes de sair da tela. Não traz o `MediaQuery`, que é o da página, nem `BlocProvider`, `Provider` ou `InheritedWidget` do app: ponha-os em **`builder`**.
- Com um tema escuro vindo do `context`, a lib avisa: passe um `theme` claro.
- Sem `context` nem `theme`, o documento usa o tema padrão, com texto e ícones pretos.
- Widgets Cupertino usam a fonte do sistema (San Francisco), que não existe no Android nem no PDF. Dê a família no `textStyle` ou no `CupertinoTheme`.
- **`GlobalKey`**: um widget só pode estar num lugar, e a tela é um deles. Se o PDF usar a mesma chave de um widget que está na tela, a geração falha com `PdfBuildException`, para não arrancá-lo de lá. Crie o widget do PDF sem `key`, ou com outra. É o caso do `captureKeys` dos gráficos do valvulas, feito para capturar a tela e que o PDF não precisa.

## Gráficos da lib

`LineGraph` e `GraphCard` são widgets da lib, iguais na tela e no PDF, e saem em vetor, com o texto dos eixos como texto. O relatório monta o gráfico a partir dos dados, e não da tela:

```dart
GraphCard(
  title: 'Tensão × corrente',
  value: '24,89', // valor atual, à direita da aba
  unit: 'V',
  style: GraphCardStyle.fromTheme(Theme.of(context)), // ou o padrão, em cinza
  child: LineGraph(
    legend: true,
    series: [
      LineSeries(tensao, name: 'Tensão (V)'),
      LineSeries(corrente, name: 'Corrente (A)', secondary: true),
    ],
    axis: const GraphAxis(min: 0, max: 30, interval: 5),
    secondaryAxis: const GraphAxis(min: 0, max: 3, interval: 1),
    footer: const ['Mín. 22,10 V', 'Média 24,60 V', 'Máx. 27,90 V'],
  ),
)
```

- Um valor `double.nan` é uma falha da coleta: a linha se interrompe. `min`, `max`, `average` e `last` da `LineSeries` ignoram as falhas, e servem para o rodapé e o valor atual.
- Séries longas vão inteiras até 600 pontos por polegada; acima disso, cada coluna guarda o maior e o menor valor, e nenhum pico se perde.
- Os tamanhos são os do papel (letras de 7 pt). Na tela, com o cartão maior, use `GraphCardStyle.grayscale.scaled(2)` ou `LineGraphStyle.light.scaled(2)`.
- Sem o `GraphAxis`, os limites são redondos. Um valor fora de `min` e `max` alarga o eixo, a não ser com `expand: false`.

## Conteúdo que na tela é rolável

No papel não há o que rolar, então o widget fica da altura do conteúdo e quebra pelas páginas:

- `ListView`, `ListView.builder`, `GridView`, `CustomScrollView` e `SingleChildScrollView` funcionam direto num `MultiPage`, sem `shrinkWrap` nem altura. `itemCount` (ou o `children`) tem de ter fim: uma lista sem fim, ou um `PageView`, fica com a altura de uma página e gera um aviso.
- Se o widget tem altura fixa na tela (`SizedBox(height: 300, child: ListView(...))`), o PDF respeita a altura e o que não coube é cortado, com o aviso "conteúdo com rolagem cortado". Tire a altura no PDF, ou use um `Column`.
- Rolagem horizontal não cresce: sai só o que está visível. Use um `Wrap`, um `Row` com `FittedBox` ou uma `SinglePage` em paisagem.
- A barra de rolagem não aparece.
- Um `Expanded`, `Flexible` ou `Spacer` vertical direto num `MultiPage` não tem altura para dividir: a geração falha, e a mensagem explica por quê. Ponha-o num `SizedBox` com altura ou numa `SinglePage`.
- Em vez de `ListView`, um `Column` com `KeepTogether` e `KeepWithNext` diz melhor onde a página pode quebrar.

## Animações

As animações implícitas (`AnimatedContainer`, `TweenAnimationBuilder` e afins) vão ao estado final, e o que começa depois delas também. Um `AnimationController` próprio, um `CircularProgressIndicator` sem valor ou um pacote de animação (`loading_animation_widget`) sai parado, com o aviso "animação em andamento pintada no estado inicial". No relatório, mostre o resultado em vez do indicador de carregamento.

## Componentes e pacotes do app

Um componente próprio é um widget como os outros: se os que ele usa estão na tabela, ele sai. Conferidos com os componentes de verdade dos dois apps: os cartões do relatório (`RelatorioSection`, `RelatorioInfoCard`, `RelatorioResultCard`), os campos, o botão e os gráficos de `fl_chart`, com o `flutter_svg` deles e um `BlocBuilder`.

| Pacote | No PDF | Observação |
|---|---|---|
| `flutter_svg` | vetor | a lib não depende dele; reconhece o widget |
| `qr_flutter` | vetor |  |
| `fl_chart` | vetor | o texto dos eixos também |
| `flutter_bloc` | vetor | o estado é lido na geração; passe o cubit em `builder` |
| `loading_animation_widget` | parado | sai como começa |

Ficam de fora do documento, por não serem conteúdo: `Navigator`, `ScaffoldMessenger`/`SnackBar`, `Scrollable.ensureVisible`, `FocusScope.of` e o `Dialog` do visualizador. São chamadas da tela: não as faça enquanto monta o PDF.

## Quando algo dá errado

- Um widget que lança ao ser montado vira uma caixa cinza do tamanho do texto, com aviso, e o resto do documento sai. Em desenvolvimento a caixa mostra a mensagem; em release, não.
- O que impede a medida (um `Expanded` sem altura, por exemplo) ou um `GlobalKey` da tela lança `PdfBuildException`.
- Os `warnings` de `buildWithReport()` dizem o que não saiu igual, com a quantidade.

## Tabela

<!-- catálogo: início -->

### Texto e ícone

| Widget | No PDF | Observação |
|---|---|---|
| `Text` | vetor |  |
| `Text.rich` | vetor |  |
| `RichText` | vetor |  |
| `DefaultTextStyle` | vetor |  |
| `SelectableText` | vetor |  |
| `Icon` | vetor |  |
| `IconTheme` | vetor |  |
| `Text` com TextHeightBehavior | vetor |  |

### Layout

| Widget | No PDF | Observação |
|---|---|---|
| `Row` | vetor |  |
| `Column` | vetor |  |
| `Expanded` | vetor |  |
| `Flexible` | vetor |  |
| `Spacer` | vetor |  |
| `Padding` | vetor |  |
| `Center` | vetor |  |
| `Align` | vetor |  |
| `SizedBox` | vetor |  |
| `ConstrainedBox` | vetor |  |
| `UnconstrainedBox` | vetor |  |
| `LimitedBox` | vetor |  |
| `OverflowBox` | vetor |  |
| `SizedOverflowBox` | vetor |  |
| `FractionallySizedBox` | vetor |  |
| `AspectRatio` | vetor |  |
| `FittedBox` | vetor |  |
| `IntrinsicWidth` | vetor |  |
| `IntrinsicHeight` | vetor |  |
| `Baseline` | vetor |  |
| `Stack` | vetor |  |
| `Positioned` | vetor |  |
| `IndexedStack` | vetor |  |
| `Wrap` | vetor |  |
| `Flow` | vetor |  |
| `Table` | vetor |  |
| `CustomMultiChildLayout` | vetor |  |
| `CustomSingleChildLayout` | vetor |  |
| `LayoutBuilder` | vetor |  |
| `OrientationBuilder` | vetor |  |
| `SafeArea` | vetor |  |
| `ListBody` | vetor |  |
| `Visibility` | vetor |  |
| `Offstage` | vetor |  |
| `Directionality` | vetor |  |
| `OverflowBar` | vetor |  |
| `RotatedBox` | vetor |  |

### Pintura e efeito

| Widget | No PDF | Observação |
|---|---|---|
| `Container` | vetor |  |
| `ColoredBox` | vetor |  |
| `DecoratedBox` | vetor |  |
| `DecoratedBox` com sombra | vetor, com um trecho em imagem | em imagem: a sombra |
| `Opacity` | vetor |  |
| `ClipRect` | vetor |  |
| `ClipRRect` | vetor |  |
| `ClipRSuperellipse` | vetor |  |
| `ClipOval` | vetor |  |
| `ClipPath` | vetor |  |
| `Transform` | vetor |  |
| `FractionalTranslation` | vetor |  |
| `CustomPaint` | vetor |  |
| `PhysicalModel` | vetor, com um trecho em imagem | em imagem: a sombra da elevação |
| `PhysicalShape` | vetor |  |
| `RepaintBoundary` | vetor |  |
| `ColorFiltered` | imagem |  |
| `ImageFiltered` | imagem |  |
| `ShaderMask` | imagem |  |
| `BackdropFilter` | parado | sai sem o efeito, que depende do que está atrás; use uma cor translúcida |
| `Placeholder` | vetor |  |
| `FlutterLogo` | vetor, com um trecho em imagem | em imagem: um trecho com degradê (é pintado à mão) |
| `Banner` | vetor, com um trecho em imagem | em imagem: o texto da faixa (é pintado à mão) e a sombra |
| `GridPaper` | vetor |  |

### Imagem

| Widget | No PDF | Observação |
|---|---|---|
| `Image` | vetor |  |
| `RawImage` | vetor |  |
| `FadeInImage` | vetor | já com a imagem final |
| `ImageIcon` | imagem |  |
| `CircleAvatar` | vetor |  |
| `SvgPicture` (flutter_svg) | vetor |  |
| `QrImageView` (qr_flutter) | vetor |  |

### Rolagem

| Widget | No PDF | Observação |
|---|---|---|
| `SingleChildScrollView` | vetor | com a altura livre, sai inteiro |
| `ListView` | vetor | com a altura livre, sai inteiro, mesmo sem `shrinkWrap` |
| `ListView.builder` | vetor |  |
| `ListView.separated` | vetor |  |
| `GridView` | vetor | como o `ListView` |
| `CustomScrollView` | vetor | como o `ListView` |
| `PageView` | só o que está visível | só a página visível; ponha as páginas num `Column` |
| `Scrollbar` | vetor | a barra não aparece |
| `RefreshIndicator` | vetor |  |
| `ReorderableListView` | vetor |  |

### Material: estrutura

| Widget | No PDF | Observação |
|---|---|---|
| `Material` | vetor |  |
| `Card` | vetor, com um trecho em imagem | em imagem: a sombra da elevação; com `elevation: 0`, tudo em vetor |
| `Card.outlined` | vetor |  |
| `Scaffold` | vetor | precisa de altura definida |
| `AppBar` | vetor |  |
| `ListTile` | vetor |  |
| `ExpansionTile` | vetor | fechado, mostra só o título; use `initiallyExpanded: true` |
| `Divider` | vetor |  |
| `VerticalDivider` | vetor |  |
| `DataTable` | vetor |  |
| `Chip` | vetor |  |
| `Badge` | vetor |  |
| `Tooltip` | vetor | sem a dica |
| `GridTile` | vetor | o `GridTileBar` ignora a fonte do tema e usa a do sistema, que não pode ser embutida: escreva a legenda com `Text` |
| `Stepper` | vetor |  |
| `TabBar` | vetor |  |
| `BottomNavigationBar` | vetor, com um trecho em imagem | em imagem: a sombra da elevação |
| `NavigationRail` | vetor |  |
| `MaterialBanner` | vetor |  |
| `AlertDialog` | vetor |  |

### Material: controles

| Widget | No PDF | Observação |
|---|---|---|
| `ElevatedButton` | vetor, com um trecho em imagem | em imagem: a sombra da elevação |
| `FilledButton` | vetor |  |
| `OutlinedButton` | vetor |  |
| `TextButton` | vetor |  |
| `IconButton` | vetor |  |
| `FloatingActionButton` | vetor, com um trecho em imagem | em imagem: a sombra da elevação |
| `InkWell` | vetor |  |
| `Ink` | vetor |  |
| `Checkbox` | vetor |  |
| `CheckboxListTile` | vetor |  |
| `Radio` | vetor |  |
| `Switch` | vetor |  |
| `SwitchListTile` | vetor |  |
| `Slider` | vetor, com um trecho em imagem | em imagem: a sombra do botão |
| `DropdownButton` | vetor |  |
| `SegmentedButton` | vetor |  |
| `ChoiceChip` | vetor |  |
| `TextField` | vetor | só a parte visível do texto, sem o cursor |
| `TextField` com várias linhas | vetor |  |
| `TextFormField` | vetor |  |
| `InputDecorator` | vetor |  |
| `LinearProgressIndicator` | vetor |  |
| `CircularProgressIndicator` | vetor |  |
| `CircularProgressIndicator` sem valor | parado | animação sem fim: sai como começa |
| `CalendarDatePicker` | só o que está visível | só o mês visível |

### Cupertino

| Widget | No PDF | Observação |
|---|---|---|
| `CupertinoButton` | vetor |  |
| `CupertinoSwitch` | vetor, com um trecho em imagem | em imagem: a sombra do botão |
| `CupertinoTextField` | vetor |  |
| `CupertinoListTile` | vetor |  |
| `CupertinoActivityIndicator` | vetor |  |

### Gráfico

| Widget | No PDF | Observação |
|---|---|---|
| `LineChart` (fl_chart) | vetor | vetor, com os textos dos eixos |

### Animação

| Widget | No PDF | Observação |
|---|---|---|
| `AnimatedContainer` | vetor |  |
| `AnimatedOpacity` | vetor |  |
| `AnimatedSwitcher` | vetor |  |
| `AnimatedCrossFade` | vetor |  |
| `AnimatedSize` | vetor |  |
| `TweenAnimationBuilder` | vetor | já no estado final |
| `Hero` | vetor |  |
| `FadeTransition` | vetor |  |
| `AnimationController` próprio | parado | sai no estado inicial; no PDF, mostre o conteúdo sem a animação |

### Estado e contexto

| Widget | No PDF | Observação |
|---|---|---|
| `Builder` | vetor |  |
| `StatefulBuilder` | vetor |  |
| `FutureBuilder` | vetor | espera o `Future` terminar |
| `StreamBuilder` | vetor | só o dado inicial: não espera o `Stream` |
| `ValueListenableBuilder` | vetor |  |
| `ListenableBuilder` | vetor |  |
| `Theme` | vetor |  |
| `MediaQuery` | vetor | `size` é o da página |
| `Localizations` | vetor |  |
| `Form` | vetor |  |
| `GestureDetector` | vetor |  |
| `IgnorePointer` | vetor |  |
| `AbsorbPointer` | vetor |  |
| `MouseRegion` | vetor |  |
| `Semantics` | vetor |  |
| `Focus` | vetor |  |
| `Dismissible` | vetor |  |
| `Draggable` | vetor |  |
| `InteractiveViewer` | vetor |  |
| `CompositedTransformTarget` | vetor |  |
| `PopScope` | vetor |  |

<!-- catálogo: fim -->
