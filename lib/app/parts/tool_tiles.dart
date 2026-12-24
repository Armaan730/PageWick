import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'shape_badge.dart';

/// A command with a picture: an icon on a shape, and its name under it.
class ToolTile {
  const ToolTile(this.icon, this.label, this.onTap, [this.shape]);

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Behind the icon; a rounded square when null.
  final BadgeShape? shape;
}

/// Tools in rows, [perRow] to a row, or two from 150% text. Everything is
/// shown; nothing slides.
class ToolTiles extends StatelessWidget {
  const ToolTiles({super.key, required this.tools, this.perRow = 4});

  final List<ToolTile> tools;
  final int perRow;

  @override
  Widget build(BuildContext context) {
    // At the names' size: Android enlarges big text less than small.
    final largeText = MediaQuery.textScalerOf(context).scale(12) >= 12 * 1.5;
    final perRow = largeText ? 2 : this.perRow;
    final rows = [
      for (var i = 0; i < tools.length; i += perRow)
        tools.sublist(i, (i + perRow).clamp(0, tools.length)),
    ];
    // Its own Material, so the squares and the ripples on them scroll and
    // clip with the list.
    return Material(
      type: MaterialType.transparency,
      child: Column(
        children: [
          for (final row in rows)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < perRow; i++)
                    Expanded(
                      child: i < row.length
                          ? _ToolButton(tool: row[i])
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({required this.tool});

  final ToolTile tool;

  static const _square = 56.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: tool.onTap,
      borderRadius: BorderRadius.circular(Tokens.blotterRadiusLarge),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Tokens.space1,
          vertical: Tokens.space2,
        ),
        child: Column(
          children: [
            if (tool.shape case final shape?)
              ShapeBadge(icon: tool.icon, shape: shape, size: _square)
            else
              Ink(
                width: _square,
                height: _square,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(
                    Tokens.blotterRadiusLarge,
                  ),
                ),
                child: Icon(tool.icon, color: scheme.onSecondaryContainer),
              ),
            const SizedBox(height: Tokens.space2),
            Text(
              tool.label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12,
                height: 16 / 12,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
