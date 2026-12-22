part of 'reader_screen.dart';

/// Fill in form (⋮ menu, or the card a form opens with): reading the PDF's
/// form, filling in its fields, and saving the filled-in copy.
extension _Forms on _ReaderScreenState {
  FormFillingController get _forms =>
      ref.read(formFillingProvider(widget.document).notifier);

  FormFillingState get _formState =>
      ref.read(formFillingProvider(widget.document));

  /// Reads the PDF's form, a few pages at a time so the pages being read
  /// are never held up for long.
  Future<void> _readForm() {
    const chunk = 20;
    final pdf = ref.read(pdfServiceProvider);
    final forms = _forms;
    final document = widget.document;
    return () async {
      try {
        final widgets = <PdfFormWidget>[];
        PdfForm? first;
        final count = document.pdf.pageCount;
        for (var from = 1; from <= count; from += chunk) {
          final part = await pdf.readForm(
            document.path,
            password: document.password,
            first: from,
            last: from + chunk - 1,
          );
          if (!mounted) return;
          first ??= part;
          // No form, or nothing PageWick can fill in: no need to go on.
          if (part.kind == PdfFormKind.none ||
              part.kind == PdfFormKind.xfaOnly) {
            break;
          }
          widgets.addAll(part.widgets);
        }
        forms.setForm(
          PdfForm(
            kind: first?.kind ?? PdfFormKind.none,
            fillingAllowed: first?.fillingAllowed ?? true,
            widgets: widgets,
          ),
        );
      } on Object catch (e, stack) {
        // Filling in isn't offered; typing on the page still is.
        _logger.error(e, stack, context: 'read form');
        if (mounted) forms.setForm(PdfForm.none);
      }
    }();
  }

