import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../reader/floating_bars.dart';
import '../tools/tool_bar.dart';
import 'signature.dart';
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

/// [SigningTopBar] where bars float, which also counts what was added.
class FloatingSigningTopBar extends ConsumerWidget {
  const FloatingSigningTopBar({
    super.key,
    required this.document,
    required this.title,
    required this.closeTooltip,
    required this.onClose,
  });

  final OpenedDocument document;
  final String title;
  final String closeTooltip;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final added = ref.watch(
      signingProvider(document).select((s) => s.placed.length),
    );
    return FloatingTopBar(
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: closeTooltip,
        onPressed: onClose,
      ),
      title: title,
      status: added == 0 ? null : AppLocalizations.of(context).signAdded(added),
    );
  }
}

/// The reader's bottom bar while signing: what to do next, *Add more* and
/// *Save*. Where bars float, a dock with what can be added.
class SigningBottomBar extends ConsumerWidget {
  const SigningBottomBar({
    super.key,
    required this.document,
    required this.onPick,
    required this.onAdd,
    required this.onDate,
    required this.onSave,
  });

  final OpenedDocument document;

  /// Opens the list of signatures.
  final VoidCallback onPick;

  /// Adds a signature or initials, or today's date (the dock's tools).
  final ValueChanged<SignatureKind> onAdd;
  final VoidCallback onDate;
  final VoidCallback onSave;

  static const _pictureWidth = 84.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(signingProvider(document));
    if (state.saving) return ToolBarProgress(label: l10n.signSaving);
    if (PageWickDecor.of(context).floatingBars) return _dock(l10n, ref, state);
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

  Widget _dock(AppLocalizations l10n, WidgetRef ref, SigningState state) {
    final holding = state.holding;
    DockTool tool(SignatureKind kind, IconData icon, String label) => DockTool(
      icon: Icon(icon),
      label: label,
      roomy: true,
      chosen: holding is SignatureStamp && holding.signature.kind == kind,
      onPressed: () => onAdd(kind),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (holding != null)
          DockHint(
            l10n.signTapTitle,
            picture: Container(
              width: 56,
              height: 32,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
              ),
              child: StampPicture(holding),
            ),
            // With nothing on the page yet, that's the ✕ at the top.
            onCancel: state.placed.isEmpty
                ? null
                : ref.read(signingProvider(document).notifier).letGo,
          ),
        FloatingDock(
          label: l10n.signPickTitle,
          tools: [
            tool(
              SignatureKind.signature,
              Icons.draw_outlined,
              l10n.signSignature,
            ),
            tool(SignatureKind.initials, Icons.text_fields, l10n.signInitials),
            DockTool(
              icon: const Icon(Icons.today),
              label: l10n.signDate,
              roomy: true,
              chosen: holding is DateStamp,
              onPressed: onDate,
            ),
          ],
          button: MainButton(
            icon: Icons.check,
            label: l10n.signSave,
            name: MainButtonName.under,
            round: true,
            onPressed: state.placed.isEmpty ? null : onSave,
          ),
        ),
      ],
    );
  }
}
