import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/page_colour.dart';

/// The colour of what's drawn over a page to work on it: a form's fields,
/// the frame round a signature. It lies on the page, not on the app's own
/// colours, so it follows [page] rather than light and dark mode.
Color pageMark(BuildContext context, PageColour page) {
  final decor = PageWickDecor.of(context);
  return page.isDark ? decor.darkPageMark : decor.pageMark;
}