  /// *Fill in form*: the fields, if the PDF has some; otherwise typing on
  /// the page, as on paper.
  Future<void> _fillIn() async {
    final l10n = AppLocalizations.of(context);
    if (_formState.form == null) {
      _messenger.showSnackBar(SnackBar(content: Text(l10n.formReading)));
      await _formRead;
      if (!mounted) return;
      _messenger.hideCurrentSnackBar();
    }
    final form = _formState.form ?? PdfForm.none;
    if (form.kind == PdfFormKind.xfaOnly) {
      final type = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.formXfaTitle),
          content: Text(l10n.formXfaBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.formTypeOnPage),
            ),
          ],
        ),
      );
      if (type == true && mounted) await _typeOnPage();
      return;
    }
    if (!_formState.hasFields) return _typeOnPage();
    if (!form.fillingAllowed) {
      await _tell(l10n.formLockedTitle, l10n.formLockedBody);
      return;
    }
    _reader.clearForSigning();
    _forms.start();
    _repaint();
  }

  /// A dialog with only OK.
  Future<void> _tell(String title, String body) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppLocalizations.of(context).dialogOk),
        ),
      ],
    ),
  );

  /// A form without fields: text and ticks typed onto the page.
  Future<void> _typeOnPage() async {
    if (!widget.document.pdf.allowsChanging) {
      final l10n = AppLocalizations.of(context);
      await _tell(l10n.formChangesOffTitle, l10n.formChangesOffBody);
      return;
    }
    _reader.clearForSigning();
    _signing.startTyping();
  }

  /// A tap on a field while filling in.
  Future<void> _onFormFieldTap(
    FillableField field,
    PdfFormWidget box,
  ) async {
    final state = _formState;
    if (!state.active || state.saving) return;
    switch (field.kind) {
      case PdfFieldKind.text:
        _forms.type(field.name);
      case PdfFieldKind.checkBox || PdfFieldKind.radio:
        _forms
          ..type(null)
          ..toggle(box);
      case PdfFieldKind.comboBox || PdfFieldKind.listBox:
        _forms.type(null);
        final option = await showFieldChoices(
          context,
          field: field,
          chosen: state.values.choices[field.name],
        );
        if (option != null && mounted) _forms.choose(field.name, option);
      case PdfFieldKind.signature:
        _forms.type(null);
        await _signField(field);
      case PdfFieldKind.other:
        break;
    }
  }

  /// A signature box: one of the saved signatures, or a new one drawn.
  Future<void> _signField(FillableField field) async {
    final signed = _formState.values.signatures.containsKey(field.name);
    final choice = await showPickStampSheet(
      context,
      document: widget.document,
      forField: true,
      removable: signed,
    );
    if (choice == null || !mounted) return;
    if (choice.remove) return _forms.sign(field.name, null);
    if (choice.stamp case SignatureStamp(:final signature)) {
      return _forms.sign(field.name, signature);
    }
    final drawn = await _drawNewSignature();
    if (drawn != null && mounted) _forms.sign(field.name, drawn);
  }

  /// Back while filling in: first stops typing, then leaves.
  void _backFromForm() {
    final state = _formState;
    if (state.saving) return;
    if (state.typing != null) return _forms.type(null);
    _leaveForm();
  }

  /// Back to reading, asking first if what was filled in would be lost.
  Future<void> _leaveForm() async {
    final state = _formState;
    if (state.saving) return;
    if (!state.changed) return _stopForm();
    _forms.type(null);
    final l10n = AppLocalizations.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.formDiscardTitle),
        content: Text(l10n.formDiscardBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.formKeepFilling),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.formDiscard),
          ),
        ],
      ),
    );
    if (discard == true && mounted) _stopForm();
  }

  void _stopForm() {
    _forms.stop();
    _repaint();
  }

  /// Saves the filled-in copy and says where it is. If that fails, what was
  /// filled in stays, so it can be tried again.
  Future<void> _saveFilled() async {
    final state = _formState;
    if (!state.changed || state.saving) return;
    final document = widget.document;
    final l10n = AppLocalizations.of(context);
    final messenger = _messenger;
    final saver = ref.read(documentSaverProvider);
    final pdf = ref.read(pdfServiceProvider);
    PdfPage pageOf(int page) => _originalPages[page - 1];
    final placed = placedSignatures(state.fields, state.values, pageOf);
    _forms.setSaving(true);
    String? path;
    String? failed;
    try {
      // The copy takes the reading position along.
      await _flushPosition();
      path = await saveFilledCopy(
        saver: saver,
        pdf: pdf,
        document: document,
        entries: changedEntries(state.fields, state.original, state.values),
        stamps: pdfStampsOf(placed, pageOf),
      );
    } on FillingNotAllowed {
      failed = placed.isEmpty ? l10n.formLockedBody : l10n.formChangesOffBody;
    } catch (e, stack) {
      _logger.error(e, stack, context: 'filled copy');
      failed = e is SaveFailed && e.failure == SaveFailure.noSpace
          ? l10n.saveFailedNoSpace
          : l10n.formFailed;
    }
    if (!mounted) return;
    final saved = path;
    if (saved == null) {
      _forms.setSaving(false);
      messenger.showSnackBar(SnackBar(content: Text(failed!)));
      return;
    }
    _stopForm();
    final name = p.basename(saved);
    final open = await showSignedSheet(
      context,
      document: document,
      name: name,
      placed: const [],
      title: l10n.formSavedTitle,
      note: l10n.formSavedEditable,
      onShare: () async {
        try {
          await sharePdf(path: saved, displayName: name);
        } on Object catch (e, stack) {
          _logger.error(e, stack, context: 'share filled copy');
          messenger.showSnackBar(SnackBar(content: Text(l10n.shareFailed)));
        }
      },
    );
    if (open && mounted) _openSaved(OpenPath(saved));
  }

  /// The typing panel changed size (the keyboard came up, or another field
  /// is typed in): the field is brought into sight once it settles.
  void _onFormPanelSize(Size size) {
    _formPanel = size;
    _showFieldSoon();
  }

  void _showFieldSoon() {
    _showFieldTimer?.cancel();
    _showFieldTimer = Timer(const Duration(milliseconds: 80), _showField);
  }

  /// Brings what's being typed (a form's field, or text on the page) into
  /// sight between the top bar and the typing panel, a third of the way
  /// down, unless it's in sight already.
  void _showField() {
    if (!mounted) return;
    final controller = _viewerController.value;
    if (controller == null || !controller.isReady) return;
    final target = _typedInDocument(controller);
    if (target == null) return;
    final zoom = controller.currentZoom;
    final visible = controller.visibleRect;
    final clear = Rect.fromLTRB(
      visible.left,
      visible.top + ReaderInsets.of(context).top / zoom,
      visible.right,
      visible.bottom - _formPanel.height / zoom,
    );
    if (clear.height <= 0 || clear.containsRect(target)) return;
    final across =
        target.width > visible.width ||
        clear.left > target.left ||
        clear.right < target.right;
    final x = across ? target.center.dx : visible.center.dx;
    final y =
        target.center.dy + visible.center.dy - (clear.top + clear.height / 3);
    controller.goTo(controller.calcMatrixFor(Offset(x, y)));
  }

  /// Where what's being typed is, in the viewer's document layout.
  Rect? _typedInDocument(PdfViewerController controller) {
    final field = _formState.field(_formState.typing);
    if (field != null) {
      return controller.calcRectForRectInsidePage(
        pageNumber: field.first.page,
        rect: field.first.rect,
      );
    }
    final signing = ref.read(signingProvider(widget.document));
    final index = signing.selected;
    if (signing.editing == null || index == null) return null;
    final placed = signing.placed[index];
    final layouts = controller.layout.pageLayouts;
    if (placed.page > layouts.length) return null;
    final page = layouts[placed.page - 1];
    final scale = page.width / _shownSize(placed.page).width;
    return Rect.fromPoints(
      page.topLeft + placed.rect.topLeft * scale,
      page.topLeft + placed.rect.bottomRight * scale,
    );
  }
}
