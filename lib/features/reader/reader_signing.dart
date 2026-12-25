part of 'reader_screen.dart';

/// Sign (⋮ menu): picking or drawing a signature, placing it, and saving
/// the signed copy.
extension _Signing on _ReaderScreenState {
  SigningController get _signing =>
      ref.read(signingProvider(widget.document).notifier);

  /// Whether to go on although the PDF has a certificate signature, which a
  /// changed copy breaks: asks with [body], and [go] to go on. True straight
  /// away when it has none.
  Future<bool> _despiteCertificate({
    required String body,
    required String go,
  }) async {
    final document = widget.document;
    var certified = false;
    try {
      certified = await ref
          .read(pdfServiceProvider)
          .hasDigitalSignature(document.path, password: document.password);
    } on Object catch (e, stack) {
      // Only the warning is lost; saving says if the file can't be read.
      _logger.error(e, stack, context: 'look for a digital signature');
    }
    if (!mounted) return false;
    if (!certified) return true;
    final l10n = AppLocalizations.of(context);
    final goOn = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signCertificateTitle),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(go),
          ),
        ],
      ),
    );
    return goOn == true && mounted;
  }

  /// Sign (⋮ menu): a signature already saved or today's date from a list,
  /// or a new one drawn when there's none, then a tap puts it on the page.
  Future<void> _sign() async {
    final l10n = AppLocalizations.of(context);
    final document = widget.document;
    if (!document.pdf.allowsChanging) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.signForbiddenTitle),
          content: Text(l10n.signForbiddenBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.dialogOk),
            ),
          ],
        ),
      );
      return;
    }
    final saved = ref.read(savedSignaturesProvider.future);
    final go = await _despiteCertificate(
      body: l10n.signCertificateBody,
      go: l10n.signCertificateGo,
    );
    if (!go || !mounted) return;
    final none = (await saved).isEmpty;
    if (!mounted) return;
    final drawn = ref.read(signingProvider(document)).unsaved;
    await (none && drawn.isEmpty ? _drawSignature() : _pickStamp());
  }

  /// The list of signatures, or only those of [kind]. Closing it without
  /// choosing changes nothing.
  Future<void> _pickStamp({SignatureKind? kind}) async {
    final choice = await showPickStampSheet(
      context,
      document: widget.document,
      kind: kind,
    );
    if (choice == null || !mounted) return;
    final stamp = choice.stamp;
    stamp == null ? await _drawSignature(kind) : _hold(stamp);
  }

  /// Signature or Initials on the dock: the ones there are, or a new one
  /// drawn when there's none.
  Future<void> _addSignature(SignatureKind kind) async {
    final saved = await ref.read(savedSignaturesProvider.future);
    if (!mounted) return;
    final drawn = ref.read(signingProvider(widget.document)).unsaved;
    final some = [...saved, ...drawn].any((one) => one.kind == kind);
    await (some ? _pickStamp(kind: kind) : _drawSignature(kind));
  }

  void _addDate() => _hold(
    DateStamp(
      signingDate(DateTime.now(), AppLocalizations.of(context).localeName),
    ),
  );

  Future<void> _drawSignature([SignatureKind? kind]) async {
    final signature = await _drawNewSignature(kind);
    if (signature != null && mounted) _hold(SignatureStamp(signature));
  }

  /// Draws a new signature, kept for next time if asked, else offered again
  /// while this document is open. Null when drawing was given up.
  Future<Signature?> _drawNewSignature([SignatureKind? kind]) async {
    final l10n = AppLocalizations.of(context);
    final drawn = await Navigator.of(context).push<DrawnSignature>(
      MaterialPageRoute(
        builder: (_) =>
            DrawSignatureScreen(kind: kind ?? SignatureKind.signature),
      ),
    );
    if (drawn == null || !mounted) return null;
    final signature = drawn.signature;
    var kept = false;
    if (drawn.keep) {
      try {
        await ref.read(savedSignaturesProvider.notifier).add(signature);
        kept = true;
      } on Object catch (e, stack) {
        _logger.error(e, stack, context: 'keep signature');
        _messenger.showSnackBar(SnackBar(content: Text(l10n.signKeepFailed)));
      }
      if (!mounted) return null;
    }
    if (!kept) _signing.remember(signature);
    return signature;
  }

  /// Waits for the tap that places [stamp]. With TalkBack, tapping a spot on
  /// the page is hard, so it goes in the middle of the page being read and
  /// is moved from there with TalkBack's actions.
  void _hold(Stamp stamp) {
    _reader.clearForSigning();
    _signing.hold(stamp);
    if (!MediaQuery.accessibleNavigationOf(context)) return;
    final number = ref.read(readerProvider(widget.document)).pageNumber;
    final size = _shownSize(number);
    _signing.place(number, size, size.center(Offset.zero));
  }

  /// Page [number]'s size in points, turned as it's shown.
  Size _shownSize(int number) {
    final page = widget.document.pdf.document.pages[number - 1];
    return Size(page.width, page.height);
  }

  /// A tap while signing: places what's held, or selects the signature
  /// there. [hit] is null between pages.
  void _onSigningTap(PdfPageHitTestResult? hit) {
    final state = ref.read(signingProvider(widget.document));
    if (state.saving) return;
    if (hit == null) {
      if (state.holding == null) _signing.select(null);
      return;
    }
    final number = hit.page.pageNumber;
    final at = hit.offset.toOffset(page: hit.page);
    if (state.holding != null) {
      _signing.place(number, _shownSize(number), at);
      return;
    }
    // The last one put there lies on top. A little slack: a date is low.
    final slack = _shownSize(number).shortestSide * 0.02;
    final index = state.placed.lastIndexWhere(
      (one) => one.page == number && one.rect.inflate(slack).contains(at),
    );
    if (index >= 0 || !state.typing) {
      return _signing.select(index < 0 ? null : index);
    }
    // Typing on the page: a tap away from what's selected lets go of it,
    // and anywhere else adds text or a tick there.
    if (state.selected != null) return _signing.select(null);
    _signing.put(
      number,
      _shownSize(number),
      at,
      state.tool == TypeTool.text ? TextStamp('') : const TickStamp(),
    );
  }

  /// Where a placed signature is on screen, in the signing layer.
  Rect? _stampOnScreen(PlacedStamp placed) {
    final controller = _viewerController.value;
    if (controller == null || !controller.isReady) return null;
    final layouts = controller.layout.pageLayouts;
    if (placed.page > layouts.length) return null;
    final page = layouts[placed.page - 1];
    final scale = page.width / _shownSize(placed.page).width;
    return Rect.fromPoints(
      controller.documentToLocal(page.topLeft + placed.rect.topLeft * scale),
      controller.documentToLocal(
        page.topLeft + placed.rect.bottomRight * scale,
      ),
    );
  }

  /// Takes one off. After the last one, the list is offered again.
  void _removeStamp(int index) {
    _signing.remove(index);
    if (ref.read(signingProvider(widget.document)).active) return;
    _pickStamp();
  }

  /// Back while signing: first lets go of what's held (or, typing on the
  /// page, what's selected), then leaves.
  void _backFromSigning() {
    final state = ref.read(signingProvider(widget.document));
    if (state.saving) return;
    if (state.holding != null) return _signing.letGo();
    if (state.typing && state.selected != null) return _signing.select(null);
    _leaveSigning();
  }

  /// Back to reading, asking first if something placed would be lost.
  Future<void> _leaveSigning() async {
    var state = ref.read(signingProvider(widget.document));
    if (state.saving) return;
    // Text left empty doesn't count.
    if (state.typing) {
      _signing.select(null);
      state = ref.read(signingProvider(widget.document));
    }
    if (state.placed.isEmpty) return _signing.stop();
    final l10n = AppLocalizations.of(context);
    final typing = state.typing;
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(typing ? l10n.formDiscardTitle : l10n.signLeaveTitle),
        content: Text(typing ? l10n.formDiscardBody : l10n.signLeaveBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(typing ? l10n.formKeepFilling : l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(typing ? l10n.formDiscard : l10n.signLeaveStop),
          ),
        ],
      ),
    );
    if (leave == true && mounted) _signing.stop();
  }

  /// Saves the signed copy and says where it is. If that fails, what was
  /// placed stays, so it can be tried again.
  Future<void> _saveSigned() async {
    final document = widget.document;
    // Typed text left empty isn't saved.
    _signing.select(null);
    final placed = ref.read(signingProvider(document)).placed;
    final typing = ref.read(signingProvider(document)).typing;
    if (placed.isEmpty || ref.read(signingProvider(document)).saving) return;
    final l10n = AppLocalizations.of(context);
    final messenger = _messenger;
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    _signing.setSaving(true);
    String? path;
    String? failed;
    try {
      // The copy takes the reading position along.
      await _flushPosition();
      final stamps = await pdfStampsOf(
        placed,
        (page) => document.pdf.document.pages[page - 1],
      );
      // Typed onto a form: "Form (filled).pdf".
      path = typing
          ? await saveFilledCopy(
              saver: saver,
              pdf: pdf,
              document: document,
              entries: const [],
              stamps: stamps,
            )
          : await saveSignedCopy(
              saver: saver,
              pdf: pdf,
              document: document,
              stamps: stamps,
            );
    } on ChangingNotAllowed {
      failed = l10n.signForbiddenBody;
    } on FillingNotAllowed {
      failed = l10n.formChangesOffBody;
    } catch (e, stack) {
      _logger.error(e, stack, context: 'signed copy');
      failed = e is SaveFailed && e.failure == SaveFailure.noSpace
          ? l10n.saveFailedNoSpace
          : l10n.signFailed;
    }
    if (!mounted) return;
    final saved = path;
    if (saved == null) {
      _signing.setSaving(false);
      messenger.showSnackBar(SnackBar(content: Text(failed!)));
      return;
    }
    _signing.stop();
    final name = p.basename(saved);
    final open = await showSignedSheet(
      context,
      document: document,
      name: name,
      placed: placed,
      title: typing ? l10n.formSavedTitle : null,
      onShare: () async {
        try {
          await sharePdf(path: saved, displayName: name);
        } on Object catch (e, stack) {
          _logger.error(e, stack, context: 'share signed copy');
          messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed)));
        }
      },
    );
    if (open && mounted) _openSaved(OpenPath(saved));
  }
}
