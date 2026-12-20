"""Builds test PDFs for PageWick into the directory given as argv[1].

Add --large to also build large/book-1000.pdf (git-ignored) for the
scrolling performance test.
"""
import sys
from pathlib import Path

from pypdf import PdfReader, PdfWriter
from reportlab.lib.pagesizes import A4, landscape
from reportlab.pdfgen import canvas

out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)

# 1) Long document: 120 pages, a contents page with links, a web link, one
#    landscape page, and a two-level outline (table of contents).
long_pdf = out / "field-guide-120.pdf"
c = canvas.Canvas(str(long_pdf), pagesize=A4)
W, H = A4
c.setTitle("Field guide (test)")
# page -> (title, level). Level 1 entries nest under the level 0 entry before them.
outline = {
    1: ("Introduction", 0),
    10: ("Part 1: Basics", 0),
    12: ("1.1 Getting started", 1),
    20: ("1.2 Reading", 1),
    42: ("Part 2: Practice", 0),
    50: ("2.1 Exercises", 1),
    77: ("Part 3: Reference", 0),
    120: ("Appendix", 0),
}
for n in range(1, 121):
    size = landscape(A4) if n == 7 else A4
    c.setPageSize(size)
    w, h = size
    c.bookmarkPage(f"p{n}")
    if n in outline:
        title, level = outline[n]
        c.addOutlineEntry(title, f"p{n}", level=level)
    c.setFont("Helvetica-Bold", 28)
    c.drawString(56, h - 90, f"Chapter page {n}")
    c.setFont("Helvetica", 12)
    if n == 1:
        c.drawString(56, h - 130, "Contents (tap a line to jump):")
        for i, target in enumerate([10, 42, 77, 120]):
            y = h - 160 - i * 26
            c.setFillColorRGB(0.1, 0.3, 0.7)
            c.drawString(72, y, f"Go to page {target}")
            c.linkAbsolute("", f"p{target}", (68, y - 6, 260, y + 16))
        c.setFillColorRGB(0.1, 0.3, 0.7)
        c.drawString(72, h - 290, "Visit example.com (web link)")
        c.linkURL("https://example.com", (68, h - 296, 300, h - 274), relative=0)
        c.setFillColorRGB(0, 0, 0)
    if n == 7:
        c.drawString(56, h - 130, "This page is landscape.")
    for line in range(28):
        c.drawString(56, h - 170 - line * 20 - (180 if n == 1 else 0), f"Line {line + 1} of sample text on page {n}." if h - 170 - line * 20 - (180 if n == 1 else 0) > 60 else "")
    c.setFont("Helvetica", 10)
    c.drawCentredString(w / 2, 30, f"{n}")
    c.showPage()
c.save()

# 2) Password-protected copy (password: xpdf123)
writer = PdfWriter()
reader = PdfReader(str(long_pdf))
for page in reader.pages[:5]:
    writer.add_page(page)
writer.encrypt(user_password="xpdf123", owner_password="owner456", algorithm="RC4-128")
with open(out / "locked-xpdf123.pdf", "wb") as f:
    writer.write(f)

# 2b) Printing turned off by the author: opens without a password (only an
#     owner password), but its permissions leave out printing. Copying stays on.
from pypdf.constants import UserAccessPermissions as Perm

writer = PdfWriter()
for page in reader.pages[:3]:
    writer.add_page(page)
writer.encrypt(
    user_password="",
    owner_password="owner456",
    algorithm="RC4-128",
    permissions_flag=Perm.all() & ~Perm.PRINT & ~Perm.PRINT_TO_REPRESENTATION,
)
with open(out / "no-printing.pdf", "wb") as f:
    writer.write(f)

# 2b') Copying turned off by the author: opens without a password, but its
#      permissions leave out copying text. Printing stays on, so the two
#      samples catch a viewer that mixes up the two permission bits.
writer = PdfWriter()
for page in reader.pages[:3]:
    writer.add_page(page)
