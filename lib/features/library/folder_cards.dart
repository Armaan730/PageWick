import 'package:material_ui/material_ui.dart';

import '../../app/parts/pressed_shape.dart';
import '../../app/parts/shape_badge.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/database.dart';
import '../../l10n/app_localizations.dart';
import 'folder_overview.dart';
import 'folders_tab.dart' show FolderFan, folderDetails;

/// A folder where bars float: a badge or its first pages, its name, and how
/// many PDFs it holds with when the newest changed. Goes on a grouped row
/// or a card, whose colours [onColour] is for.
class FolderTile extends StatelessWidget {
  const FolderTile({
    super.key,
    required this.leading,
    required this.title,
    required this.details,
    required this.onTap,
    this.minHeight = 76,
    this.onColour,
  });

  final Widget leading;
  final String title;
  final String details;
  final VoidCallback onTap;
  final double minHeight;

  /// The words on a coloured card; null for the usual ink.
  final Color? onColour;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: Tokens.space2,
              ),
              child: Row(
                spacing: 14,
                children: [
                  leading,
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: onColour ?? scheme.onSurface,
                          ),
                        ),
                        Text(
                          details,
                          style: TextStyle(
                            fontSize: 13,
                            color: onColour ?? scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: onColour ?? scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A folder in All folders: which badge it gets goes by its place.
class FolderBadge extends StatelessWidget {
  const FolderBadge({super.key, required this.index});

  final int index;

  @override
  Widget build(BuildContext context) => ShapeBadge(
    icon: Icons.folder_outlined,
    shape: const [
      BadgeShape.cookie,
      BadgeShape.clover,
      BadgeShape.circle,
    ][index % 3],
    size: 48,
  );
}

/// A subfolder, on a card of its own.
class SubfolderCard extends StatelessWidget {
  const SubfolderCard({
    super.key,
    required this.folder,
    required this.library,
    required this.onTap,
  });

  final PdfFolder folder;
  final Map<String, List<Document>> library;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primaryContainer,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(28),
      child: FolderTile(
        minHeight: 84,
        leading: SizedBox(
          width: FolderFan.width,
          height: FolderFan.height,
          child: folder.pdfs.isEmpty
              ? Icon(Icons.folder_outlined, color: scheme.onPrimaryContainer)
              : FolderFan(pdfs: folder.pdfs.take(3).toList(), library: library),
        ),
        title: folder.name,
        details: folderDetails(context, folder),
        onColour: scheme.onPrimaryContainer,
        onTap: onTap,
      ),
    );
  }
}

/// A pinned folder: its first pages, larger, over its name, with the pin
/// that lets it go again.
class PinnedFolderCard extends StatelessWidget {
  const PinnedFolderCard({
    super.key,
    required this.folder,
    required this.parent,
    required this.library,
    required this.lilac,
    required this.onTap,
    required this.onUnpin,
  });

  final PdfFolder folder;

  /// The folder it's in, for a subfolder; null just under the top.
  final String? parent;
  final Map<String, List<Document>> library;

  /// Lilac instead of green: every other card.
  final bool lilac;
  final VoidCallback onTap;
  final VoidCallback onUnpin;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final (colour, onColour) = lilac
        ? (scheme.tertiaryContainer, scheme.onTertiaryContainer)
        : (scheme.primaryContainer, scheme.onPrimaryContainer);
    return Material(
      color: colour,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(32),
      child: Stack(
        children: [
          MergeSemantics(
            child: Semantics(
              button: true,
              child: InkWell(
                onTap: onTap,
                child: SizedBox(
                  width: double.infinity,
                  child: Padding(
                    padding: const EdgeInsets.all(Tokens.space4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: 76,
                          child: FittedBox(
                            alignment: AlignmentDirectional.centerStart,
                            child: SizedBox(
                              width: FolderFan.width,
                              height: FolderFan.height,
                              child: FolderFan(
                                pdfs: folder.pdfs.take(3).toList(),
                                library: library,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: Tokens.space3),
                        Text(
                          folder.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 20,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                            color: onColour,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          folderDetails(context, folder, parent: parent),
                          style: TextStyle(fontSize: 13, color: onColour),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            top: Tokens.space2,
            end: Tokens.space2,
            child: IconButton(
              icon: Icon(Icons.push_pin, color: onColour),
              tooltip: l10n.foldersUnpin(folder.name),
              style: ButtonStyle(
                shape: pressedShape(BorderRadius.circular(24)),
              ),
              onPressed: onUnpin,
            ),
          ),
        ],
      ),
    );
  }
}
