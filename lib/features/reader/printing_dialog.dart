import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/own_screen.dart';
import '../../app/parts/windows_parts.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/print_job.dart';
import '../../l10n/app_localizations.dart';

/// Shows how far [job] has got, with Cancel, until it's done.
///
/// Over its own tab only, so the other PDFs can be read meanwhile. The tab
/// and the window stay open until then: printing would stop with them.
Future<void> showPrintingDialog(BuildContext context, PrintJob job) =>
    showDialog<void>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => PrintingDialog(job: job),
    );

class PrintingDialog extends StatefulWidget {
  const PrintingDialog({super.key, required this.job});

  final PrintJob job;

  @override
  State<PrintingDialog> createState() => _PrintingDialogState();
}

class _PrintingDialogState extends State<PrintingDialog> {
  @override
  void initState() {
    super.initState();
    unawaited(_closeWhenDone());
  }

  Future<void> _closeWhenDone() async {
    // Not before the dialog is up.
    await Future<void>.delayed(Duration.zero);
    if (!mounted) return;
    final screen = ModalRoute.of(context)!;
    try {
      await widget.job.done;
    } on Object {
      // The reader says what went wrong.
    }
    screen.close();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final job = widget.job;
    return PopScope(
      canPop: false,
      child: WindowsDialog(
        title: l10n.printingTitle,
        width: 400,
        actions: [
          OutlinedButton(
            // The page on its way is finished first.
            onPressed: job.cancelled ? null : () => setState(job.cancel),
            child: Text(l10n.cancel),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
          child: ValueListenableBuilder(
            valueListenable: job.printed,
            builder: (context, printed, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: Tokens.space3,
              children: [
                Text(
                  l10n.printingPage(
                    printed < job.pageCount ? printed + 1 : printed,
                    job.pageCount,
                  ),
                ),
                // The line above says it.
                ExcludeSemantics(
                  child: LinearProgressIndicator(
                    value: printed / job.pageCount,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