writer.encrypt(
    user_password="",
    owner_password="owner456",
    algorithm="RC4-128",
    permissions_flag=Perm.all() & ~Perm.EXTRACT,
)
with open(out / "no-copying.pdf", "wb") as f:
    writer.write(f)

# 2c) Annotating turned off by the author: opens without a password, but its
#     permissions leave out adding or changing annotations (Phase 11's export).
writer = PdfWriter()
for page in reader.pages[:2]:
    writer.add_page(page)
writer.encrypt(
    user_password="",
    owner_password="owner456",
    algorithm="RC4-128",
    permissions_flag=Perm.all() & ~Perm.ADD_OR_MODIFY,
)
with open(out / "no-annotating.pdf", "wb") as f:
    writer.write(f)

# 2c') Changing the document turned off by the author: opens without a
#      password, but its permissions leave out changing its contents, so a
#      searchable copy (Phase 12, an invisible text layer) can't be written.
writer = PdfWriter()
for page in reader.pages[:2]:
    writer.add_page(page)
writer.encrypt(
    user_password="",
    owner_password="owner456",
    algorithm="RC4-128",
    permissions_flag=Perm.all() & ~Perm.MODIFY,
)
with open(out / "no-changes.pdf", "wb") as f:
    writer.write(f)

# 2d) A page whose visible box doesn't start at 0,0: page 2 cropped by 50 pt
#     on the left and 60 pt at the bottom. Viewers measure from the crop box's
#     corner, PDF annotations from the page's own origin.
from pypdf.generic import RectangleObject

writer = PdfWriter()
writer.add_page(reader.pages[1])
writer.pages[0].cropbox = RectangleObject([50, 60, 545, 780])
with open(out / "cropped-box.pdf", "wb") as f:
    writer.write(f)

# 3) Damaged: a truncated PDF and a text file renamed to .pdf
data = long_pdf.read_bytes()
(out / "damaged.pdf").write_bytes(data[:2000])
(out / "not-really-a.pdf").write_text("This is a plain text file pretending to be a PDF.\n")

# 4) "Scanned": pages that are only pictures of text, with no text layer, so
#    search and copy have nothing to work with (the OCR case, Phase 12).
from PIL import Image, ImageDraw
from reportlab.lib.utils import ImageReader

scanned = canvas.Canvas(str(out / "scanned-2.pdf"), pagesize=A4)
for n in (1, 2):
    img = Image.new("L", (1240, 1754), 245)  # A4 at 150 dpi, slightly grey paper
    draw = ImageDraw.Draw(img)
    draw.text((120, 120), f"Scanned page {n}", fill=20)
    for line in range(40):
        draw.text((120, 200 + line * 36), f"This line is part of a picture, not text ({n}.{line + 1}).", fill=40)
    scanned.drawImage(ImageReader(img), 0, 0, width=W, height=H)
    scanned.showPage()
scanned.save()

# 4b) "Scanned" with readable text, for text recognition (Phase 12): page 1
#     upright, page 2 stored sideways (turned a quarter anticlockwise) with a
#     /Rotate of 90 that shows it upright, as a phone scan often is, and
#     page 3 blank paper. Pillow's built-in font at 28 px is about 13 pt.
from PIL import ImageFont

font = ImageFont.load_default(size=28)
heading = ImageFont.load_default(size=44)
ocr_lines = [
    "The river survey began at the old stone bridge.",
    "Water samples were taken every two hundred metres,",
    "and the depth was measured at noon each day.",
    "Results for week 3: 14 samples, average depth 1.8 m.",
    "Invoice 2026-12-08 total 1,234.50",
]


def scan_page(title, sideways=False, blank=False):
    img = Image.new("L", (1240, 1754), 245)
    if not blank:
        draw = ImageDraw.Draw(img)
        draw.text((120, 140), title, font=heading, fill=25)
        for i, line in enumerate(ocr_lines):
            draw.text((120, 260 + i * 56), line, font=font, fill=30)
    if sideways:
        img = img.rotate(90, expand=True)  # anticlockwise
    return img


