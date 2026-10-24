"""Renders the Hisplit icon: a coin split along a diagonal on electric blue.

All geometry is in the 108-unit adaptive-icon canvas (safe zone: radius 33).
Writes Android resources, legacy PNGs, a Play Store PNG and a preview sheet.
"""
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = sys.argv[1]  # project root
OUT_PREVIEW = sys.argv[2]  # preview png path

BLUE = (33, 48, 232)
GLOW = (140, 160, 255)
WHITE = (255, 255, 255)
WARM = (255, 179, 122)  # the "You" avatar orange

C = 54.0  # centre
R = 20.5  # coin radius
APART = 1.9  # each half moves this far away from the cut
SLIDE = 3.2  # ...and this far along it, so it reads as a coin broken in two, not a "no" sign


def half_points(upper_left: bool, n=64):
    """Polygon for one half-disc in 108 units, already shifted."""
    a0, a1 = (135, 315) if upper_left else (315, 495)  # degrees, y-down, clockwise
    sign = -1 if upper_left else 1
    u = 1 / math.sqrt(2)
    # away from the cut: (1,1)/√2; along it: (1,-1)/√2 (upper-left half slides up-right)
    dx = sign * APART * u - sign * SLIDE * u
    dy = sign * APART * u + sign * SLIDE * u
    pts = []
    for i in range(n + 1):
        a = math.radians(a0 + (a1 - a0) * i / n)
        pts.append((C + dx + R * math.cos(a), C + dy + R * math.sin(a)))
    return pts


def render(size, mask=None, mono=False):
    """The full 108-canvas artwork at `size` px, 4x supersampled."""
    ss = size * 4
    k = ss / 108.0
    img = Image.new('RGBA', (ss, ss), (0, 0, 0, 0) if mono else BLUE + (255,))
    if not mono:
        # Soft glow from the top right, like the app's blue cards.
        glow = Image.new('L', (ss, ss), 0)
        ImageDraw.Draw(glow).ellipse([ss * 0.55, -ss * 0.45, ss * 1.45, ss * 0.45], fill=150)
        glow = glow.filter(ImageFilter.GaussianBlur(ss * 0.16))
        layer = Image.new('RGBA', (ss, ss), GLOW + (0,))
        layer.putalpha(glow)
        img.alpha_composite(layer)
    d = ImageDraw.Draw(img)
    for upper, colour in ((True, WHITE), (False, WARM)):
        fill = (255, 255, 255, 255 if upper else 150) if mono else colour + (255,)
        d.polygon([(x * k, y * k) for x, y in half_points(upper)], fill=fill)
    img = img.resize((size, size), Image.LANCZOS)
    if mask is not None:
        img.putalpha(ImageChops.multiply(img.getchannel('A'), mask(size)))
    return img


def squircle_mask(size):
    m = Image.new('L', (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size * 4 - 1, size * 4 - 1], radius=int(size * 4 * 0.23), fill=255)
    return m.resize((size, size), Image.LANCZOS)


def circle_mask(size):
    m = Image.new('L', (size * 4, size * 4), 0)
    ImageDraw.Draw(m).ellipse([0, 0, size * 4 - 1, size * 4 - 1], fill=255)
    return m.resize((size, size), Image.LANCZOS)


def legacy(size, mask):
    """Pre-Android-8 icons: the visible 72/108 of the canvas, masked."""
    big = render(int(size * 108 / 72) + 2)
    off = (big.width - size) // 2
    crop = big.crop((off, off, off + size, off + size))
    crop.putalpha(mask(size))
    return crop


res = os.path.join(ROOT, 'android', 'app', 'src', 'main', 'res')
for name, px in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    folder = os.path.join(res, f'mipmap-{name}')
    os.makedirs(folder, exist_ok=True)
    legacy(px, squircle_mask).save(os.path.join(folder, 'ic_launcher.png'))
    legacy(px, circle_mask).save(os.path.join(folder, 'ic_launcher_round.png'))

store = os.path.join(ROOT, 'assets', 'icon')
os.makedirs(store, exist_ok=True)
legacy(512, lambda s: Image.new('L', (s, s), 255)).convert('RGB').save(os.path.join(store, 'play-store-512.png'))
legacy(1024, squircle_mask).save(os.path.join(store, 'hisplit-icon-1024.png'))

# Preview: launcher sizes, round + squircle, themed (mono), dark + light wallpaper.
sheet = Image.new('RGB', (1180, 520), (242, 242, 244))
dark = Image.new('RGB', (1180, 260), (18, 18, 22))
sheet.paste(dark, (0, 260))
x = 40
for s in (192, 144, 96, 48):
    sheet.paste(legacy(s, squircle_mask), (x, 130 - s // 2), legacy(s, squircle_mask))
    sheet.paste(legacy(s, circle_mask), (x, 390 - s // 2), legacy(s, circle_mask))
    x += s + 40
# Themed icon: Android tints the monochrome layer on a pale disc.
mono = render(192, mono=True)
tile = Image.new('RGBA', (192, 192), (0, 0, 0, 0))
ImageDraw.Draw(tile).ellipse([0, 0, 191, 191], fill=(214, 227, 255, 255))
tint = Image.new('RGBA', (192, 192), (24, 47, 112, 255))
tint.putalpha(mono.getchannel('A'))
tile.alpha_composite(tint)
sheet.paste(tile, (x + 20, 34), tile)
sheet.save(OUT_PREVIEW)
print('wrote', OUT_PREVIEW)
