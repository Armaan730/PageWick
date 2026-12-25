import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import 'ocr_job.dart';

/// Shows how far recognising the document's text has got, with Cancel,
/// while the job runs. Nothing otherwise.
class OcrProgressCard extends ConsumerWidget {
  const OcrProgressCard({super.key, required this.document});

  final OpenedDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(ocrJobProvider(document));
    if (progress is! OcrRunning) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final preparing = progress.total == 0;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        // A card in the style's own shape.
        child: Card(
          color: scheme.surfaceContainerHigh,
          elevation: 3,
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              Tokens.space4,
              Tokens.space2,
              Tokens.space2,
              Tokens.space3,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        preparing
                            ? l10n.ocrPreparing
                            : l10n.ocrProgress(
                                progress.done + 1,
                                progress.total,
                              ),
                        style: TextStyle(color: scheme.onSurface),
                      ),
                    ),
                    TextButton(
                      onPressed: ref
                          .read(ocrJobProvider(document).notifier)
                          .cancel,
                      child: Text(l10n.cancel),
                    ),
                  ],
                ),
                LinearProgressIndicator(
                  value: preparing ? null : progress.done / progress.total,
                  semanticsLabel: l10n.ocrProgressLabel,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What to tell the user when the job has finished.
String ocrResultMessage(AppLocalizations l10n, OcrDone done) {
  if (done.gaveUp) return l10n.ocrGaveUp;
  if (done.cancelled) return l10n.ocrCancelled(done.read);
  if (done.nothingToDo) return l10n.ocrNothingToDo;
  final found = done.read == 0
      ? ''
      : done.withText == done.read
      ? l10n.ocrDoneAll(done.read)
      : done.withText == 0
      ? l10n.ocrDoneNone(done.read)
      : '${l10n.ocrDoneSome(done.withText, done.read)} '
            '${l10n.ocrOthersBlank(done.read - done.withText)}';
  final failed = done.failed == 0 ? '' : l10n.ocrFailedPages(done.failed);
  return [found, failed].where((s) => s.isNotEmpty).join(' ');
}
