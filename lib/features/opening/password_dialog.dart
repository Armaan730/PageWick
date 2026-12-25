import 'package:material_ui/material_ui.dart';

import '../../app/parts/typing_dialog.dart';
import '../../l10n/app_localizations.dart';

/// Asks for a PDF's password. Returns it, or null on Cancel.
/// The password is only passed to PDFium, never stored (PLAN.md, Phase 2).
Future<String?> showPasswordDialog(
  BuildContext context, {
  required String fileName,
  required bool wrongPassword,
}) => showDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      _PasswordDialog(fileName: fileName, wrongPassword: wrongPassword),
);

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.fileName, required this.wrongPassword});

  final String fileName;
  final bool wrongPassword;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_controller.text);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TypingDialog(
      title: l10n.passwordTitle,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.passwordBody(widget.fileName)),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: l10n.passwordLabel,
              errorText: widget.wrongPassword ? l10n.passwordWrong : null,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(l10n.passwordOpen)),
      ],
    );
  }
}
