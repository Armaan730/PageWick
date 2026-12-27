"""Composes the README showcase pictures: three phones on a plain card.

Each picture is made twice, for GitHub's light and dark themes, on the grey
GitHub itself uses for code blocks, so it sits in the page like the rest of it.
The README picks one with <picture>, as it does for the logo.

Usage (needs Pillow):

    python tool/make_showcase.py <screenshots-dir> assets/fonts docs/images

<screenshots-dir> holds the screens drawn by tool/readme_screens.dart, whose
status bar is empty; it's drawn here. docs/releasing.md has the steps.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

RAW = Path(sys.argv[1])
FONTS = Path(sys.argv[2])
OUT = Path(sys.argv[3])

W, H = 1600, 1010
SCALE = 2  # drawn at twice the size, then shrunk, for smooth edges

# GitHub's own colours: the card, the title, the line under it, the phone's
# edge and its shadow. The dark names go with logo-dark.svg.
THEMES = {
    "": ("#f6f8fa", "#1f2328", "#59636e", "#0c181a", (31, 35, 40, 60)),
    "-dark": ("#151b23", "#f0f6fc", "#9198a1", "#3d444d", (1, 4, 9, 150)),
}

SCREEN_H, TOP = 770, 62
BEZEL = 9
SCREEN_W = round(SCREEN_H * 1080 / 2400)
PHONE_W = SCREEN_W + BEZEL * 2
GAP = (W - 3 * PHONE_W) / 4  # beside and between the phones


def s(*values):
    return tuple(round(v * SCALE) for v in values)


title_font = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Bold.ttf"), *s(36))
sub_font = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Regular.ttf"), *s(24))
status_font = ImageFont.truetype(str(FONTS / "AtkinsonHyperlegible-Regular.ttf"), *s(12.5))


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


def phone(shot_path, edge):
    shot = Image.open(shot_path).convert("RGB").resize(s(SCREEN_W, SCREEN_H), Image.LANCZOS)
    status_bar(shot)
    body = Image.new("RGBA", s(PHONE_W, SCREEN_H + BEZEL * 2), (0, 0, 0, 0))
    ImageDraw.Draw(body).rounded_rectangle(
        (0, 0, body.width - 1, body.height - 1), *s(38), fill="#0c181a", outline=edge, width=round(1.5 * SCALE)
    )
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, shot.width - 1, shot.height - 1), *s(29), fill=255
    )
    body.paste(shot, s(BEZEL, BEZEL), mask)
    return body


def compose(items, name):
    for suffix, (back, ink, sub_ink, edge, shade) in THEMES.items():
        card = Image.new("RGBA", s(W, H), back)
        for i, (shot, title, sub) in enumerate(items):
            x = GAP + i * (PHONE_W + GAP)
            shadow = Image.new("RGBA", card.size, shade[:3] + (0,))
            ImageDraw.Draw(shadow).rounded_rectangle(
                s(x + 4, TOP + 14, x + PHONE_W - 4, TOP + SCREEN_H + 26), *s(38), fill=shade
            )
            card.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(16 * SCALE)))
            card.alpha_composite(phone(RAW / shot, edge), s(x, TOP))
            d = ImageDraw.Draw(card)
            centre, below = x + PHONE_W / 2, TOP + SCREEN_H + BEZEL * 2 + 62
            d.text(s(centre, below), title, font=title_font, fill=ink, anchor="ms")
            d.text(s(centre, below + 43), sub, font=sub_font, fill=sub_ink, anchor="ms")

        mask = Image.new("L", card.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, card.width - 1, card.height - 1), *s(24), fill=255)
        card.putalpha(mask)
        card = card.resize((W, H), Image.LANCZOS)
        out_path = OUT / f"{name}{suffix}.png"
        card.save(out_path, optimize=True)
        print(out_path, card.size, out_path.stat().st_size // 1000, "KB")


OUT.mkdir(parents=True, exist_ok=True)
compose([
    ("home.png", "Home", "Carry on where you stopped"),
    ("reader.png", "Highlights and notes", "Mark, comment and draw"),
    ("night.png", "Night reading", "Dark theme, dark pages"),
], "showcase")
compose([
    ("home-material.png", "Material style", "Six colours, six schemes"),
    ("style-dark.png", "Expressive style", "Seven colours"),
    ("pagecolour.png", "Page colours", "Normal, Sepia, Night, Black"),
], "showcase-styles")
compose([
    ("contents.png", "Contents", "Opens at the chapter you're in"),
    ("grid.png", "All your PDFs", "First pages, stars, progress"),
    ("annotations.png", "Every annotation", "In one list, ready to export"),
], "showcase-library")
compose([
    ("form.png", "Fill in forms", "Type, tick, choose and sign"),
    ("organise.png", "Page tools", "Turn, move, copy, delete"),
    ("compress.png", "Smaller PDFs", "Compare before you save"),
], "showcase-tools")
