import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/parts/large_app_bar.dart';
import '../../app/readable_width.dart';
import '../../app/theme/tokens.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';

/// Both log files, older first, so the user sees exactly what Share sends.
final logTextProvider = FutureProvider.autoDispose<String>((ref) async {
  final logger = ref.watch(loggerProvider);
  final parts = <String>[];
  for (final file in [logger.previousFile, logger.currentFile]) {
    if (await file.exists()) parts.add(await file.readAsString());
  }
  return parts.join().trim();
});

/// About → Share logs. Shows the log first; nothing leaves the phone unless
/// the user taps Share and picks an app.
class LogsScreen extends ConsumerWidget {
  const LogsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final text = ref.watch(logTextProvider).value;
    final hasLog = text != null && text.isNotEmpty;
    return Scaffold(
      appBar: titleAppBar(
        context,
        l10n.logsTitle,
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: l10n.logsShare,
            onPressed: hasLog ? () => _share(ref) : null,
          ),
        ],
      ),
      body: switch (text) {
        null => const Center(child: CircularProgressIndicator()),
        '' => Center(child: Text(l10n.logsEmpty)),
        _ => ListView(
          padding: readableInsets(context, const EdgeInsets.all(Tokens.space4)),
          children: [
            Text(l10n.logsNote, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: Tokens.space4),
            SelectableText(
              text,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ],
        ),
      },
    );
  }

  Future<void> _share(WidgetRef ref) async {
    final logger = ref.read(loggerProvider);
    final files = [
      for (final file in [logger.previousFile, logger.currentFile])
        if (await file.exists()) XFile(file.path, mimeType: 'text/plain'),
    ];
    if (files.isEmpty) return;
    await SharePlus.instance.share(ShareParams(files: files));
  }
}
