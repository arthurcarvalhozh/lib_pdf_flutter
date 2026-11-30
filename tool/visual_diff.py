#!/usr/bin/env python3
"""Compara os PDFs da lib com a pintura do Flutter (etapa 4).

Os testes `test/canvas_visual_test.dart`, `test/text_visual_test.dart`
e `test/widgets_test.dart` gravam, para cada caso, `<caso>.png` (a pintura do
Flutter, 3 pixels por ponto) e `<caso>.pdf` (a mesma pintura pela lib) em
build/visual/. Este script rasteriza cada PDF com os leitores disponíveis
(Poppler e Ghostscript), na resolução do PNG, reduz as duas imagens à metade e
conta os pixels que diferem.

A redução tira o ruído de grade de cada rasterizador: o Skia arredonda a
linha de base do texto para o pixel e posiciona os glifos em quartos de
pixel, o que muda o cinza das hastes finas sem nada estar fora do lugar.

Um pixel só conta como diferente se nenhum vizinho a até 1 pixel dele, na
imagem do leitor, chega perto da cor do Flutter: isso perdoa a suavização das
bordas, que cada rasterizador faz do seu jeito, e acusa formas, cores ou
posições erradas.

A cor clara que falta (o fundo de uma linha da tabela, uma sombra) não passa
da tolerância por pixel. Por isso a conta é feita também com a cor média de
blocos de pixels, em que o ruído das bordas se dilui e a tolerância é pequena.

Uso: python3 tool/visual_diff.py [pasta] [--limite 0.5]
Sai com código 1 se algum caso passar de um dos limites (% de pixels e de
blocos). Grava build/visual/diff_<caso>_<leitor>.png com os pixels acusados em
vermelho e os blocos em laranja.
"""
import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile

from PIL import Image, ImageChops, ImageFilter

TOLERANCE = 48  # diferença máxima por canal, de 0 a 255
BLOCK = 4  # lado do bloco, em pixels da comparação
BLOCK_TOLERANCE = 10  # diferença máxima por canal da cor média do bloco


def render_poppler(pdf, out_png, dpi):
    base = out_png[:-4]
    subprocess.run(['pdftoppm', '-r', str(dpi), '-png', '-singlefile', pdf, base], check=True)


def render_ghostscript(pdf, out_png, dpi):
    subprocess.run(
        ['gs', '-q', '-dNOPAUSE', '-dBATCH', '-dSAFER', '-sDEVICE=png16m', f'-r{dpi}',
         '-dTextAlphaBits=4', '-dGraphicsAlphaBits=4', f'-sOutputFile={out_png}', pdf],
        check=True,
    )


RENDERERS = {'poppler': ('pdftoppm', render_poppler), 'ghostscript': ('gs', render_ghostscript)}


def reduce(image):
    return image.resize((max(1, image.width // 2), max(1, image.height // 2)), Image.BOX)


def load_reference(path):
    ref = Image.open(path).convert('RGBA')
    white = Image.new('RGBA', ref.size, (255, 255, 255, 255))
    return reduce(Image.alpha_composite(white, ref).convert('RGB'))


def dpi_of(pdf, png):
    """A resolução em que o PNG foi feito, pelo tamanho da página do PDF."""
    with open(pdf, 'rb') as f:
        box = re.search(rb'/MediaBox \[0 0 ([\d.]+) ', f.read())
    with Image.open(png) as image:
        return round(72 * image.width / float(box.group(1)), 3)


def outside(ref, out, tolerance):
    """Os pixels de [ref] que nenhum vizinho em [out] tem."""
    low = out.filter(ImageFilter.MinFilter(3))
    high = out.filter(ImageFilter.MaxFilter(3))
    # Quanto o Flutter fica fora da faixa [mínimo, máximo] da vizinhança.
    above = ImageChops.subtract(ref, high)
    below = ImageChops.subtract(low, ref)
    worst = ImageChops.lighter(above, below)
    r, g, b = worst.split()
    worst = ImageChops.lighter(ImageChops.lighter(r, g), b)
    return worst.point(lambda v: 255 if v > tolerance else 0)


def compare(ref, out):
    w, h = min(ref.width, out.width), min(ref.height, out.height)
    ref, out = ref.crop((0, 0, w, h)), out.crop((0, 0, w, h))
    bad = outside(ref, out, TOLERANCE)
    blocks = (max(1, w // BLOCK), max(1, h // BLOCK))
    tint = outside(ref.resize(blocks, Image.BOX), out.resize(blocks, Image.BOX), BLOCK_TOLERANCE)
    marked = ref.copy()
    marked.paste((255, 170, 0), mask=tint.resize((w, h), Image.NEAREST))
    marked.paste((255, 0, 0), mask=bad)
    return percent(bad), percent(tint), marked


def percent(mask):
    return 100.0 * mask.histogram()[255] / (mask.width * mask.height)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('folder', nargs='?', default='build/visual')
    parser.add_argument('--limite', type=float, default=0.5, help='%% máximo de pixels diferentes por caso')
    parser.add_argument('--limite-bloco', type=float, default=1.0, help='%% máximo de blocos diferentes por caso')
    args = parser.parse_args()

    renderers = {name: fn for name, (exe, fn) in RENDERERS.items() if shutil.which(exe)}
    if not renderers:
        sys.exit('nenhum leitor encontrado (pdftoppm ou gs)')
    cases = sorted(f[:-4] for f in os.listdir(args.folder) if f.endswith('.pdf'))
    if not cases:
        sys.exit(f'nenhum PDF em {args.folder}: rode antes o flutter test test/canvas_visual_test.dart')

    failed = False
    width = max(map(len, cases))
    print(f'{"caso":{width}} ' + ' '.join(f'{n:>14}' for n in renderers) + '   (% de pixels / % de blocos)')
    with tempfile.TemporaryDirectory() as tmp:
        for case in cases:
            ref = load_reference(os.path.join(args.folder, case + '.png'))
            dpi = dpi_of(os.path.join(args.folder, case + '.pdf'), os.path.join(args.folder, case + '.png'))
            cells = []
            for name, render in renderers.items():
                out_png = os.path.join(tmp, f'{case}_{name}.png')
                render(os.path.join(args.folder, case + '.pdf'), out_png, dpi)
                pixels, blocks, marked = compare(ref, reduce(Image.open(out_png).convert('RGB')))
                marked.save(os.path.join(args.folder, f'diff_{case}_{name}.png'))
                reduce(Image.open(out_png).convert('RGB')).save(os.path.join(args.folder, f'render_{case}_{name}.png'))
                over = pixels > args.limite or blocks > args.limite_bloco
                failed |= over
                cells.append(f'{pixels:7.3f}/{blocks:5.2f}{"!" if over else " "}')
            print(f'{case:{width}} ' + ' '.join(cells))
    if failed:
        print(f'\nCasos marcados com ! passaram de {args.limite} % ou {args.limite_bloco} %. Veja os diff_*.png em {args.folder}.')
        sys.exit(1)


if __name__ == '__main__':
    main()
