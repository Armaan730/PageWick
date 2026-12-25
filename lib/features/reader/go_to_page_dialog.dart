import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/typing_dialog.dart';
import '../../l10n/app_localizations.dart';
import 'reader_controller.dart';

/// Asks for a page number. Returns it, or null on Cancel.
Future<int?> showGoToPageDialog(
  BuildContext context, {
  required int pageCount,
}) => showDialog<int>(
  context: context,
  builder: (_) => _GoToPageDialog(pageCount: pageCount),
);

class _GoToPageDialog extends StatefulWidget {
  const _GoToPageDialog({required this.pageCount});

  final int pageCount;

  @override
  State<_GoToPageDialog> createState() => _GoToPageDialogState();
}

class _GoToPageDialogState extends State<_GoToPageDialog> {
  final _controller = TextEditingController();
  bool _invalid = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final page = parsePageNumber(_controller.text, widget.pageCount);
    if (page == null) {
      setState(() => _invalid = true);
    } else {
      Navigator.of(context).pop(page);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TypingDialog(
      title: l10n.goToPageTitle,
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(
          hintText: l10n.goToPageHint(widget.pageCount),
          errorText: _invalid ? l10n.goToPageInvalid(widget.pageCount) : null,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.goToPageGo)),
      ],
    );
  }
}
