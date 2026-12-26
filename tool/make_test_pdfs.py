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
    BooleanObject,
    ByteStringObject,
    DecodedStreamObject,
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

# Four PDFs for Fill in a form. "fillable-form.pdf" has every kind of field:
# text (one with several lines, one read-only and already filled), a group
# of round buttons, tick boxes, a list to choose from, a box to choose from
# that stays open, and an empty signature field; page 2 has one more text
# field. "xfa-form.pdf" says it's an Adobe XFA form that needs Adobe to draw
# it. "form-no-filling.pdf" is the first one with filling in turned off.
fill_pdf = out / "fillable-form.pdf"
c = canvas.Canvas(str(fill_pdf), pagesize=A4)
c.setTitle("Rental application (test)")
form = c.acroForm


def label(x, y, text, size=10, bold=False):
    c.setFont("Helvetica-Bold" if bold else "Helvetica", size)
    c.drawString(x, y, text)


label(72, H - 90, "Rental application", 20, bold=True)
label(72, H - 112, "Fill in every part. We reply within five working days.")
label(72, H - 150, "1. About you", 12, bold=True)
label(72, H - 172, "Full name")
form.textfield(name="applicant.name", tooltip="Full name", x=72, y=H - 200,
               width=450, height=22, borderStyle="underlined", fontSize=11)
label(72, H - 220, "Date of birth")
form.textfield(name="applicant.dob", tooltip="Date of birth", x=72, y=H - 248,
               width=200, height=22, borderStyle="underlined", fontSize=11)
label(322, H - 220, "Phone")
form.textfield(name="applicant.phone", x=322, y=H - 248, width=200, height=22,
               borderStyle="underlined", fontSize=11, maxlen=15)
label(72, H - 268, "Current address")
form.textfield(name="applicant.address", tooltip="Current address", x=72,
               y=H - 330, width=450, height=56, borderStyle="underlined",
               fontSize=11, fieldFlags="multiline")
label(72, H - 370, "2. Your situation", 12, bold=True)
label(72, H - 392, "Employment")
for i, job in enumerate(["Employed", "Self-employed", "Student"]):
    form.radio(name="employment", tooltip="Employment", value=job,
               selected=False, x=72 + i * 150, y=H - 420, size=14,
               buttonStyle="circle", shape="circle")
    label(92 + i * 150, H - 416, job)
for i, (name, text) in enumerate([("pets", "I have pets"), ("smoke", "I smoke")]):
    form.checkbox(name=name, tooltip=text, x=72 + i * 150, y=H - 448, size=14,
                  buttonStyle="check", checked=False)
    label(92 + i * 150, H - 444, text)
label(72, H - 474, "Moving in")
# A blank first choice, as many forms have, for nothing chosen yet.
form.choice(name="moving", tooltip="Moving in", value=" ", x=72, y=H - 502,
            width=200, height=22, fieldFlags="combo",
            options=[" ", "January 2027", "February 2027", "March 2027",
                     "Not sure yet"])
label(322, H - 474, "Rooms")
form.listbox(name="rooms", tooltip="Rooms", value="One", x=322, y=H - 540,
             width=120, height=60, options=["One", "Two", "Three"])
label(72, H - 520, "Reference")
form.textfield(name="reference", tooltip="Reference", value="R-1042", x=72,
               y=H - 548, width=150, height=22, borderStyle="underlined",
               fontSize=11, fieldFlags="readOnly")
label(72, H - 590, "3. Signature", 12, bold=True)
label(72, H - 672, "Signature")
label(352, H - 672, "Date")
form.textfield(name="date", tooltip="Date", x=352, y=H - 660, width=170,
               height=22, borderStyle="underlined", fontSize=11)
c.showPage()
label(72, H - 90, "Anything else", 16, bold=True)
form.textfield(name="notes", tooltip="Anything else we should know",
               x=72, y=H - 220, width=450, height=110, borderStyle="underlined",
               fontSize=11, fieldFlags="multiline")
