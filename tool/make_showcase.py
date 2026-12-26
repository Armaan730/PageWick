"""Composes the README showcase pictures: three phones on sea teal.

A wick runs behind the phones, and its flame lights the background. It has
burnt a little further in each picture, so it goes down the README the way it
goes through a book.

Usage (needs Pillow):

    python tool/make_showcase.py <screenshots-dir> assets/fonts docs/images

<screenshots-dir> holds the screens drawn by tool/readme_screens.dart, whose
status bar is empty; it's drawn here. docs/releasing.md has the steps.
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAW = Path(sys.argv[1])
FONTS = Path(sys.argv[2])
OUT = Path(sys.argv[3])

W, H = 1600, 1010
SCALE = 2  # drawn at twice the size, then shrunk, for smooth edges

# The icon's colours (tool/make_icon.py), and the app's flame (tokens.dart).
TEAL = (13, 105, 111)
TEAL_LIT = (62, 150, 141)
HONEY = (255, 207, 92)
FLAME = (255, 155, 74)
UNBURNT = (79, 154, 158)
WHITE = (255, 255, 255)
SUB = (205, 228, 228)

SCREEN_H, TOP = 770, 62
BEZEL = 9
SCREEN_W = round(SCREEN_H * 1080 / 2400)
PHONE_W = SCREEN_W + BEZEL * 2
GAP = (W - 3 * PHONE_W) / 4  # beside and between the phones
WICK_Y = TOP + 470


def s(*values):
    return tuple(round(v * SCALE) for v in values)


title_font = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Bold.ttf"), *s(36))
sub_font = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Regular.ttf"), *s(24))
status_font = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Regular.ttf"), *s(12.5))


def lit(x, y):
    """The background: sea teal, lighter towards the flame at [x], [y]."""
    small = Image.new("RGB", (W // 8, H // 8))
    small.putdata([
        tuple(
            round(a + (b - a) * math.exp(-(((i * 8 - x) / 420) ** 2 + ((j * 8 - y) / 420) ** 2)))
            for a, b in zip(TEAL, TEAL_LIT)
        )
        for j in range(small.height)
        for i in range(small.width)
    ])
    return small.resize(s(W, H), Image.BICUBIC).convert("RGBA")


def cubic(p0, p1, p2, p3, steps=24):
    for i in range(steps + 1):
        t = i / steps
        u = 1 - t
        yield tuple(
            u**3 * a + 3 * u * u * t * b + 3 * u * t * t * c + t**3 * d
            for a, b, c, d in zip(p0, p1, p2, p3)
        )


def draw_wick(d, burnt_to):
    """The wick of lib/app/parts/wick.dart, right across the picture."""
    size = 4.2  # its size in the app, enlarged
    y, wave, rise, thick = WICK_Y, 9 * size, 3.2 * size, 4 * size

    def dot(x, dy, colour):
        a, b = x * SCALE, (y + dy) * SCALE
        r = thick * SCALE / 2
        d.ellipse((a - r, b - r, a + r, b + r), fill=colour)

    for x in range(round(burnt_to + 16 * size), W + 40, 2):
        dot(x, 0, UNBURNT)
    x = burnt_to
    while x > -40:
        dot(x, rise * math.sin(math.pi * (burnt_to - x) / wave), HONEY)
        x -= 0.5
    # The flame, as the app draws it.
    points, at = [], (0, 5)
    for a, b, c in (
        ((-5, 0), (-7, -3.4), (-7, -6.6)),
        ((0, -4.4), (4.6, -6.6), (5.6, -12.4)),
        ((5, 3), (8.4, 7.6), (8.4, 12.4)),
        ((0, 3.6), (-2.6, 6.6), (-7, 6.6)),
    ):
        ends = [(at[0] + dx, at[1] + dy) for dx, dy in (a, b, c)]
        points += cubic(at, *ends)
        at = ends[2]
    ox, oy = burnt_to + 4 * size, y + 3 * size
    d.polygon([s(ox + px * size, oy + py * size) for px, py in points], fill=FLAME)


def status_bar(shot):
    """The time, Wi-Fi and battery, dark or light to suit the screen."""
    d = ImageDraw.Draw(shot)
    k = shot.width / 412  # the app's own pixels
    dark = sum(shot.getpixel((round(150 * k), round(12 * k)))) > 300
    ink = (18, 28, 24) if dark else (255, 255, 255)
    y = 13 * k
    d.text((20 * k, y), "9:30", font=status_font, fill=ink, anchor="lm")
    x = shot.width - 22 * k
    d.rounded_rectangle((x - 21 * k, y - 5 * k, x, y + 5 * k), 3 * k, fill=ink)
    d.rounded_rectangle((x + 1 * k, y - 2 * k, x + 2.6 * k, y + 2 * k), 0.8 * k, fill=ink)
    x, y = x - 34 * k, y + 5.5 * k
    for r in (12, 8, 4):  # Wi-Fi: two arcs and a dot
        box = (x - r * k, y - r * k, x + r * k, y + r * k)
        if r == 4:
            d.pieslice(box, 225, 315, fill=ink)
        else:
            d.arc(box, 225, 315, fill=ink, width=round(2 * k))


def phone(shot_path):
    shot = Image.open(shot_path).convert("RGB").resize(s(SCREEN_W, SCREEN_H), Image.LANCZOS)
    status_bar(shot)
    body = Image.new("RGBA", s(PHONE_W, SCREEN_H + BEZEL * 2), (0, 0, 0, 0))
    ImageDraw.Draw(body).rounded_rectangle(
        (0, 0, body.width - 1, body.height - 1), *s(38), fill=(12, 24, 26, 255)
    )
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, shot.width - 1, shot.height - 1), *s(29), fill=255
    )
    body.paste(shot, s(BEZEL, BEZEL), mask)
    return body


def compose(items, out_path, flame_in):
    """[flame_in] is the space the flame stands in: 0 left of the first phone,
    3 right of the last."""
    burnt_to = flame_in * (PHONE_W + GAP) + GAP / 2 - 18
    card = lit(burnt_to + 18, WICK_Y - 20)
    draw_wick(ImageDraw.Draw(card), burnt_to)

    for i, (name, title, sub) in enumerate(items):
        x = GAP + i * (PHONE_W + GAP)
        body = phone(RAW / name)
        shadow = Image.new("RGBA", card.size, (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rounded_rectangle(
            s(x + 4, TOP + 18, x + PHONE_W - 4, TOP + SCREEN_H + 30), *s(38), fill=(2, 34, 38, 130)
        )
        card.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(16 * SCALE)))
        card.alpha_composite(body, s(x, TOP))
        d = ImageDraw.Draw(card)
        centre, below = x + PHONE_W / 2, TOP + SCREEN_H + BEZEL * 2 + 62
        d.text(s(centre, below), title, font=title_font, fill=WHITE, anchor="ms")
        d.text(s(centre, below + 43), sub, font=sub_font, fill=SUB, anchor="ms")

    mask = Image.new("L", card.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, card.width - 1, card.height - 1), *s(44), fill=255)
    card.putalpha(mask)
    card = card.resize((W, H), Image.LANCZOS)
    card.save(out_path, optimize=True)
    print(out_path, card.size, out_path.stat().st_size // 1000, "KB")


OUT.mkdir(parents=True, exist_ok=True)
compose([
    ("home.png", "Home", "Carry on where you stopped"),
    ("reader.png", "Highlights and notes", "Mark, comment and draw"),
    ("night.png", "Night reading", "Dark theme, dark pages"),
], OUT / "showcase.png", flame_in=0)
compose([
    ("home-material.png", "Material style", "Six colours, six schemes"),
    ("style-dark.png", "Expressive style", "Seven colours"),
    ("pagecolour.png", "Page colours", "Normal, Sepia, Night, Black"),
], OUT / "showcase-styles.png", flame_in=1)
compose([
    ("contents.png", "Contents", "Opens at the chapter you're in"),
    ("grid.png", "All your PDFs", "First pages, stars, progress"),
    ("annotations.png", "Every annotation", "In one list, ready to export"),
], OUT / "showcase-library.png", flame_in=2)
compose([
    ("form.png", "Fill in forms", "Type, tick, choose and sign"),
    ("organise.png", "Page tools", "Turn, move, copy, delete"),
    ("compress.png", "Smaller PDFs", "Compare before you save"),
], OUT / "showcase-tools.png", flame_in=3)
