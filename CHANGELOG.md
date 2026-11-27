## 0.1.0-dev.1

- Pacote criado a partir da prova de conceito (etapa 2 do plano).
- Escritor PDF (etapa 3): `/ID` no trailer, nomes escapados, metadados
  `subject`, `keywords`, `creator` e `creationDate`, formatos A3, Legal e em
  milímetros, `.portrait`. O mesmo documento com a mesma data gera os mesmos
  bytes.
- Canvas PDF (etapa 4): opacidade como grupo de transparência, modos de
  mistura, gradientes lineares e radiais em vetor, recorte por diferença,
  `drawImageNine` e `drawAtlas`; sombras, desfoques, filtros de cor,
  `ShaderMask` e `ImageFiltered` rasterizados só no trecho.
- Correção: imagens de widgets (`Image`, `RawImage`) quebravam a geração,
  porque o `RenderImage` descartava a imagem antes da escrita.
- Texto e fontes (etapa 5): fontes embutidas em subset, só as usadas (o
  relatório de exemplo caiu de 469 KB para 49 KB); fontes do `pubspec.yaml`
  carregadas sozinhas, sem `fonts:`; fallback por caractere; itálico e
  negrito sintéticos, sublinhado/sobrelinha/tachado nos cinco estilos, fundo,
  sombra, reticências e `WidgetSpan`; fontes CFF (ícones do `Icon`, CJK do
  Android) em vetor como Type 3, copiáveis; `.ttc` e `PdfFont.file`. Aviso
  quando a fonte do PDF não é a que o Flutter usou para medir.
- Mudança: `PdfFont` não tem mais `weight`. O peso e o itálico vêm do
  arquivo da fonte, como no Flutter. `fonts` do `PdfDocument` passou a ser
  opcional.
