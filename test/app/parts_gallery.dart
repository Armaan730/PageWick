import 'package:material_ui/material_ui.dart';
import 'package:pagewick/app/parts/floating_dock.dart';
import 'package:pagewick/app/parts/grouped_row.dart';
import 'package:pagewick/app/parts/joined_buttons.dart';
import 'package:pagewick/app/parts/shape_badge.dart';
import 'package:pagewick/app/parts/wick.dart';
import 'package:pagewick/app/theme/app_theme.dart';
import 'package:pagewick/app/theme/tokens.dart';

/// Every shared part on one screen, for `parts_test.dart` and for looking at
/// on a phone:
///
///     flutter run -t test/app/parts_gallery.dart
///
/// Not part of PageWick itself.
void main() => runApp(const _GalleryApp());

class _GalleryApp extends StatefulWidget {
  const _GalleryApp();

  @override
  State<_GalleryApp> createState() => _GalleryAppState();
}

class _GalleryAppState extends State<_GalleryApp> {
  AppStyle _style = AppStyle.expressive;
  String _mode = 'Light';

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(
      _style,
      _mode == 'Light' ? Brightness.light : Brightness.dark,
      black: _mode == 'Black',
    ),
    home: PartsGallery(
      style: _style,
      mode: _mode,
      onStyle: (style) => setState(() => _style = style),
      onMode: (mode) => setState(() => _mode = mode),
    ),
  );
}

class PartsGallery extends StatefulWidget {
  const PartsGallery({
    super.key,
    this.style = AppStyle.expressive,
    this.mode = 'Light',
    this.onStyle,
    this.onMode,
  });

  final AppStyle style;
  final String mode;
  final ValueChanged<AppStyle>? onStyle;
  final ValueChanged<String>? onMode;

  @override
  State<PartsGallery> createState() => _PartsGalleryState();
}

class _PartsGalleryState extends State<PartsGallery> {
  String _list = 'Recent';
  String _tool = 'Pen';
  bool _drawing = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final decor = PageWickDecor.of(context);
    const gap = SizedBox(height: Tokens.space4);
    return Scaffold(
      backgroundColor: decor.readerBackdrop,
      body: Stack(
        children: [
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
              children: [
                JoinedButtons(
                  fill: true,
                  choices: const [
                    (AppStyle.blotter, 'Desk blotter'),
                    (AppStyle.material, 'Material'),
                    (AppStyle.expressive, 'Expressive'),
                  ],
                  chosen: widget.style,
                  onChosen: widget.onStyle ?? (_) {},
                ),
                gap,
                JoinedButtons(
                  fill: true,
                  choices: const [
                    ('Light', 'Light'),
                    ('Dark', 'Dark'),
                    ('Black', 'Black'),
                  ],
                  chosen: widget.mode,
                  onChosen: widget.onMode ?? (_) {},
                ),
                gap,
                JoinedButtons(
                  choices: const [
                    ('Recent', 'Recent'),
                    ('Favourites', 'Favourites'),
                  ],
                  chosen: _list,
                  onChosen: (list) => setState(() => _list = list),
                ),
                gap,
                for (final (i, (icon, shape, title)) in const [
                  (Icons.palette_outlined, BadgeShape.cookie, 'Style'),
                  (Icons.contrast, BadgeShape.clover, 'Page colour'),
                  (Icons.history, BadgeShape.circle, 'Earlier versions'),
                  (Icons.star_rounded, BadgeShape.bright, 'Favourites'),
                ].indexed)
                  GroupedRow(
                    index: i,
                    count: 4,
                    child: ListTile(
                      leading: ShapeBadge(icon: icon, shape: shape),
                      title: Text(title),
                      onTap: () {},
                    ),
                  ),
                gap,
                for (final value in const [0.0, 0.38, 1.0])
                  Wick(
                    value: value,
                    colour: scheme.primary,
                    track: scheme.surfaceContainerHighest,
                  ),
                gap,
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: MainButton(
                    icon: Icons.library_add_outlined,
                    label: 'Combine 3 PDFs',
                    name: MainButtonName.beside,
                    onPressed: _nothing,
                  ),
                ),
                gap,
                const Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: MainButton(
                    icon: Icons.add_rounded,
                    label: 'New PDF',
                    onPressed: null,
                  ),
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: _drawing ? _drawingDock() : _readingDock(decor),
          ),
        ],
      ),
    );
  }

  Widget _readingDock(PageWickDecor decor) => FloatingDock(
    label: 'Reading',
    tools: [
      const DockTool(
        icon: Icon(Icons.toc_rounded),
        label: 'Contents',
        onPressed: _nothing,
      ),
      const DockTool(
        icon: Icon(Icons.grid_view_rounded),
        label: 'Pages',
        onPressed: _nothing,
      ),
      SizedBox(
        width: 54,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FittedBox(
              child: Text(
                '14 / 37',
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: 14, color: decor.onBar),
              ),
            ),
            Wick(
              value: 0.36,
              small: true,
              colour: decor.barMark,
              track: decor.onBar.withValues(alpha: 0.3),
            ),
          ],
        ),
      ),
      const DockTool(
        icon: Icon(Icons.sticky_note_2_outlined),
        label: 'Note',
        onPressed: _nothing,
      ),
      const DockTool(
        icon: Icon(Icons.contrast),
        label: 'Colour',
        onPressed: _nothing,
      ),
    ],
    button: MainButton(
      icon: Icons.draw_rounded,
      label: 'Draw',
      name: MainButtonName.under,
      onPressed: () => setState(() => _drawing = true),
    ),
  );

  Widget _drawingDock() => FloatingDock(
    label: 'Drawing tools',
    tools: [
      for (final (icon, label) in const [
        (Icons.edit_rounded, 'Pen'),
        (Icons.auto_fix_normal_rounded, 'Eraser'),
      ])
        DockTool(
          icon: Icon(icon),
          label: label,
          chosen: _tool == label,
          onPressed: () => setState(() => _tool = label),
        ),
      const DockTool(
        icon: Icon(Icons.undo_rounded),
        label: 'Undo',
        onPressed: _nothing,
      ),
      const DockTool(
        icon: Icon(Icons.redo_rounded),
        label: 'Redo',
        onPressed: null,
      ),
    ],
    button: MainButton(
      icon: Icons.check_rounded,
      label: 'Done',
      name: MainButtonName.under,
      round: true,
      onPressed: () => setState(() => _drawing = false),
    ),
  );
}

void _nothing() {}
