import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../tools/dashed_page.dart';
import '../tools/tool_sheets.dart';
import 'signature.dart';
import 'signature_store.dart';
import 'signing.dart';
import 'stamps.dart';

/// What was chosen in the sheet: a stamp to place, or null to draw a new
/// signature; or, for a form's signature box, [remove] to take its
/// signature out.
typedef StampChoice = ({Stamp? stamp, bool remove});

/// "20 December 2026": the month in words, so it's read the same everywhere.
String signingDate(DateTime day, String locale) =>
    DateFormat('d MMMM y', locale).format(day);

/// What a stamp is called in labels.
String stampName(AppLocalizations l10n, Stamp stamp) => switch (stamp) {
  SignatureStamp(:final signature) => signatureName(l10n, signature),
  DateStamp() => l10n.signDate,
  TextStamp(:final text) => text,
  TickStamp() => l10n.formFlatTick,
};

String signatureName(AppLocalizations l10n, Signature signature) =>
    switch (signature.kind) {
      SignatureKind.signature => l10n.signSignature,
      SignatureKind.initials => l10n.signInitials,
    };

/// Asks what to put on the page: a saved signature, today's date, or a new
/// drawing. Null when the sheet is closed without choosing.
///
/// For a form's signature box ([forField]) it offers signatures only, under
/// its own title, and [removable] adds a way to take the box's signature
/// out. With [kind] it offers only that kind.
Future<StampChoice?> showPickStampSheet(
  BuildContext context, {
  required OpenedDocument document,
  bool forField = false,
  bool removable = false,
  SignatureKind? kind,
}) {
  final l10n = AppLocalizations.of(context);
  return showToolSheet<StampChoice>(
    context,
    title: switch (kind) {
      _ when forField => l10n.formSignTitle,
      SignatureKind.signature => l10n.signSignature,
      SignatureKind.initials => l10n.signInitials,
      null => l10n.signPickTitle,
    },
    children: (_) => [
      _Choices(
        document: document,
        forField: forField,
        removable: removable,
        only: kind,
      ),
    ],
  );
}

class _Choices extends ConsumerWidget {
  const _Choices({
    required this.document,
    this.forField = false,
    this.removable = false,
    this.only,
  });

  final OpenedDocument document;
  final bool forField;
  final bool removable;
  final SignatureKind? only;

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Signature signature, {
    required bool saved,
  }) async {
    final l10n = AppLocalizations.of(context);
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signDeleteTitle),
        content: Text(l10n.signDeleteBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (delete != true || !context.mounted) return;
    if (!saved) {
      ref.read(signingProvider(document).notifier).forget(signature);
      return;
    }
    final logger = ref.read(loggerProvider);
    try {
      await ref.read(savedSignaturesProvider.notifier).delete(signature);
    } on Object catch (e, stack) {
      // It stays in the list, which says enough.
      logger.error(e, stack, context: 'delete signature');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final saved = ref.watch(savedSignaturesProvider).value ?? const [];
    final unsaved = ref.watch(
      signingProvider(document).select((s) => s.unsaved),
    );
    void choose(Stamp? stamp) =>
        Navigator.of(context).pop<StampChoice>((stamp: stamp, remove: false));
    final date = DateStamp(signingDate(DateTime.now(), l10n.localeName));
    final none = saved.isEmpty && unsaved.isEmpty;
    final cells = [
      // Signatures, then initials, the newest of each first.
      for (final kind in SignatureKind.values)
        for (final (list, kept) in [(unsaved, false), (saved, true)])
          for (final signature in list.reversed)
            if (signature.kind == kind && (only == null || only == kind))
              _Cell(
                label: signatureName(l10n, signature),
                onTap: () => choose(SignatureStamp(signature)),
                onHold: () => _delete(context, ref, signature, saved: kept),
                child: _Paper(stamp: SignatureStamp(signature)),
              ),
      if (!forField && only == null)
        _Cell(
          label: l10n.signToday,
          onTap: () => choose(date),
          child: _Paper(stamp: date),
        ),
      _Cell(
        label: none ? l10n.signDrawNew : l10n.signDrawAnother,
        onTap: () => choose(null),
        child: const _NewDrawing(),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Tokens.space2),
        LayoutBuilder(
          builder: (context, box) {
            // Two side by side on a phone, more where there's room.
            final across = (box.maxWidth / 180).round().clamp(2, 5);
            final width =
                (box.maxWidth - Tokens.space3 * (across - 1)) / across;
            return Wrap(
              spacing: Tokens.space3,
              runSpacing: Tokens.space4,
              children: [
                for (final cell in cells)
                  SizedBox(width: width.floorToDouble(), child: cell),
              ],
            );
          },
        ),
        const SizedBox(height: Tokens.space4),
        Text(
          forField ? l10n.formSignNote : l10n.signPickNote,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (removable) ...[
          const SizedBox(height: Tokens.space3),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () =>
                  Navigator.of(context)
                      .pop<StampChoice>((stamp: null, remove: true)),
              icon: const Icon(Icons.backspace_outlined),
              label: Text(l10n.formSignRemove),
            ),
          ),
        ],
      ],
    );
  }
}

/// A picture with its name under it. [onHold] is Delete.
class _Cell extends StatelessWidget {
  const _Cell({
    required this.label,
    required this.onTap,
    required this.child,
    this.onHold,
  });

  final String label;
  final VoidCallback onTap;
  final VoidCallback? onHold;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      onLongPressHint: onHold == null
          ? null
          : AppLocalizations.of(context).delete,
      child: InkWell(
        onTap: onTap,
        onLongPress: onHold,
        borderRadius: BorderRadius.circular(
          PageWickDecor.of(context).floatingBars ? 18 : Tokens.space1,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(height: 92, child: child),
            const SizedBox(height: Tokens.space1),
            Text(label),
          ],
        ),
      ),
    ),
  );
}

class _Paper extends StatelessWidget {
  const _Paper({required this.stamp});

  final Stamp stamp;

  @override
  Widget build(BuildContext context) {
    final decor = PageWickDecor.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: decor.thumbnailBorder),
        borderRadius: BorderRadius.circular(
          decor.floatingBars ? 18 : decor.thumbnailRadius,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Tokens.space4,
          vertical: Tokens.space3,
        ),
        child: StampPicture(stamp),
      ),
    );
  }
}

/// An empty place with a plus.
class _NewDrawing extends StatelessWidget {
  const _NewDrawing();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final plus = Center(child: Icon(Icons.add, color: scheme.primary));
    if (!PageWickDecor.of(context).floatingBars) return DashedPage(child: plus);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: plus,
    );
  }
}
