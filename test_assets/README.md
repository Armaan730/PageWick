# Sample corpus

Small, synthetic PDFs that are safe to commit. Regenerate them with:

```
python tool/make_test_pdfs.py test_assets
```

The script needs `reportlab` and `pypdf` (`pip install reportlab pypdf`).

| File | What it tests |
|---|---|
| `field-guide-120.pdf` | Long document (120 pages). Page 1 has internal links to pages 10, 42, 77 and 120 and a web link to example.com. Page 7 is landscape (mixed page sizes). Has a two-level outline (table of contents). |
| `locked-xpdf123.pdf` | Encrypted (RC4-128). User password `xpdf123`, owner password `owner456`. 5 pages. |
| `no-changes.pdf` | Opens without a password, but its permissions forbid changing it (owner password `owner456`, RC4-128). 2 pages. For refusing to write into it. |
| `no-annotating.pdf` | Opens without a password, but its author turned off adding annotations (owner password `owner456`). 3 pages. Export annotated copy says it isn't allowed. |
| `cropped-box.pdf` | Page 2 of the field guide with a crop box of [50 60 545 780] inside its A4 media box: positions measured from the visible corner must be shifted back when written into the file. 1 page. |
| `no-printing.pdf` | Opens without a password, but its author turned printing off (owner password `owner456`; copying is still allowed). 3 pages. Print says it isn't allowed. |
| `no-copying.pdf` | Opens without a password, but its author turned copying text off (owner password `owner456`; printing is still allowed). 3 pages. Selected text offers Highlight but not Copy or Share. |
| `damaged.pdf` | The first 2000 bytes of a real PDF (truncated / corrupt). |
| `not-really-a.pdf` | A plain text file with a `.pdf` name. |
| `scanned-2.pdf` | Two pages that are only pictures of text, with no text layer (like a scan): search shows the "scanned PDF" message. |
| `scanned-text.pdf` | Three scanned pages with readable text, for text recognition: page 1 upright, page 2 stored sideways with a /Rotate of 90 (shown upright), page 3 blank. |
| `form.pdf` | A form to sign. Page 1 is upright, page 2 stored sideways (shown upright), and page 3 has a CropBox that hides a margin, so its corner isn't at 0, 0. |
| `signed-digitally.pdf` | One signature field already signed (with made-up contents, not a real certificate) and one still empty. For the warning before adding a drawn signature. |
| `tricky-form.pdf` | A form with what trips form fillers up: Yes and No tick boxes sharing one name, a text field shown on both pages, text fields with a character limit (on the box, or on the field above it), one that doesn't scroll, a list that takes several choices, a drop-down with a typed-in value, small tick boxes side by side, a signature box that's signed already, and a field on each of pages 3 to 5, stored turned by 90, 180 and 270 degrees. |
| `fillable-form.pdf` | A form with every kind of field: text (one with a tooltip label, one multiline), round buttons, tick boxes, a drop-down with a blank first choice, a list, a read-only field, an empty signature field and a date; page 2 has one more text field. |
| `form-no-filling.pdf` | A short form whose permissions forbid filling in and changes (owner password `owner456`, none to open). |
| `xfa-form.pdf` | An XFA-only form: no ordinary fields, so PageWick offers *Type on the page*. |
| `part-scanned.pdf` | Typed and scanned pages together: pages 1 and 3 have text, page 2 is a scan and page 4 a scan stored sideways (shown upright). Recognise text is offered on pages 2 and 4, and reads only those. |
| `pictures.pdf` | Pictures of every kind among gradients and text, for making a PDF smaller: a photo used on both pages, one with see-through edges, one inside a form, one with a see-through colour, two with one bit per pixel (one a stencil) and an inline one. Only the first three can become smaller. |
| `turned-text.pdf` | Text stored turned, for underlines: pages 1 to 3 are stored a quarter turn anticlockwise, upside down and a quarter turn clockwise, each with the /Rotate that shows it upright. Page 4 has a label up its margin; page 5 is ordinary text shown on its side. |

## Still missing (from PLAN.md Phase 0, step 8)

- A small, ordinary text PDF from a real-world source
- Mixed page sizes beyond the one landscape page
- Hindi and Arabic that may be committed (the current ones embed Windows fonts, so they live in `private/`; see `tool/script-samples/`)
- A 200 MB+ file → `test_assets/large/` (gitignored)
- Your own PDFs → `test_assets/private/` (gitignored)

## Putting them on the emulator

```
adb push test_assets/field-guide-120.pdf /sdcard/Download/
```

In Git Bash, set `MSYS_NO_PATHCONV=1` first, or Git Bash rewrites `/sdcard/...` into a Windows path.
