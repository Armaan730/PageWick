import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_view.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/document_source.dart';
import '../../core/storage/tables.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import 'obtain_path.dart';

/// TEMPORARY (until Phase 2, part C): shows what arrived from another app and
/// how Pagewick got hold of it, so each source can be checked on the phone.
/// Part C replaces this with the real opening pipeline and the reader.
class IncomingFileScreen extends ConsumerStatefulWidget {
  const IncomingFileScreen({super.key, required this.file});

  final IncomingFile file;

  @override
  ConsumerState<IncomingFileScreen> createState() => _IncomingFileScreenState();
}

class _IncomingFileScreenState extends ConsumerState<IncomingFileScreen> {
  ObtainedFile? _obtained;
  bool? _isPdf;
  DocumentAccessFailure? _failure;
  ImportProgress? _progress;
  StreamSubscription<ImportProgress>? _progressSub;

  @override
  void initState() {
    super.initState();
    _obtain();
  }

  Future<void> _obtain() async {
    final source = ref.read(documentSourceProvider);
    _progressSub = source.importProgress
        .where((p) => p.uri == widget.file.uri)
        .listen((p) => setState(() => _progress = p));
    try {
      final obtained = await obtainPath(widget.file, source);
      final isPdf = await looksLikePdf(obtained.path);
      if (mounted) {
        setState(() {
          _obtained = obtained;
          _isPdf = isPdf;
        });
      }
    } on DocumentAccessException catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'incoming');
      if (mounted) setState(() => _failure = e.failure);
    } on FileSystemException catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'incoming');
      if (mounted) setState(() => _failure = DocumentAccessFailure.io);
    } finally {
      await _progressSub?.cancel();
    }
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.incomingTitle)),
      body: _body(l10n),
    );
  }

  Widget _body(AppLocalizations l10n) {
    if (_failure != null) {
      return ErrorView(message: failureMessage(l10n, _failure!));
    }
    final obtained = _obtained;
    if (obtained == null) {
      final fraction = _progress?.fraction;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(Tokens.space6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: fraction),
              const SizedBox(height: Tokens.space4),
              Text(
                _progress == null
                    ? l10n.incomingFinding
                    : fraction == null
                    ? l10n.incomingCopyingUnknown
                    : l10n.incomingCopying((fraction * 100).round()),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(Tokens.space4),
      children: [
        _row(l10n.incomingName, widget.file.displayName ?? '—'),
        _row(l10n.incomingLocation, obtained.path),
        _row(
          l10n.incomingHow,
          obtained.sourceKind == SourceKind.path
              ? l10n.incomingInPlace
              : l10n.incomingImported,
        ),
        _row(l10n.incomingIsPdf, _isPdf! ? l10n.yes : l10n.no),
        const SizedBox(height: Tokens.space4),
        Text(l10n.openingComesNext),
      ],
    );
  }

  Widget _row(String label, String value) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: SelectableText(value),
  );
}

/// The user-facing explanation for a file-access failure.
String failureMessage(AppLocalizations l10n, DocumentAccessFailure failure) =>
    switch (failure) {
      DocumentAccessFailure.noSpace => l10n.errorNoSpace,
      DocumentAccessFailure.notFound => l10n.errorNotFound,
      DocumentAccessFailure.permission => l10n.errorPermission,
      DocumentAccessFailure.io => l10n.errorIo,
    };
