import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/tokens.dart';
import '../../core/storage/tables.dart';
import '../../l10n/app_localizations.dart';
import '../library/folder_view.dart' show formatBytes;
import '../opening/open_document.dart';

/// What the info sheet shows. A plain object, so the sheet can be tested
/// without a real PDF.
class DocumentInfo {
  const DocumentInfo({
    required this.name,
    required this.pageCount,
    required this.path,
    required this.sourceKind,
    required this.isEncrypted,
    required this.hasTextLayer,
    this.sizeBytes,
    this.modified,
  });

  /// Reads the file's current size and date; the rest comes from opening.
  static Future<DocumentInfo> of(OpenedDocument document) async {
    FileStat? stat;
    try {
      stat = await File(document.path).stat();
    } on FileSystemException {
      stat = null; // e.g. the file was deleted while open
    }
    final exists = stat != null && stat.type != FileSystemEntityType.notFound;
    return DocumentInfo(
      name: document.displayName,
      pageCount: document.pdf.pageCount,
      path: document.path,
      sourceKind: document.sourceKind,
      isEncrypted: document.pdf.isEncrypted,
      hasTextLayer: document.pdf.hasTextLayer,
      sizeBytes: exists ? stat.size : null,
      modified: exists ? stat.modified : null,
    );
  }

  final String name;
  final int pageCount;
  final String path;
  final SourceKind sourceKind;
  final bool isEncrypted;
  final bool hasTextLayer;
  final int? sizeBytes;
  final DateTime? modified;
}

Future<void> showDocumentInfoSheet(BuildContext context, DocumentInfo info) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => DocumentInfoSheet(info: info),
    );

class DocumentInfoSheet extends StatelessWidget {
  const DocumentInfoSheet({super.key, required this.info});

  final DocumentInfo info;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final modified = info.modified;
    final size = info.sizeBytes;
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(
          Tokens.space4,
          0,
          Tokens.space4,
          Tokens.space4,
        ),
        children: [
          Text(
            l10n.documentInfo,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: Tokens.space2),
          _Row(l10n.infoName, info.name),
          _Row(l10n.infoPages, '${info.pageCount}'),
          if (size != null) _Row(l10n.infoSize, formatBytes(size)),
          if (modified != null)
            _Row(
              l10n.infoModified,
              DateFormat.yMMMd(locale).add_jm().format(modified),
            ),
          _Row(
            l10n.infoSource,
            info.sourceKind == SourceKind.path
                ? l10n.infoSourcePath
                : l10n.infoSourceImported,
          ),
          _Row(l10n.infoLocation, info.path, selectable: true),
          _Row(l10n.infoPassword, info.isEncrypted ? l10n.yes : l10n.no),
          _Row(
            l10n.infoText,
            info.hasTextLayer ? l10n.yes : l10n.infoTextScanned,
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.selectable = false});

  final String label;
  final String value;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: selectable ? SelectableText(value) : Text(value),
    );
  }
}
