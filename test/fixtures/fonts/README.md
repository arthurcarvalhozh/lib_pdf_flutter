# Fontes de teste

> **O que é:** as fontes que os testes registram no Flutter e na lib
> **Para que serve:** medir e desenhar o texto dos testes com fontes reais, iguais às dos apps
> **Quando consultar:** ao trocar ou acrescentar uma fonte de teste
> **Status:** em uso pelos testes do pacote

| Arquivo | Origem | Licença |
|---|---|---|
| `Montserrat-Regular.ttf`, `-SemiBold.ttf`, `-Bold.ttf` | as mesmas do diagnox e do valvulas | SIL Open Font License 1.1 |
| `DroidSansFallback-subset.ttf` | subset da Droid Sans Fallback Full (pacote `fonts-droid-fallback` do Debian/Ubuntu), só com os caracteres dos rótulos de relatório em chinês do diagnox e do valvulas | Apache 2.0 (Google) |

A Droid Sans Fallback não tem latim: no teste, como nos apps, o latim sai na Montserrat e o chinês nela.

Para refazer o subset com outros caracteres:

```sh
dart run tool/subset_font.dart /usr/share/fonts/truetype/droid/DroidSansFallbackFull.ttf \
  test/fixtures/fonts/DroidSansFallback-subset.ttf caracteres.txt
```
