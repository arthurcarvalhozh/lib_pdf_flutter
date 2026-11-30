#!/usr/bin/env python3
"""Compara o que o Android desenhou (tool/android_check.sh) com a referência.

- `visual__<caso>.1.png`: contra a pintura do Flutter (build/visual/<caso>.png),
  com a mesma conta e os mesmos limites do tool/visual_diff.py.
- `teste__<nome>.<página>.png`: contra o Poppler e o Ghostscript, que desenham
  o mesmo PDF. Cada leitor espalha a tinta das linhas finas do seu jeito: as
  imagens são desfocadas, e vale o mais parecido dos dois.
"""
import os
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from visual_diff import compare, load_reference, reduce  # noqa: E402
from PIL import Image, ImageFilter  # noqa: E402

# % de pixels e de blocos. Entre leitores, com o desfoque, o normal é zero, e o limite é apertado para acusar uma palavra
# que sumiu de uma página cheia (0,009 % dos pixels). Medido em 60 páginas sorteadas, com a imagem estragada de propósito:
# acusa a palavra apagada em todas; não vê deslocamento de até 1 ponto, linha fina clara ou sombra suave que some, nem
# texto desbotado numa página quase vazia. Quem cobre esses casos é o grupo `visual`, sem desfoque.
LIMITS = {'visual': (0.5, 1.0), 'teste': (0.005, 0.05)}


def main():
    folder, build = sys.argv[1], sys.argv[2]
    files = sorted(f for f in os.listdir(folder) if f.endswith('.png') and not f.startswith('diff_'))
    with tempfile.TemporaryDirectory() as tmp, ThreadPoolExecutor(os.cpu_count()) as pool:
        results = list(pool.map(lambda f: check(folder, build, tmp, f), files))
    over = 0
    for kind in LIMITS:
        own = [r for r in results if r[0] == kind]
        if not own:
            continue
        worst = sorted(own, key=lambda r: (r[4], r[2]), reverse=True)
        bad = [r for r in own if r[4]]
        over += len(bad)
        print(f'{kind}: {len(own)} páginas, {len(bad)} acima do limite; '
              f'pior: {max(r[2] for r in own):.3f} % de pixels, {max(r[3] for r in own):.2f} % de blocos')
        for r in (bad or worst[:3]):
            print(f'  {r[1]:60} {r[2]:7.3f}/{r[3]:5.2f}{"!" if r[4] else ""}')
    sys.exit(1 if over else 0)


def readers(pdf, page, base):
    subprocess.run(['pdftoppm', '-r', '216', '-png', '-singlefile', '-f', page, '-l', page, pdf, base], check=True)
    subprocess.run(['gs', '-q', '-dNOPAUSE', '-dBATCH', '-dSAFER', '-sDEVICE=png16m', '-r216', '-dTextAlphaBits=4',
                    '-dGraphicsAlphaBits=4', f'-dFirstPage={page}', f'-dLastPage={page}', f'-sOutputFile={base}_gs.png',
                    pdf], check=True)
    images = []
    for f in (f'{base}.png', f'{base}_gs.png'):
        images.append(reduce(Image.open(f).convert('RGB')))
        os.remove(f)
    return images


def blur(radius, *images):
    return [i.filter(ImageFilter.BoxBlur(radius)) for i in images]


def check(folder, build, tmp, file):
    kind, name = file[:-4].split('__', 1)
    name, page = name.rsplit('.', 1)
    if kind == 'visual':
        references = [load_reference(os.path.join(build, 'visual', f'{name}.png'))]
    else:
        references = readers(os.path.join(build, 'pdfs', f'{name}.pdf'), page, os.path.join(tmp, f'{name}.{page}'))
    limit_pixels, limit_blocks = LIMITS[kind]
    drawn = load_reference(os.path.join(folder, file))
    if kind == 'visual':
        pixels, blocks, marked = compare(references[0], drawn)
    else:
        # O desfoque maior é só para a cor dos blocos: um quarto de pixel de diferença na borda de um bloco já passaria.
        results = [(compare(*blur(1, r, drawn)), compare(*blur(4, r, drawn))) for r in references]
        (pixels, _, marked), (_, blocks, _) = min(results, key=lambda c: (c[0][0] / limit_pixels, c[1][1] / limit_blocks))
    over = pixels > limit_pixels or blocks > limit_blocks
    if over:
        marked.save(os.path.join(folder, f'diff_{kind}_{name}.{page}.png'))
    return kind, f'{name}.{page}', pixels, blocks, over


if __name__ == '__main__':
    main()
