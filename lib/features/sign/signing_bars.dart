import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../tools/tool_bar.dart';
import 'signing.dart';
import 'stamps.dart';

/// The reader's top bar while signing: what's going on, and a way out.
class SigningTopBar extends StatelessWidget {
  const SigningTopBar({
    super.key,
    required this.displayName,
    required this.onClose,
    this.title,
    this.closeTooltip,
  });

  final String displayName;
  final VoidCallback onClose;

  /// "Sign", unless said otherwise (typing on a form: "Fill in").
  final String? title;
  final String? closeTooltip;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    return AppBar(
      backgroundColor: decor.barBackground,
      foregroundColor: decor.onBar,
      shape: Border(bottom: decor.barEdge),
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: closeTooltip ?? l10n.signStop,
        onPressed: onClose,
      ),
      // As high as the reader's own bar, so the pages don't move.
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The theme's own title colour is for paper-coloured bars.
            Text(
              title ?? l10n.signMenu,
              style: TextStyle(height: 1.2, color: decor.onBar),
            ),
            Text(
              displayName,
              maxLines: 1,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: decor.onBar),
            ),
          ],
        ),
      ),
    );
  }
}

/// The reader's bottom bar while signing: what to do next, *Add more* and
/// *Save*.
class SigningBottomBar extends ConsumerWidget {
  const SigningBottomBar({
    super.key,
    required this.document,
    required this.onPick,
    required this.onSave,
  });

  final OpenedDocument document;

  /// Opens the list of signatures.
  final VoidCallback onPick;
  final VoidCallback onSave;

  static const _pictureWidth = 84.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(signingProvider(document));
    if (state.saving) return ToolBarProgress(label: l10n.signSaving);
    if (state.holding case final stamp?) {
      return ToolBar(
        leading: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(
            horizontal: Tokens.space2,
            vertical: 6,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(
              PageWickDecor.of(context).thumbnailRadius,
            ),
          ),
          child: StampPicture(stamp),
        ),
        leadingWidth: _pictureWidth,
        title: l10n.signTapTitle,
        detail: l10n.signTapDetail,
        actions: [
          ToolBarButton(label: l10n.signBack, onPressed: onPick, main: false),
        ],
      );
    }
    final selected = state.selected != null;
    return ToolBar(
      title: selected ? l10n.signMoveHint : l10n.signAdded(state.placed.length),
      detail: selected ? l10n.signResizeHint : l10n.signTapOneHint,
      actions: [
        ToolBarButton(label: l10n.signAddMore, onPressed: onPick, main: false),
        ToolBarButton(label: l10n.signSave, onPressed: onSave),
      ],
    );
  }
}