ocr_pdf = out / "scanned-text.pdf"
c = canvas.Canvas(str(ocr_pdf), pagesize=A4)
for img, size in [
    (scan_page("Survey notes"), A4),
    (scan_page("Turned page", sideways=True), landscape(A4)),
    (scan_page("", blank=True), A4),
]:
    c.setPageSize(size)
    c.drawImage(ImageReader(img), 0, 0, width=size[0], height=size[1])
    c.showPage()
c.save()
writer = PdfWriter(clone_from=str(ocr_pdf))
writer.pages[1].rotate(90)
writer.write(str(ocr_pdf))

# 4b2) Part typed, part scanned: pages 1 and 3 are ordinary text, page 2 is a
#      scan and page 4 a scan stored sideways, as when a signed or photographed
#      page is put into a typed document.
c = canvas.Canvas(str(out / "part-scanned.pdf"), pagesize=A4)
for n, scan in [
    (1, None),
    (2, (scan_page("Site visit"), A4)),
    (3, None),
    (4, (scan_page("Signed form", sideways=True), landscape(A4))),
]:
    if scan:
        img, size = scan
        c.setPageSize(size)
        c.drawImage(ImageReader(img), 0, 0, width=size[0], height=size[1])
    else:
        c.setPageSize(A4)
        c.setFont("Helvetica-Bold", 24)
        c.drawString(56, H - 90, f"Typed page {n}")
        c.setFont("Helvetica", 12)
        for line in range(12):
            c.drawString(56, H - 130 - line * 20, f"Line {line + 1} of the typed report on page {n}.")
    c.showPage()
c.save()
writer = PdfWriter(clone_from=str(out / "part-scanned.pdf"))
writer.pages[3].rotate(90)
writer.write(str(out / "part-scanned.pdf"))

# 4c) Text stored turned on the page, for underlines and strikethroughs: pages
#     1 to 3 are stored a quarter turn anticlockwise, upside down and a quarter
#     turn clockwise, each with the /Rotate that shows it upright. Page 4 is
#     ordinary text with a label running up its margin, and page 5 ordinary
#     text with a /Rotate of 90, so it's shown on its side.
turned_pdf = out / "turned-text.pdf"
c = canvas.Canvas(str(turned_pdf), pagesize=A4)


def turned_page(title, lines=6):
    c.setFont("Helvetica-Bold", 24)
    c.drawString(56, H - 90, title)
    c.setFont("Helvetica", 14)
    for line in range(lines):
        c.drawString(56, H - 140 - line * 28, f"Line {line + 1} of text that reads upright once the page is turned.")


for title, size, move, angle in [
    ("Stored anticlockwise", (H, W), (H, 0), 90),
    ("Stored upside down", (W, H), (W, H), 180),
    ("Stored clockwise", (H, W), (0, W), -90),
]:
    c.setPageSize(size)
    c.translate(*move)
    c.rotate(angle)
    turned_page(title)
    c.showPage()
c.setPageSize(A4)
turned_page("A label up the margin")
c.saveState()
c.translate(36, 300)
c.rotate(90)
c.drawString(0, 0, "Label running up the margin")
c.restoreState()
c.showPage()
turned_page("Shown on its side")
c.showPage()
c.save()
writer = PdfWriter(clone_from=str(turned_pdf))
for index, angle in [(0, 90), (1, 180), (2, 270), (4, 90)]:
    writer.pages[index].rotate(angle)
writer.write(str(turned_pdf))

