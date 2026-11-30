#!/usr/bin/env python3
"""Gera as imagens de teste em test/fixtures/images/ (desenhos sintéticos).

As oito orientações do EXIF saem da mesma foto: cada arquivo guarda os pixels
girados ao contrário, então todos têm de aparecer iguais à orientação 1.
"""
import os

from PIL import Image, ImageCms, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), '..', 'test', 'fixtures', 'images')
os.makedirs(OUT, exist_ok=True)


def photo(w=96, h=64):
    """Degradê com um canto marcado: dá para ver qualquer giro ou espelho."""
    im = Image.new('RGB', (w, h))
    for y in range(h):
        for x in range(w):
            im.putpixel((x, y), (60 + 150 * x // w, 90 + 120 * y // h, 170 - 100 * x // w))
    d = ImageDraw.Draw(im)
    d.rectangle([6, 6, 30, 20], fill=(229, 57, 53))
    d.polygon([(86, 58), (60, 58), (86, 34)], fill=(253, 216, 53))
    return im


# Transformação que desfaz cada orientação (a que o leitor do EXIF aplica).
UNDO = {
    1: None,
    2: Image.Transpose.FLIP_LEFT_RIGHT,
    3: Image.Transpose.ROTATE_180,
    4: Image.Transpose.FLIP_TOP_BOTTOM,
    5: Image.Transpose.TRANSPOSE,
    6: Image.Transpose.ROTATE_90,
    7: Image.Transpose.TRANSVERSE,
    8: Image.Transpose.ROTATE_270,
}

base = photo()
for orientation, undo in UNDO.items():
    im = base if undo is None else base.transpose(undo)
    exif = Image.Exif()
    exif[0x0112] = orientation
    im.save(os.path.join(OUT, f'foto_{orientation}.jpg'), quality=92, exif=exif)

base.save(os.path.join(OUT, 'foto_progressiva.jpg'), quality=92, progressive=True)
base.convert('L').save(os.path.join(OUT, 'foto_cinza.jpg'), quality=92)
base.convert('CMYK').save(os.path.join(OUT, 'foto_cmyk.jpg'), quality=92)
srgb = ImageCms.ImageCmsProfile(ImageCms.createProfile('sRGB')).tobytes()
base.save(os.path.join(OUT, 'foto_srgb.jpg'), quality=92, icc_profile=srgb)
# Um perfil que não é o sRGB (o conteúdo não importa para a lib).
lab = ImageCms.ImageCmsProfile(ImageCms.createProfile('XYZ')).tobytes()
base.save(os.path.join(OUT, 'foto_outro_perfil.jpg'), quality=92, icc_profile=lab)

# Logo com borda suavizada e fundo transparente, desenhado grande e reduzido.
S = 4
logo = Image.new('RGBA', (120 * S, 40 * S), (0, 0, 0, 0))
d = ImageDraw.Draw(logo)
d.ellipse([2 * S, 2 * S, 38 * S, 38 * S], fill=(30, 136, 229, 255))
d.ellipse([12 * S, 12 * S, 28 * S, 28 * S], fill=(255, 255, 255, 255))
d.rounded_rectangle([46 * S, 8 * S, 116 * S, 18 * S], 4 * S, fill=(229, 57, 53, 255))
d.rounded_rectangle([46 * S, 24 * S, 96 * S, 32 * S], 4 * S, fill=(67, 160, 71, 160))
logo.resize((240, 80), Image.LANCZOS).save(os.path.join(OUT, 'logo.png'))

# Poucas cores, sem transparência: vai como imagem indexada.
flat = Image.new('RGB', (64, 32), (255, 255, 255))
d = ImageDraw.Draw(flat)
d.rectangle([0, 0, 31, 31], fill=(57, 73, 171))
d.rectangle([8, 8, 23, 23], fill=(253, 216, 53))
flat.save(os.path.join(OUT, 'poucas_cores.png'))
