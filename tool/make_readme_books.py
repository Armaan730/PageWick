"""Builds the sample PDFs shown in the README pictures.

Openings of public-domain books with coloured title pages, set in the app's
own Literata; a form, partly filled in (test_assets/fillable-form.pdf); and
a few drawn landscapes, to compress. Usage (needs reportlab, pypdf, Pillow):

    python tool/make_readme_books.py assets/fonts <out-dir>

Then draw the screens with tool/readme_screens.dart, and compose them with
tool/make_showcase.py. docs/releasing.md has the steps.
"""
import io
import random
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps
from pypdf import PdfReader, PdfWriter
from reportlab.lib.colors import HexColor
from reportlab.lib.enums import TA_JUSTIFY, TA_CENTER
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import inch
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, Frame, PageTemplate, Paragraph,
                                Spacer, PageBreak)
from reportlab.platypus.flowables import Flowable

FONTS = Path(sys.argv[1])
OUT = Path(sys.argv[2])
OUT.mkdir(parents=True, exist_ok=True)
pdfmetrics.registerFont(TTFont("Lit", str(FONTS / "Literata-Regular.ttf")))
pdfmetrics.registerFont(TTFont("LitB", str(FONTS / "Literata-SemiBold.ttf")))

PAGE = (5.5 * inch, 8.5 * inch)
body = ParagraphStyle("b", fontName="Lit", fontSize=10.5, leading=15.5,
                      alignment=TA_JUSTIFY, firstLineIndent=14)
first = ParagraphStyle("f", parent=body, firstLineIndent=0)
head = ParagraphStyle("h", fontName="LitB", fontSize=17, leading=22,
                      alignment=TA_CENTER, spaceBefore=40, spaceAfter=26)


class Cover(Flowable):
    def __init__(self, title, author, colour, ink="#F4EEDC"):
        super().__init__()
        self.title, self.author = title, author
        self.colour, self.ink = HexColor(colour), HexColor(ink)

    def wrap(self, w, h):
        return 0, 0

    def draw(self):
        c = self.canv
        w, h = PAGE
        c.saveState()
        c.setFillColor(self.colour)
        c.rect(0, 0, w, h, stroke=0, fill=1)
        c.setStrokeColor(self.ink)
        c.setLineWidth(0.8)
        c.rect(0.35 * inch, 0.35 * inch, w - 0.7 * inch, h - 0.7 * inch)
        c.setFillColor(self.ink)
        lines = self.title.split("\n")
        y = h * 0.62
        for line in lines:
            c.setFont("LitB", 30)
            c.drawCentredString(w / 2, y, line)
            y -= 38
        c.setLineWidth(1.2)
        c.line(w / 2 - 30, y + 8, w / 2 + 30, y + 8)
        c.setFont("Lit", 13)
        c.drawCentredString(w / 2, y - 22, self.author)
        c.restoreState()


def book(name, title, author, colour, chapters, paras, extra_pages=0):
    path = OUT / name
    doc = BaseDocTemplate(str(path), pagesize=PAGE, title=title.replace("\n", " "),
                          author=author, leftMargin=0.7 * inch, rightMargin=0.7 * inch,
                          topMargin=0.8 * inch, bottomMargin=0.8 * inch)

    cover = Cover(title, author, colour)

    def number(c, d):
        if d.page == 1:
            cover.canv = c
            cover.draw()
        if d.page > 1:
            c.setFont("Lit", 8.5)
            c.setFillColor(HexColor("#555555"))
            c.drawCentredString(PAGE[0] / 2, 0.45 * inch, str(d.page - 1))

    frame = Frame(doc.leftMargin, doc.bottomMargin, doc.width, doc.height, id="f")
    doc.addPageTemplates([PageTemplate("p", [frame], onPage=number)])
    story = [Spacer(1, 1), PageBreak()]
    for i, ch in enumerate(chapters):
        p = Paragraph(ch, head)
        p.outlineTitle = ch
        story.append(p)
        for j, text in enumerate(paras * (1 + extra_pages)):
            story.append(Paragraph(text, first if j == 0 else body))
        story.append(PageBreak())

    def after(flowable):
        if isinstance(flowable, Paragraph) and getattr(flowable, "outlineTitle", None):
            key = f"c{id(flowable)}"
            doc.canv.bookmarkPage(key)
            doc.canv.addOutlineEntry(flowable.outlineTitle, key, level=0)

    doc.afterFlowable = after
    doc.build(story)
    print(path)


