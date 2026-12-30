import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../reader/floating_bars.dart';
import 'signature.dart';
import 'signing.dart';
import 'stamps.dart';

/// The reader's top bar while signing, or typing on a form: what's going on,
/// how much was added, and a way out.
class SigningTopBar extends ConsumerWidget {
  const SigningTopBar({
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

/// The reader's bottom bar while signing: a dock with what can be added, and
/// *Save*, under a hint of what to do next.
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(signingProvider(document));
    // On Windows its tools are in the toolbar (`windows_toolbar.dart`).
    if (state.saving) {
      return onWindows
          ? const SizedBox.shrink()
          : DockProgress(l10n.signSaving);
    }
    return _dock(l10n, ref, state);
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
            onWindows ? l10n.readerSignHint : l10n.signTapTitle,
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
        if (onWindows)
          const SizedBox(height: Tokens.space4)
        else
          FloatingDock(
            label: l10n.signPickTitle,
            tools: [
              tool(
                SignatureKind.signature,
                Icons.draw_outlined,
                l10n.signSignature,
              ),
              tool(
                SignatureKind.initials,
                Icons.text_fields,
                l10n.signInitials,
              ),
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
