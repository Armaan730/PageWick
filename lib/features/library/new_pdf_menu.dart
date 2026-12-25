import 'package:material_ui/material_ui.dart';

import '../../app/parts/large_app_bar.dart';
import '../../app/parts/pressed_shape.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';

/// The ways to make a new PDF.
enum NewPdf { scan, photos, combine }

/// The New PDF menu: the library fades back and the ways to make a PDF rise
/// out of the button of [dock], which closes it again. Back or a tap beside
/// them closes it too.
///
/// [dock] lies exactly over the library's own, and is told how far the menu
/// is open (0 to 1), so that its button can turn into Close.
Future<NewPdf?> showNewPdfMenu(
  BuildContext context, {
  required bool canScan,
  required Widget Function(BuildContext context, double open) dock,
}) => showGeneralDialog<NewPdf>(
  context: context,
  barrierDismissible: true,
  barrierLabel: AppLocalizations.of(context).newPdfClose,
  barrierColor: Theme.of(context).colorScheme.surface.withValues(alpha: 0.95),
  transitionDuration: MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : Tokens.menuOpen,
  // Each part comes in by itself; the dock is there from the start.
  transitionBuilder: (context, _, _, child) => child,
  pageBuilder: (context, open, _) =>
      _NewPdfMenu(canScan: canScan, dock: dock, open: open),
);

class _NewPdfMenu extends StatelessWidget {
  const _NewPdfMenu({
    required this.canScan,
    required this.dock,
    required this.open,
  });

  final bool canScan;
  final Widget Function(BuildContext context, double open) dock;
  final Animation<double> open;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final decor = PageWickDecor.of(context);
    final parts = [
      Semantics(
        header: true,
        namesRoute: true,
        child: Text(l10n.newPdfTitle, style: largeTitleStyle(context)),
      ),
      // Only with Google Play services (PLAN.md, rule 10).
      if (canScan)
        _Way(
          way: NewPdf.scan,
          icon: Icons.document_scanner_outlined,
          name: l10n.newPdfScan,
          detail: l10n.newPdfScanDetail,
          colour: decor.barMark,
          onColour: decor.onBarMark,
        ),
      _Way(
        way: NewPdf.photos,
        icon: Icons.photo_library_outlined,
        name: l10n.newPdfChoosePhotos,
        detail: l10n.newPdfPhotosDetail,
        colour: scheme.tertiaryContainer,
        onColour: scheme.onTertiaryContainer,
      ),
      _Way(
        way: NewPdf.combine,
        icon: Icons.library_add_outlined,
        name: l10n.newPdfCombine,
        detail: l10n.newPdfCombineDetail,
        colour: scheme.primaryContainer,
        onColour: scheme.onPrimaryContainer,
      ),
    ];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onTap: () => Navigator.of(context).pop(),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            Expanded(
              child: SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.bottomCenter,
                  // Scrolls with very large text, from the button up.
                  child: SingleChildScrollView(
                    reverse: true,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Tokens.space4,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        spacing: Tokens.space2,
                        children: [
                          for (final (i, part) in parts.indexed)
                            _Rising(
                              open: open,
                              // From the button up.
                              turn: parts.length - 1 - i,
                              // A little more room under the title.
                              below: i == 0 ? Tokens.space3 : 0,
                              child: part,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: open,
              builder: (context, _) =>
                  dock(context, Tokens.enterCurve.transform(open.value)),
            ),
          ],
        ),
      ),
    );
  }
}

/// A part of the menu rising out of the button under it, growing as it
/// comes. The nearest ([turn] 0) goes first.
class _Rising extends StatelessWidget {
  const _Rising({
    required this.open,
    required this.turn,
    required this.below,
    required this.child,
  });

  final Animation<double> open;
  final int turn;
  final double below;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final rise = open.drive(
      CurveTween(
        curve: Interval(turn * 0.12, 0.64 + turn * 0.12, curve: Curves.easeOut),
      ),
    );
    return FadeTransition(
      opacity: rise,
      child: SlideTransition(
        position: rise.drive(
          Tween(begin: const Offset(0, 0.6), end: Offset.zero),
        ),
        child: ScaleTransition(
          scale: rise.drive(Tween(begin: 0.7, end: 1)),
          alignment: AlignmentDirectional.bottomEnd.resolve(
            Directionality.of(context),
          ),
          child: Padding(
            padding: EdgeInsets.only(bottom: below),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// One way to make a PDF: a wide pill that closes the menu with it.
class _Way extends StatelessWidget {
  const _Way({
    required this.way,
    required this.icon,
    required this.name,
    required this.detail,
    required this.colour,
    required this.onColour,
  });

  final NewPdf way;
  final IconData icon;
  final String name;
  final String detail;
  final Color colour;
  final Color onColour;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      minimumSize: const Size(64, 64),
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 26, 8),
      backgroundColor: colour,
      foregroundColor: onColour,
      elevation: 6,
      animationDuration: pressDuration(context),
    ).copyWith(shape: pressedShape(BorderRadius.circular(32))),
    onPressed: () => Navigator.of(context).pop(way),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 14,
      children: [
        Icon(icon, size: 26),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 17,
                  height: 20 / 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                detail,
                style: const TextStyle(
                  fontSize: 13,
                  height: 17 / 13,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
