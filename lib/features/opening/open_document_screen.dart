import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/error_view.dart';
import '../../app/own_screen.dart';
import '../../app/theme/tokens.dart';
import '../../core/pdf/pdf_service.dart';
import '../../core/platform/document_source.dart';
import '../../core/platform/on_windows.dart';
import '../../core/util/logger.dart';
import '../../l10n/app_localizations.dart';
import '../reader/reader_screen.dart';
import 'card_route.dart';
import 'open_document.dart';
import 'password_dialog.dart';

/// Runs the opening pipeline for [request], then replaces itself with the
/// reader. Shows copy progress for shared files, asks for passwords, and
/// explains failures instead of crashing (PLAN.md, design rule 11).
class OpenDocumentScreen extends ConsumerStatefulWidget {
  const OpenDocumentScreen({
    super.key,
    required this.request,
    this.password,
    this.startWith = ReaderStart.read,
    this.from,
  });

  final OpenRequest request;

  /// A tool to open as soon as the document is on screen (Tools on Home).
  final ReaderStart startWith;

  /// The card this screen comes out of, in a [CardRoute]; the reader then
  /// does too.
  final CardOrigin? from;

  /// Tried before asking, when the file is known to need it (reopening a
  /// file PageWick just saved).
  final String? password;

  @override
  ConsumerState<OpenDocumentScreen> createState() => _OpenDocumentScreenState();
}

class _OpenDocumentScreenState extends ConsumerState<OpenDocumentScreen> {
  OpenFailure? _failure;
  ImportProgress? _progress;
  StreamSubscription<ImportProgress>? _progressSub;
  int _passwordAttempts = 0;
  late String? _knownPassword = widget.password;

  /// This screen's place among the others, which may change while it opens
  /// the file.
  late ModalRoute<Object?> _route;

  String get _fileName => switch (widget.request) {
    OpenPath(:final path) => p.basename(path),
    OpenIncoming(:final file) => file.displayName ?? '',
    OpenRecent(:final document) => document.displayName,
  };

  @override
  void initState() {
    super.initState();
    if (widget.request case OpenIncoming(:final file)) {
      _progressSub = ref
          .read(documentSourceProvider)
          .importProgress
          .where((progress) => progress.uri == file.uri)
          .listen((progress) => setState(() => _progress = progress));
    }
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context)!;
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    final logger = ref.read(loggerProvider);
    try {
      final opened = await ref.read(openDocumentProvider)(
        widget.request,
        askPassword: _askPassword,
      );
      if (!mounted || !_route.isActive) {
        await opened.pdf.document.dispose(); // nobody will show it
        return;
      }
      Widget reader(BuildContext _) =>
          ReaderScreen(document: opened, startWith: widget.startWith);
      _route.replaceWith(switch (widget.from) {
        final from? => CardRoute(
          from: from,
          startAt: _route.animation!.value,
          builder: reader,
        ),
        null => ReaderRoute(builder: reader),
      });
    } on PasswordCancelled {
      if (mounted) _route.close();
    } on OpenDocumentException catch (e, stack) {
      logger.error(e, stack, context: 'open');
      if (mounted) setState(() => _failure = e.failure);
    } catch (e, stack) {
      // Every PDF is untrusted input: anything unexpected is shown as an
      // error screen, never a crash.
      logger.error(e, stack, context: 'open');
      if (mounted) setState(() => _failure = OpenFailure.io);
    } finally {
      await _progressSub?.cancel();
    }
  }

  /// Called by PDFium for encrypted files: once at first, then again after
  /// every wrong password.
  Future<String?> _askPassword() async {
    if (_knownPassword case final known?) {
      _knownPassword = null;
      return known;
    }
    if (!mounted) return null;
    return showPasswordDialog(
      context,
      fileName: _fileName,
      wrongPassword: _passwordAttempts++ > 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(_fileName)),
      body: _failure == null
          ? _progressView(l10n)
          : ErrorView(
              title: l10n.errorCantOpenTitle,
              message: openFailureMessage(l10n, _failure!),
            ),
    );
  }

  Widget _progressView(AppLocalizations l10n) {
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
                  ? l10n.openingInProgress
                  : fraction == null
                  ? l10n.openingCopyingUnknown
                  : l10n.openingCopying((fraction * 100).round()),
            ),
          ],
        ),
      ),
    );
  }
}

/// Brings the reader in the way every screen comes in, only quicker, as the
/// PDF is what everyone is waiting for (docs/decisions.md, 2026-12-25).
/// Leaving it is like leaving any other.
class ReaderRoute extends MaterialPageRoute<void> {
  ReaderRoute({required super.builder});

  @override
  Duration get transitionDuration => Tokens.readerEnter;
}

/// The user-facing explanation for each way opening can fail.
String openFailureMessage(AppLocalizations l10n, OpenFailure failure) =>
    switch (failure) {
      OpenFailure.notPdf => l10n.errorNotPdf,
      OpenFailure.damaged => l10n.errorDamaged,
      OpenFailure.notFound => l10n.errorNotFound,
      OpenFailure.permission =>
        onWindows ? l10n.errorPermissionWindows : l10n.errorPermission,
      OpenFailure.noSpace => l10n.errorNoSpace,
      OpenFailure.io => l10n.errorIo,
    };