AUSTEN = [
    "It is a truth universally acknowledged, that a single man in possession of a good fortune, must be in want of a wife.",
    "However little known the feelings or views of such a man may be on his first entering a neighbourhood, this truth is so well fixed in the minds of the surrounding families, that he is considered the rightful property of some one or other of their daughters.",
    "“My dear Mr. Bennet,” said his lady to him one day, “have you heard that Netherfield Park is let at last?”",
    "Mr. Bennet replied that he had not.",
    "“But it is,” returned she; “for Mrs. Long has just been here, and she told me all about it.”",
    "Mr. Bennet made no answer.",
    "“Do you not want to know who has taken it?” cried his wife impatiently.",
    "“You want to tell me, and I have no objection to hearing it.”",
    "This was invitation enough.",
    "“Why, my dear, you must know, Mrs. Long says that Netherfield is taken by a young man of large fortune from the north of England; that he came down on Monday in a chaise and four to see the place, and was so much delighted with it, that he agreed with Mr. Morris immediately; that he is to take possession before Michaelmas, and some of his servants are to be in the house by the end of next week.”",
    "“What is his name?”",
    "“Bingley.”",
    "“Is he married or single?”",
    "“Oh! Single, my dear, to be sure! A single man of large fortune; four or five thousand a year. What a fine thing for our girls!”",
]
CARROLL = [
    "Alice was beginning to get very tired of sitting by her sister on the bank, and of having nothing to do: once or twice she had peeped into the book her sister was reading, but it had no pictures or conversations in it, “and what is the use of a book,” thought Alice “without pictures or conversations?”",
    "So she was considering in her own mind (as well as she could, for the hot day made her feel very sleepy and stupid), whether the pleasure of making a daisy-chain would be worth the trouble of getting up and picking the daisies, when suddenly a White Rabbit with pink eyes ran close by her.",
    "There was nothing so very remarkable in that; nor did Alice think it so very much out of the way to hear the Rabbit say to itself, “Oh dear! Oh dear! I shall be late!” (when she thought it over afterwards, it occurred to her that she ought to have wondered at this, but at the time it all seemed quite natural); but when the Rabbit actually took a watch out of its waistcoat-pocket, and looked at it, and then hurried on, Alice started to her feet.",
    "In another moment down went Alice after it, never once considering how in the world she was to get out again.",
    "The rabbit-hole went straight on like a tunnel for some way, and then dipped suddenly down, so suddenly that Alice had not a moment to think about stopping herself before she found herself falling down a very deep well.",
]
SHELLEY = [
    "You will rejoice to hear that no disaster has accompanied the commencement of an enterprise which you have regarded with such evil forebodings. I arrived here yesterday, and my first task is to assure my dear sister of my welfare and increasing confidence in the success of my undertaking.",
    "I am already far north of London, and as I walk in the streets of Petersburgh, I feel a cold northern breeze play upon my cheeks, which braces my nerves and fills me with delight. Do you understand this feeling? This breeze, which has travelled from the regions towards which I am advancing, gives me a foretaste of those icy climes.",
]
WELLS = [
    "The Time Traveller (for so it will be convenient to speak of him) was expounding a recondite matter to us. His grey eyes shone and twinkled, and his usually pale face was flushed and animated. The fire burned brightly, and the soft radiance of the incandescent lights in the lilies of silver caught the bubbles that flashed and passed in our glasses.",
]
MELVILLE = [
    "Call me Ishmael. Some years ago—never mind how long precisely—having little or no money in my purse, and nothing particular to interest me on shore, I thought I would sail about a little and see the watery part of the world. It is a way I have of driving off the spleen and regulating the circulation.",
]
AURELIUS = [
    "From my grandfather Verus I learned good morals and the government of my temper.",
    "From the reputation and remembrance of my father, modesty and a manly character.",
    "From my mother, piety and beneficence, and abstinence, not only from evil deeds, but even from evil thoughts; and further, simplicity in my way of living, far removed from the habits of the rich.",
]
SUNTZU = [
    "Sun Tzu said: The art of war is of vital importance to the State.",
    "It is a matter of life and death, a road either to safety or to ruin. Hence it is a subject of inquiry which on no account can be neglected.",
    "The art of war, then, is governed by five constant factors, to be taken into account in one’s deliberations, when seeking to determine the conditions obtaining in the field.",
]

