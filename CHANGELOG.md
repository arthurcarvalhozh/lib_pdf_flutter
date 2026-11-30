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
- Imagens, SVG e QR (etapa 6): a lib espera imagens, SVGs e `FutureBuilder`s
  carregarem (`loadTimeout`); JPEG sem decodificar, com a rotação do EXIF;
  PNG e afins em cinza, indexados ou RGB, comprimidos fora da isolate da
  interface; `SvgPicture` em vetor sem depender do `flutter_svg`; `QrImageView`
  em vetor; gradientes com transparência em vetor; `drawPicture` rasterizado.
- Paginação (etapa 7): a quebra cai entre linhas de texto, linhas de tabela e
  filhos de `Column`, em qualquer profundidade; título fica com o que vem
  depois; bloco maior que a página quebra em vez de dar erro. `RepeatOnEachPage`,
  `PageBreak`, `KeepWithNext`, `SinglePage`, e `header`/`footer` por página com
  número e total (`PdfPageInfo`). `KeepTogether` vale em qualquer nível.
- Mudança: `PdfDocument.pages` é `List<PdfSection>` (`MultiPage` ou
  `SinglePage`).
- Desempenho: o que está fora da página não é mais calculado nem escrito. Uma
  tabela de 1.000 linhas (24 páginas) pinta em 0,3 s em vez de 7 s.
- `tool/aot_check.sh` e job `aot` no CI: gera um PDF com a lib compilada em AOT.
  Os avisos de camada não dependem mais do nome da classe, que o `--obfuscate`
  troca.
- Correções: junta de traço (miter) saía chanfrada; raio de `RRect` maior que
  o lado; forma de alfa 0 saía preta no Ghostscript.