# Two PDFs for Sign. "form.pdf" is a form to sign: page 1 has signature and
# date lines, page 2 the same but stored sideways with the /Rotate that shows
# it upright, and page 3 a CropBox that hides a margin, so its corner isn't at
# 0, 0. "signed-digitally.pdf" has one field with a (made-up) certificate
# signature and one still empty.
from pypdf.generic import (
    ArrayObject,
    ByteStringObject,
    DictionaryObject,
    NameObject,
    NumberObject,
    TextStringObject,
)

form_pdf = out / "form.pdf"


def form_page(c, title):
    c.setFont("Helvetica-Bold", 20)
    c.drawString(72, H - 100, title)
    c.setFont("Helvetica", 12)
    c.drawString(72, H - 140, "By signing below, both sides agree to the clauses above.")
    for y, who in [(300, "Tenant"), (180, "Landlord")]:
        c.line(72, y, 300, y)
        c.line(360, y, 520, y)
        c.setFont("Helvetica", 10)
        c.drawString(72, y - 14, who)
        c.drawString(360, y - 14, "Date")


c = canvas.Canvas(str(form_pdf), pagesize=A4)
form_page(c, "Rental agreement")
c.showPage()
c.setPageSize((H, W))
c.translate(H, 0)
c.rotate(90)
form_page(c, "Stored sideways")
c.showPage()
c.setPageSize(A4)
form_page(c, "Cropped margins")
c.showPage()
c.save()
writer = PdfWriter(clone_from=str(form_pdf))
writer.pages[1].rotate(90)
writer.pages[2].cropbox.lower_left = (40, 60)
writer.pages[2].cropbox.upper_right = (W - 40, H - 60)
writer.write(str(form_pdf))

signed_pdf = out / "signed-digitally.pdf"
c = canvas.Canvas(str(signed_pdf), pagesize=A4)
form_page(c, "Signed with a certificate")
c.showPage()
c.save()
writer = PdfWriter(clone_from=str(signed_pdf))
fields = ArrayObject()
for name, signed in [("Tenant", True), ("Landlord", False)]:
    field = DictionaryObject({
        NameObject("/Type"): NameObject("/Annot"),
        NameObject("/Subtype"): NameObject("/Widget"),
        NameObject("/FT"): NameObject("/Sig"),
        NameObject("/T"): TextStringObject(name),
        NameObject("/Rect"): ArrayObject([NumberObject(0)] * 4),
        NameObject("/F"): NumberObject(132),
    })
    if signed:
        field[NameObject("/V")] = writer._add_object(DictionaryObject({
            NameObject("/Type"): NameObject("/Sig"),
            NameObject("/Filter"): NameObject("/Adobe.PPKLite"),
            NameObject("/SubFilter"): NameObject("/adbe.pkcs7.detached"),
            NameObject("/ByteRange"): ArrayObject([NumberObject(0)] * 4),
            NameObject("/Contents"): ByteStringObject(bytes(range(32))),
        }))
    fields.append(writer._add_object(field))
writer.pages[0][NameObject("/Annots")] = fields
writer._root_object[NameObject("/AcroForm")] = DictionaryObject({
    NameObject("/Fields"): fields,
    NameObject("/SigFlags"): NumberObject(3),
})
writer.write(str(signed_pdf))

# 4) With --large: a 1000-page book for the scrolling test
#    (integration_test/perf_test.dart). Goes in large/, which git ignores.
if "--large" in sys.argv:
    (out / "large").mkdir(exist_ok=True)
    c = canvas.Canvas(str(out / "large" / "book-1000.pdf"), pagesize=A4)
    w, h = A4
    for n in range(1, 1001):
        c.setFont("Helvetica-Bold", 20)
        c.drawString(56, h - 80, f"Page {n}")
        c.setFont("Helvetica", 10)
        for line in range(55):
            c.drawString(56, h - 110 - line * 13,
                         f"{n}.{line + 1}  The quick brown fox jumps over the lazy dog, again and again, to fill the page.")
        c.showPage()
    c.save()

for p in sorted(out.iterdir()):
    print(p.name, p.stat().st_size)