roman = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"]
book("Pride and Prejudice.pdf", "Pride and\nPrejudice", "Jane Austen", "#29443A",
     [f"Chapter {r}" for r in roman], AUSTEN, 1)
book("Alice in Wonderland.pdf", "Alice in\nWonderland", "Lewis Carroll", "#7A2E2A",
     [f"Chapter {r}" for r in roman[:8]], CARROLL, 2)
book("Frankenstein.pdf", "Frankenstein", "Mary Shelley", "#22303F",
     [f"Letter {r}" for r in roman[:4]] + [f"Chapter {r}" for r in roman[:8]], SHELLEY, 4)
book("The Time Machine.pdf", "The Time\nMachine", "H. G. Wells", "#8A6A22",
     [f"Chapter {r}" for r in roman[:10]], WELLS, 8)
book("Moby Dick.pdf", "Moby Dick", "Herman Melville", "#2E4A5C",
     [f"Chapter {i}" for i in range(1, 13)], MELVILLE, 8)
book("Meditations.pdf", "Meditations", "Marcus Aurelius", "#4B3B5A",
     [f"Book {r}" for r in roman], AURELIUS, 6)
book("The Art of War.pdf", "The Art\nof War", "Sun Tzu", "#5A2A1E",
     [f"Chapter {r}" for r in roman[:12]], SUNTZU, 6)


def landscape(seed, sky_top, sky_low, far, near):
    """Hills at sunset, fading into the distance, with a camera's grain."""
    rnd = random.Random(seed)
    w, h = 2400, 1600
    sky = ImageOps.colorize(Image.linear_gradient("L").resize((w, h)), sky_top, sky_low)
    sun, x = Image.new("L", (w, h), 0), rnd.randint(900, 1500)
    ImageDraw.Draw(sun).ellipse((x - 130, 560, x + 130, 820), fill=255)
    glow = sun.filter(ImageFilter.GaussianBlur(170)).point(lambda v: min(255, v * 3))
    sky.paste("#FFD98A", mask=glow)
    sky.paste("#FFF3D0", mask=sun.filter(ImageFilter.GaussianBlur(3)))
    for i in range(6):
        heights, step = [rnd.randint(-120, 120) for _ in range(5)], 90 + i * 14
        while len(heights) < 600:  # halve each stretch, a little off its middle
            between = [(a + b) / 2 + rnd.uniform(-step, step) for a, b in zip(heights, heights[1:])]
            heights = [v for pair in zip(heights, between) for v in pair] + [heights[-1]]
            step *= 0.5
        base = 800 + i * 135
        ridge = [(k * w / (len(heights) - 1), base + v) for k, v in enumerate(heights)]
        hill = Image.new("L", (w, h), 0)
        ImageDraw.Draw(hill).polygon([(0, h), *ridge, (w, h)], fill=255)
        sky.paste(Image.blend(Image.new("RGB", (1, 1), far), Image.new("RGB", (1, 1), near), i / 5)
                  .resize((w, h)), mask=hill)
    grain = Image.effect_noise((w, h), 16).convert("RGB")
    return ImageChops.add(sky, grain, 1, -128)


def photos(name, pictures):
    pages = []
    for picture in pictures:
        jpeg = io.BytesIO()
        picture.save(jpeg, "JPEG", quality=94)
        pages.append(Image.open(jpeg))
    pages[0].save(OUT / name, save_all=True, append_images=pages[1:], resolution=300, quality=94)
    print(OUT / name)


def form(name):
    writer = PdfWriter(clone_from=PdfReader("test_assets/fillable-form.pdf"))
    writer.update_page_form_field_values(writer.pages[0], {
        "applicant.name": "Elizabeth Bennet",
        "applicant.dob": "28 January 1995",
        "applicant.phone": "01632 960 178",
        "applicant.address": "Longbourn, near Meryton, Hertfordshire",
        "employment": "/Self-employed",
        "pets": "/Yes",
        "moving": "March 2027",
        "rooms": "Two",
    })
    writer.write(OUT / name)
    print(OUT / name)


photos("Holiday photos.pdf", [
    landscape(4, "#2F4C7C", "#F7B98B", "#C98F8C", "#24344A"),
    landscape(8, "#255E74", "#F9D9A0", "#8FB3A6", "#17383A"),
    landscape(15, "#5A3E78", "#FFB27A", "#B87A93", "#2A2140"),
])
form("Rental application.pdf")
