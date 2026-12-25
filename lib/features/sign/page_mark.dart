import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';
import '../../app/theme/tokens.dart';

/// The blue that marks a field to fill in, the colour forms use in most
/// apps (Chrome, Acrobat).
const fieldBlue = Color(0xFF1B5FB8);

/// The colour of what's drawn over a page to work on it: a form's fields,
/// the frame round a signature. It lies on the page, not on the app's own
/// colours, so it follows [page] rather than light and dark mode: the same
/// blue in the styles with fixed bars, and a green where bars float.
Color pageMark(BuildContext context, PageColour page) {
  if (!PageWickDecor.of(context).floatingBars) return fieldBlue;
  return page.isDark
      ? ExpressivePalette.greenDark.primary
      : ExpressivePalette.greenLight.primary;
}
