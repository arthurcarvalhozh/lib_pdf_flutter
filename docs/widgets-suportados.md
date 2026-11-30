# Widgets suportados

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
