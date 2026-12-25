"""Composes the README showcase pictures: three phones on deep green.

Usage (needs Pillow):

    python tool/make_showcase.py <screenshots-dir> assets/fonts docs/images

<screenshots-dir> holds 1080 x 2400 screenshots named as in the calls at the
bottom (home.png, reader.png, ...). docs/releasing.md has the steps.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAW = Path(sys.argv[1])
FONTS = Path(sys.argv[2])
OUT = Path(sys.argv[3])

W, H = 1600, 940
BG_EDGE = (24, 40, 33)
BG_MID = (44, 70, 59)
HONEY = (248, 199, 105)
INK = (240, 234, 216)
SUB = (196, 205, 196)

title_font = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Bold.ttf"), 30)
sub_font = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Regular.ttf"), 19)


def background():
    # radial gradient from the centre
    small = Image.new("RGB", (160, 94))
    px = small.load()
    for y in range(94):
        for x in range(160):
            dx, dy = (x - 80) / 80, (y - 47) / 47
            t = min(1.0, (dx * dx * 0.7 + dy * dy) ** 0.5)
            px[x, y] = tuple(int(BG_MID[i] + (BG_EDGE[i] - BG_MID[i]) * t) for i in range(3))
    bg = small.resize((W, H), Image.BICUBIC).filter(ImageFilter.GaussianBlur(6))
    # rounded card with a thin honey rule inside
    mask = Image.new("L", (W, H), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, W - 1, H - 1), 36, fill=255)
    card = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    card.paste(bg, (0, 0), mask)
    d = ImageDraw.Draw(card)
    d.rounded_rectangle((14, 14, W - 15, H - 15), 26, outline=HONEY + (120,), width=2)
    return card


def phone(shot_path, screen_h):
    shot = Image.open(shot_path).convert("RGB")
    sw = round(shot.width * screen_h / shot.height)
    shot = shot.resize((sw, screen_h), Image.LANCZOS)
    bezel = 11
    pw, ph = sw + bezel * 2, screen_h + bezel * 2
    body = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    d = ImageDraw.Draw(body)
    d.rounded_rectangle((0, 0, pw - 1, ph - 1), 44, fill=(14, 16, 15, 255),
                        outline=(70, 76, 72, 255), width=2)
    m = Image.new("L", (sw, screen_h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, sw - 1, screen_h - 1), 34, fill=255)
    body.paste(shot, (bezel, bezel), m)
    return body


def compose(items, out_path, screen_h=700, middle_lift=18):
    card = background()
    n = len(items)
    phones = [phone(RAW / f, screen_h) for f, _, _ in items]
    slot = W / n
    for i, (ph, (_, title, sub)) in enumerate(zip(phones, items)):
        cx = int(slot * i + slot / 2)
        # the middle phone sits a little higher
        top = 52 + (0 if (n == 3 and i == 1) else middle_lift)
        x = cx - ph.width // 2
        shadow = Image.new("RGBA", card.size, (0, 0, 0, 0))
        sd = ImageDraw.Draw(shadow)
        sd.rounded_rectangle((x + 6, top + 16, x + ph.width + 6, top + ph.height + 16), 44,
                             fill=(0, 0, 0, 120))
        shadow = shadow.filter(ImageFilter.GaussianBlur(18))
        card.alpha_composite(shadow)
        card.alpha_composite(ph, (x, top))
        d = ImageDraw.Draw(card)
        ty = 52 + middle_lift + ph.height + 26
        d.text((cx, ty), title, font=title_font, fill=INK, anchor="mt")
        d.text((cx, ty + 44), sub, font=sub_font, fill=SUB, anchor="mt")
        if i < n - 1:
            dx = int(slot * (i + 1))
            d.ellipse((dx - 3, ty + 30, dx + 3, ty + 36), fill=HONEY)
    card.save(out_path, optimize=True)
    print(out_path, card.size)


OUT.mkdir(parents=True, exist_ok=True)
compose([
    ("home.png", "Home", "Continue reading, favourites and tools"),
    ("reader.png", "Highlights & notes", "Underline, comment, draw and bookmark"),
    ("night.png", "Night reading", "Dark theme with the Night page colour"),
], OUT / "showcase.png")
compose([
    ("grid.png", "All your PDFs", "First pages, filters, stars and progress"),
    ("organise.png", "Page tools", "Turn, move, copy and delete pages"),
    ("annotations.png", "Every annotation", "In one list, filtered, ready to export"),
], OUT / "showcase-tools.png")
compose([
    ("home-material.png", "Material style", "Six colours, six schemes"),
    ("style-dark.png", "Expressive style", "Seven colours, light, dark or black"),
    ("pagecolour.png", "Page colours", "Normal, Grey, Sepia, Green, Night, Black"),
], OUT / "showcase-styles.png")
