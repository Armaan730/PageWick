"""Makes the bundled Literata fonts (assets/fonts/) from Google's variable font.

Literata is a serif made for reading on screens. PageWick shows the page
colours with the Regular; the SemiBold is for the README's sample books
(tool/make_readme_books.py). The variable font is about 1 MB, so this cuts two
static instances and keeps Latin characters only (about 70 KB each). Other
scripts fall back to the system font.

    pip install fonttools
    curl -L -o Literata.ttf "https://github.com/google/fonts/raw/main/ofl/literata/Literata%5Bopsz%2Cwght%5D.ttf"
    python tool/make_fonts.py Literata.ttf assets/fonts

Licence: SIL Open Font License 1.1 (assets/licenses/fonts/literata.txt).
"""
import sys

from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools import subset

src, outdir = sys.argv[1], sys.argv[2]
# Latin, Latin-1, Latin Extended-A, punctuation, currency, a few symbols.
unicodes = (list(range(0x20, 0x7F)) + list(range(0xA0, 0x180)) +
            list(range(0x2000, 0x2070)) + list(range(0x20A0, 0x20C0)) +
            [0x2122, 0x2190, 0x2192, 0x2212, 0xFB01, 0xFB02])
for name, wght, opsz in [('Literata-Regular', 400, 16), ('Literata-SemiBold', 600, 24)]:
    font = TTFont(src)
    inst = instantiateVariableFont(font, {'wght': wght, 'opsz': opsz})
    opts = subset.Options()
    opts.layout_features = ['kern', 'liga', 'calt', 'ccmp', 'locl', 'mark', 'mkmk', 'lnum', 'tnum', 'onum', 'pnum']
    opts.name_IDs = ['*']
    opts.notdef_outline = True
    opts.drop_tables += ['DSIG']
    s = subset.Subsetter(opts)
    s.populate(unicodes=unicodes)
    s.subset(inst)
    path = f'{outdir}/{name}.ttf'
    inst.save(path)
    print(path)
