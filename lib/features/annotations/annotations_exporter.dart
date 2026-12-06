import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:share_plus/share_plus.dart';

import '../../core/platform/document_source.dart';
import '../../core/storage/app_storage.dart';
import '../../l10n/app_localizations.dart';
import 'annotation_list.dart';

/// "field-guide-120 - annotations" for "field-guide-120.pdf".
String annotationsFileName(AppLocalizations l10n, String displayName) {
  final base = displayName.toLowerCase().endsWith('.pdf')
      ? displayName.substring(0, displayName.length - 4)
      : displayName;
  return l10n.exportFileName(base);
}

/// Hands out a document's annotations: a Markdown file in Downloads, or
/// plain text through Android's share sheet (PLAN.md, Phase 9).
class AnnotationsExporter {
  AnnotationsExporter({required this.source, required this.workDir});

  final DocumentSource source;

  /// Where the file is written before Android copies it into Downloads.
  final Directory workDir;

  /// Saves [entries] as Markdown in Downloads. Returns the name it was saved
  /// under (Android adds a number if the name is taken). Throws if Downloads
  /// refuses the file.
  Future<String> saveMarkdown(
    List<AnnotationEntry> entries, {
    required String displayName,
    required AppLocalizations l10n,
    required DateTime at,
  }) async {
    final text = exportAnnotations(
      entries,
      documentName: displayName,
      at: at,
      l10n: l10n,
      markdown: true,
    );
    await workDir.create(recursive: true);
    final file = File(p.join(workDir.path, 'annotations.md'));
    try {
      await file.writeAsString(text, flush: true);
      return await source.saveToDownloads(
        file.path,
        '${annotationsFileName(l10n, displayName)}.md',
        // Downloads gives a name the extension of its type, so a .md file
        // saved as text/plain would end in ".md.txt".
        mimeType: 'text/markdown',
      );
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  /// Opens the share sheet with [entries] as plain text.
  Future<void> shareText(
    List<AnnotationEntry> entries, {
    required String displayName,
    required AppLocalizations l10n,
    required DateTime at,
  }) => SharePlus.instance.share(
    ShareParams(
      text: exportAnnotations(
        entries,
        documentName: displayName,
        at: at,
        l10n: l10n,
        markdown: false,
      ),
      subject: l10n.exportHeading(displayName),
    ),
  );
}

final annotationsExporterProvider = Provider<AnnotationsExporter>(
  (ref) => AnnotationsExporter(
    source: ref.watch(documentSourceProvider),
    workDir: Directory(p.join(ref.watch(appStorageDirProvider).path, 'export')),
  ),
);