c.showPage()
c.save()
writer = PdfWriter(clone_from=str(fill_pdf))
signature = writer._add_object(DictionaryObject({
    NameObject("/Type"): NameObject("/Annot"),
    NameObject("/Subtype"): NameObject("/Widget"),
    NameObject("/FT"): NameObject("/Sig"),
    NameObject("/T"): TextStringObject("signature"),
    NameObject("/TU"): TextStringObject("Signature"),
    NameObject("/Rect"): ArrayObject(
        [NumberObject(72), NumberObject(H - 660), NumberObject(300), NumberObject(H - 600)]),
    NameObject("/F"): NumberObject(4),
    NameObject("/P"): writer.pages[0].indirect_reference,
}))
writer.pages[0][NameObject("/Annots")].append(signature)
writer._root_object["/AcroForm"][NameObject("/Fields")].append(signature)
writer.write(str(fill_pdf))

writer = PdfWriter(clone_from=str(fill_pdf))
writer.encrypt(
    user_password="",
    owner_password="owner456",
    algorithm="RC4-128",
    permissions_flag=Perm.all() & ~Perm.ADD_OR_MODIFY & ~Perm.FILL_FORM_FIELDS,
)
with open(out / "form-no-filling.pdf", "wb") as f:
    writer.write(f)

# "tricky-form.pdf": what trips a form filler up. Two tick boxes sharing a
# name (Yes and No), one text field shown on both pages, text fields that
# take only so many characters (the limit on the box, on the field above it,
# or by what fits), a list that takes several choices, a box to type or
# choose in, small tick boxes side by side, a signature box that's signed
# already, and a field on each of three pages stored turned.
writer = PdfWriter()
for turn in (0, 0, 90, 180, 270):
    writer.add_blank_page(612, 792)
    writer.pages[-1][NameObject("/Rotate")] = NumberObject(turn)
helvetica = writer._add_object(DictionaryObject({
    NameObject("/Type"): NameObject("/Font"),
    NameObject("/Subtype"): NameObject("/Type1"),
    NameObject("/BaseFont"): NameObject("/Helvetica"),
}))
fonts = DictionaryObject({NameObject("/Helv"): helvetica})
text_style = {NameObject("/DA"): TextStringObject("/Helv 12 Tf 0 g")}
tricky_fields = ArrayObject()
tricky_annots = [ArrayObject() for _ in writer.pages]


def look(data):
    stream = DecodedStreamObject()
    stream.set_data(data)
    stream.update({
        NameObject("/Type"): NameObject("/XObject"),
        NameObject("/Subtype"): NameObject("/Form"),
        NameObject("/BBox"): ArrayObject([NumberObject(n) for n in (0, 0, 100, 20)]),
        NameObject("/Resources"): DictionaryObject({NameObject("/Font"): fonts}),
    })
    return writer._add_object(stream)


def box(page, x, y, extra, w=100, h=20, parent=None):
    entry = DictionaryObject({
        NameObject("/Type"): NameObject("/Annot"),
        NameObject("/Subtype"): NameObject("/Widget"),
        NameObject("/Rect"): ArrayObject(
            [NumberObject(n) for n in (x, y, x + w, y + h)]),
        NameObject("/F"): NumberObject(4),
        NameObject("/P"): writer.pages[page].indirect_reference,
    })
    if parent is not None:
        entry[NameObject("/Parent")] = parent
    entry.update({NameObject(key): value for key, value in extra.items()})
    ref = writer._add_object(entry)
    tricky_annots[page].append(ref)
    if parent is None:
        tricky_fields.append(ref)
    else:
        parent.get_object()[NameObject("/Kids")].append(ref)
    return ref


def field(name, extra):
    entry = DictionaryObject({
        NameObject("/T"): TextStringObject(name),
        NameObject("/Kids"): ArrayObject(),
    })
    entry.update({NameObject(key): value for key, value in extra.items()})
    ref = writer._add_object(entry)
    tricky_fields.append(ref)
    return ref


def ticks(on):
    return {
        "/AS": NameObject("/Off"),
        "/AP": DictionaryObject({NameObject("/N"): DictionaryObject({
            NameObject("/" + on): look(b"0 0 10 10 re f"),
            NameObject("/Off"): look(b""),
        })}),
    }


