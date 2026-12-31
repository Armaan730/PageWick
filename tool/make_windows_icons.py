"""Makes the Windows app's icon font (assets/fonts/WindowsIcons.ttf) and the
names for it (lib/app/windows_icons.dart).

Windows 11's own icons, from Microsoft's Fluent UI System Icons. Their Flutter
package has every icon there is and would add 1.4 MB to the Android app, so
this takes only the ones listed here (a few KB). To add one, add a line to
ICONS and run it again; the names are at https://aka.ms/fluentui-system-icons.

    pip install fonttools
    curl -L -o icons.tar.gz https://pub.dev/api/archives/fluentui_system_icons-1.1.273.tar.gz
    mkdir icons && tar xzf icons.tar.gz -C icons
    python tool/make_windows_icons.py icons
    dart format lib/app/windows_icons.dart

Licence: MIT (assets/licenses/fonts/fluent-icons.txt).
"""
import re
import shutil
import sys

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

# Our name: Microsoft's. "_f" at the end is the filled one.
ICONS = dict(
    accent='paint_brush', add='add', addPdf='document_add', addPhotos='image_add',
    back='arrow_left', backup='archive',
    book='book_open', bookmark='bookmark', bookmarkFilled='bookmark_f', bug='bug',
    check='checkmark', chevronDown='chevron_down', chevronRight='chevron_right',
    chevronUp='chevron_up', clear='dismiss', code='code', combine='document_multiple',
    comment='comment', compare='arrow_bidirectional_left_right', compress='arrow_minimize',
    copies='document_copy', copy='copy', crop='crop',
    date='calendar', delete='delete', display='brightness_high',
    download='arrow_download', dragHandle='re_order_dots_vertical',
    eraser='eraser', extract='document_split_hint',
    filter='filter', fitPage='page_fit', fitWidth='arrow_autofit_width',
    folder='folder', folderFilled='folder_f', form='form', grid='grid',
    highlight='highlight', history='history', home='home', homeFilled='home_f',
    info='info', initials='text_font', licence='document_text', list='apps_list_detail',
    lock='lock_closed', log='document_bullet_list', more='more_horizontal',
    move='folder_arrow_right', movePages='arrow_swap', news='sparkle', note='note', notOpened='mail_unread',
    notOpenedFilled='mail_unread_f', onePage='document_one_page', open='folder_open',
    organise='slide_grid', pageColour='color', pdf='document_pdf',
    pdfFilled='document_pdf_f', pen='edit', photos='image', pin='pin',
    pinFilled='pin_f', print='print', privacy='shield', recognise='scan_text', redo='arrow_redo',
    remove='subtract_circle', restore='arrow_reset', rotate='arrow_rotate_clockwise',
    search='search', selectAll='select_all_on', settings='settings',
    settingsFilled='settings_f', share='share', sidePanel='panel_left',
    sign='signature', sort='arrow_sort', star='star', starFilled='star_f',
    strike='text_strikethrough', subtract='subtract', text='text_t', theme='dark_theme',
    tick='checkbox_checked', twoPages='book_open', underline='text_underline',
    undo='arrow_undo', up='arrow_up', update='arrow_sync',
)

src = sys.argv[1]
names = open(f'{src}/lib/src/fluent_icons.dart', encoding='utf8').read()
fonts = {s: TTFont(f'{src}/lib/fonts/FluentSystemIcons-{s}.ttf') for s in ('Regular', 'Filled')}
regular = fonts['Regular']

glyphs, widths, cmap, lines = {'.notdef': TTGlyphPen(None).glyph()}, {'.notdef': (0, 0)}, {}, []
for i, (ours, theirs) in enumerate(sorted(ICONS.items())):
    style = 'Filled' if theirs.endswith('_f') else 'Regular'
    theirs = theirs.removesuffix('_f') + '_20_' + style.lower()
    code = int(re.search(rf'\b{theirs} = IconData\((\d+)', names)[1])
    font = fonts[style]
    glyph = font.getBestCmap()[code]
    pen = TTGlyphPen(None)
    font.getGlyphSet()[glyph].draw(pen)
    glyphs[ours], widths[ours], cmap[0xE000 + i] = pen.glyph(), font['hmtx'][glyph], ours
    lines.append(f'  static const {ours} = IconData(0x{0xE000 + i:X}, fontFamily: _font);')

build = FontBuilder(regular['head'].unitsPerEm, isTTF=True)
build.setupGlyphOrder(list(glyphs))
build.setupCharacterMap(cmap)
build.setupGlyf(glyphs)
build.setupHorizontalMetrics(widths)
hhea = regular['hhea']
build.setupHorizontalHeader(ascent=hhea.ascent, descent=hhea.descent)
build.setupNameTable(dict(familyName='WindowsIcons', styleName='Regular'))
build.setupOS2(sTypoAscender=hhea.ascent, sTypoDescender=hhea.descent, usWinAscent=hhea.ascent, usWinDescent=-hhea.descent)
build.setupPost()
build.save('assets/fonts/WindowsIcons.ttf')
shutil.copy(f'{src}/LICENSE', 'assets/licenses/fonts/fluent-icons.txt')

open('lib/app/windows_icons.dart', 'w', encoding='utf8', newline='\n').write(f'''import 'package:material_ui/material_ui.dart';

/// Windows 11's icons, for the Windows app. Written by
/// tool/make_windows_icons.py; add an icon there, not here.
abstract final class WindowsIcons {{
  static const _font = 'WindowsIcons';

{chr(10).join(lines)}
}}
''')
