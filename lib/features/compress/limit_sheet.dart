import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/floating_panel.dart';
import '../../app/parts/typing_dialog.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import 'compress_sizes.dart';

/// Asks which size to stay under, in bytes; null when it's closed.
Future<int?> showLimitSheet(
  BuildContext context, {
  required PdfShrinker shrinker,
  int? chosen,
}) {
  Widget sheet(BuildContext _) =>
      _LimitSheet(shrinker: shrinker, chosen: chosen);
  return onWindows
      ? showDialog<int>(context: context, builder: sheet)
      : showFloatingSheet<int>(context, builder: sheet);
}

class _LimitSheet extends StatefulWidget {
  const _LimitSheet({required this.shrinker, required this.chosen});

  final PdfShrinker shrinker;
  final int? chosen;

  @override
  State<_LimitSheet> createState() => _LimitSheetState();
}

class _LimitSheetState extends State<_LimitSheet> {
  late int? _chosen = widget.chosen;

  Future<void> _typeOther() async {
    final typed = await showDialog<int>(
      context: context,
      builder: (_) => _OtherLimitDialog(shrinker: widget.shrinker),
    );
    if (typed != null && mounted) setState(() => _chosen = typed);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (:possible, :tooSmall) = widget.shrinker.usualLimits;
    final chosen = _chosen;
    final other = chosen != null && !possible.contains(chosen);
    Widget chip(String label, {bool on = false, VoidCallback? onTap}) =>
        ChoiceChip(
          label: Text(label),
          selected: on,
          onSelected: onTap == null ? null : (_) => onTap(),
        );
    final limits = [
      Wrap(
        spacing: Tokens.space2,
        runSpacing: onWindows ? Tokens.space2 : 0,
        children: [
          if (tooSmall != null) chip(sizeLabel(tooSmall)),
          for (final limit in possible)
            chip(
              sizeLabel(limit),
              on: limit == chosen,
              onTap: () => setState(() => _chosen = limit),
            ),
          chip(
            other ? sizeLabel(chosen) : l10n.compressLimitOther,
            on: other,
            onTap: _typeOther,
          ),
        ],
      ),
      if (tooSmall != null)
        Text(
          l10n.compressLimitBlurred(sizeLabel(tooSmall)),
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
    ];
    final keep = chosen == null
        ? l10n.compressLimitChoose
        : l10n.compressLimitKeep(sizeLabel(chosen));
    final done = chosen == null ? null : () => Navigator.pop(context, chosen);
    if (onWindows) {
      return WindowsDialog(
        title: l10n.compressLimitTitle,
        width: 460,
        actions: [
          FilledButton(onPressed: done, child: Text(keep)),
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.cancel),
          ),
        ],
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: Tokens.space4,
            children: limits,
          ),
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Tokens.space4,
        children: [
          Semantics(
            header: true,
            child: Text(
              l10n.compressLimitTitle,
              style: theme.textTheme.headlineSmall,
            ),
          ),
          ...limits,
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: MainButton(
              icon: Icons.check,
              label: keep,
              name: MainButtonName.beside,
              onPressed: done,
            ),
          ),
        ],
      ),
    );
  }
}

/// Any other limit, typed in MB.
class _OtherLimitDialog extends StatefulWidget {
  const _OtherLimitDialog({required this.shrinker});

  final PdfShrinker shrinker;

  @override
  State<_OtherLimitDialog> createState() => _OtherLimitDialogState();
}

class _OtherLimitDialogState extends State<_OtherLimitDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// What's typed, in bytes; null when it isn't a number.
  int? get _bytes {
    final number = double.tryParse(_text.text.trim().replaceAll(',', '.'));
    return number == null || !number.isFinite ? null : (number * 1e6).round();
  }

  String? _error(AppLocalizations l10n) {
    if (_text.text.trim().isEmpty) return null;
    final bytes = _bytes;
    if (bytes == null) return l10n.compressLimitNotNumber;
    if (bytes < widget.shrinker.smallest) {
      // Rounded up, so that typing it works.
      final least = (widget.shrinker.smallest / 1e5).ceil() * 100000;
      return l10n.compressLimitTooSmall(sizeLabel(least));
    }
    if (bytes >= widget.shrinker.bytesBefore) return l10n.compressLimitTooLarge;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final error = _error(l10n);
    final bytes = _bytes;
    void done() {
      if (error == null && bytes != null) Navigator.pop(context, bytes);
    }

    return TypingDialog(
      title: l10n.compressLimitTitle,
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: l10n.compressLimitLabel,
          errorText: error,
          errorMaxLines: 4,
        ),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => done(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          onPressed: error == null && bytes != null ? done : null,
          child: Text(l10n.dialogOk),
        ),
      ],
    );
  }
}