def text(name, **extra):
    return {"/T": TextStringObject(name), "/FT": NameObject("/Tx"),
            **text_style, **{"/" + key: value for key, value in extra.items()}}


answer = field("answer", {"/FT": NameObject("/Btn"), "/V": NameObject("/Off")})
for i, value in enumerate(["Yes", "No"]):
    box(0, 72 + i * 100, 700, ticks(value), w=12, h=12, parent=answer)
name = field("name", {"/FT": NameObject("/Tx"), "/V": TextStringObject("Old"),
                      **text_style})
for page in (0, 1):
    box(page, 72, 650, {"/AP": DictionaryObject({NameObject("/N"): look(
        b"/Tx BMC BT /Helv 12 Tf 2 5 Td (Old) Tj ET EMC")})}, parent=name)
box(0, 72, 600, text("short", MaxLen=NumberObject(5)))
code = field("code", {"/FT": NameObject("/Tx"), "/MaxLen": NumberObject(4),
                      **text_style})
for page in (0, 1):
    box(page, 72, 560, {}, parent=code)
person = field("person", {})
box(0, 72, 530, text("city"), parent=person)
box(0, 222, 530, text("fits", Ff=NumberObject(1 << 23)), w=40)
box(0, 72, 480, {
    "/T": TextStringObject("many"), "/FT": NameObject("/Ch"),
    "/Ff": NumberObject(1 << 21), "/V": TextStringObject("One"),
    "/I": ArrayObject([NumberObject(0)]),
    "/Opt": ArrayObject([TextStringObject(n) for n in ("One", "Two", "Three")]),
    **text_style}, h=44)
box(0, 72, 430, {
    "/T": TextStringObject("other"), "/FT": NameObject("/Ch"),
    "/Ff": NumberObject((1 << 17) | (1 << 18)),
    "/V": TextStringObject("My own"),
    "/Opt": ArrayObject([TextStringObject(n) for n in ("One", "Two")]),
    **text_style})
for i in range(3):
    box(0, 72 + i * 14, 400, {"/T": TextStringObject(f"day{i + 1}"),
                              "/FT": NameObject("/Btn"),
                              "/V": NameObject("/Off"), **ticks("On")},
        w=10, h=10)
box(0, 72, 340, {
    "/T": TextStringObject("landlord"), "/FT": NameObject("/Sig"),
    "/V": writer._add_object(DictionaryObject({
        NameObject("/Type"): NameObject("/Sig"),
        NameObject("/Filter"): NameObject("/Adobe.PPKLite"),
        NameObject("/Contents"): TextStringObject("not a real signature"),
    }))}, h=40)
# Pages stored turned: the boxes are tall where the page is on its side.
for page in (2, 3, 4):
    w, h = (100, 40) if page == 3 else (40, 100)
    box(page, 200, 400, text(f"turned{page * 90 - 90}"), w=w, h=h)
for page in range(5):
    writer.pages[page][NameObject("/Annots")] = tricky_annots[page]
writer._root_object[NameObject("/AcroForm")] = writer._add_object(DictionaryObject({
    NameObject("/Fields"): tricky_fields,
    NameObject("/DR"): DictionaryObject({NameObject("/Font"): fonts}),
    **text_style,
}))
writer.write(str(out / "tricky-form.pdf"))

xfa_pdf = out / "xfa-form.pdf"
c = canvas.Canvas(str(xfa_pdf), pagesize=A4)
label(72, H - 100, "Please wait...", 16, bold=True)
label(72, H - 124, "If this message is not replaced, your PDF viewer can't show this form.")
c.showPage()
c.save()
writer = PdfWriter(clone_from=str(xfa_pdf))
writer._root_object[NameObject("/AcroForm")] = DictionaryObject({
    NameObject("/Fields"): ArrayObject(),
    NameObject("/XFA"): writer._add_object(DecodedStreamObject()),
})
writer._root_object[NameObject("/NeedsRendering")] = BooleanObject(True)
writer.write(str(xfa_pdf))

# 3z) Pictures of every kind among gradients and text, for making a PDF
#     smaller (image_shrinker_test.dart). Only three can become a smaller
#     JPEG; the rest must stay as they are.
import io
import zlib

from PIL import Image, ImageDraw, ImageFilter
from reportlab.lib import colors
from reportlab.lib.utils import ImageReader
from pypdf.generic import (ArrayObject, BooleanObject, DictionaryObject, NameObject,
                           NumberObject, StreamObject)


def photo(w, h, seed):
    im = Image.merge("RGB", (Image.linear_gradient("L").resize((w, h)),
                             Image.radial_gradient("L").resize((w, h)),
                             Image.linear_gradient("L").rotate(90).resize((w, h))))
    d = ImageDraw.Draw(im)
    for i in range(12):
        x, y, r = (i * 397 + seed * 131) % w, (i * 611 + seed * 77) % h, w // (5 + i % 6)
        d.ellipse((x - r, y - r, x + r, y + r),
                  fill=((i * 53 + 40) % 256, i * 97 % 256, (i * 151 + 90) % 256))
    return im.filter(ImageFilter.GaussianBlur(1.5))


def as_jpeg(im):
    data = io.BytesIO()
    im.save(data, "JPEG", quality=92)
    data.seek(0)
    return ImageReader(data)


pictures_pdf = out / "pictures.pdf"
c = canvas.Canvas(str(pictures_pdf), pagesize=A4, pageCompression=1)
shared = as_jpeg(photo(500, 400, 1))
c.linearGradient(0, H, W, H - 120, (colors.HexColor("#1f5d46"), colors.HexColor("#ffcf5a")))
label(56, H - 70, "Pictures", 24, bold=True)
c.drawImage(shared, 56, 620, 125, 100)  # 288 dots per inch; larger on page 2
soft = photo(400, 400, 3).convert("RGBA")
soft.putalpha(Image.radial_gradient("L").resize((400, 400)).point(lambda v: 255 - v))
c.drawImage(ImageReader(soft), 220, 620, 100, 100, mask="auto")
c.beginForm("frame")
c.rect(0, 0, 220, 170)
c.drawImage(as_jpeg(photo(400, 300, 4)), 10, 10, 200, 150)
c.endForm()
c.saveState()
c.translate(360, 620)
c.scale(0.5, 0.5)
c.doForm("frame")
c.restoreState()
c.drawImage(ImageReader(photo(200, 200, 5)), 56, 480, 50, 50, mask=[0, 90, 0, 255, 0, 255])
c.drawInlineImage(photo(40, 40, 6), 220, 480, 40, 40)
label(56, 440, "Words under the pictures.")
c.bookmarkPage("one")
c.addOutlineEntry("Small", "one")
c.showPage()
c.drawImage(shared, 56, 520, 250, 200)
label(56, 480, "The same picture, larger.")
c.bookmarkPage("two")
c.addOutlineEntry("Large", "two")
c.showPage()
c.save()
# One bit per pixel, as a picture and as a stencil for a colour.
writer = PdfWriter(clone_from=str(pictures_pdf))
page = writer.pages[0]
dots = photo(400, 400, 7).convert("L").point(lambda v: 255 * (v > 120)).convert("1")
for name, stencil in (("Bits", False), ("Stencil", True)):
    image = StreamObject()
    image._data = zlib.compress(dots.tobytes() + (b"\0" if stencil else b""))
    image.update({NameObject(k): v for k, v in {
        "/Type": NameObject("/XObject"), "/Subtype": NameObject("/Image"),
        "/Width": NumberObject(400), "/Height": NumberObject(400),
        "/BitsPerComponent": NumberObject(1), "/Filter": NameObject("/FlateDecode"),
        **({"/ImageMask": BooleanObject(True)} if stencil else {"/ColorSpace": NameObject("/DeviceGray")}),
    }.items()})
    page["/Resources"]["/XObject"][NameObject("/" + name)] = writer._add_object(image)
more = StreamObject()
more._data = b"q 50 0 0 50 300 480 cm /Bits Do Q q .1 .4 .8 rg 50 0 0 50 380 480 cm /Stencil Do Q"
page[NameObject("/Contents")] = ArrayObject([page.raw_get("/Contents"), writer._add_object(more)])
writer.write(str(pictures_pdf))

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
