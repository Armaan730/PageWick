import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/parts/large_app_bar.dart' show isShortScreen;
import '../../app/parts/wick.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../app/windows_icons.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import '../ocr/ocr_job.dart';
import '../opening/open_document.dart';
import '../reader/floating_bars.dart';
import '../reader/reader_controller.dart';
import '../sign/signing.dart';
import 'form_filling.dart';
import 'form_sheets.dart';
import 'panel_size.dart';

/// The reader's top bar while filling in a form: a way out, what's going
/// on, and Undo.
class FormTopBar extends ConsumerWidget {
  const FormTopBar({super.key, required this.document, required this.onClose});

  final OpenedDocument document;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = formFillingProvider(document);
    final canUndo = ref.watch(provider.select((s) => s.canUndo && !s.saving));
    final close = IconButton(
      icon: const Icon(Icons.close),
      tooltip: l10n.formStop,
      onPressed: onClose,
    );
    final undo = IconButton(
      icon: const Icon(Icons.undo),
      tooltip: l10n.undo,
      onPressed: canUndo ? ref.read(provider.notifier).undo : null,
    );

    return FloatingTopBar(
      leading: close,
      title: l10n.formMenu,
      actions: [undo],
    );
  }
}

/// The reader's bottom bar while filling in a form: a dock to go from field
/// to field and save, or, while a field is typed in, the typing panel.
class FormBottomBar extends ConsumerWidget {
  const FormBottomBar({
    super.key,
    required this.document,
    required this.onSave,
    required this.onPanelSize,
  });

  final OpenedDocument document;
  final VoidCallback onSave;

  /// The typing panel's size whenever it changes (the keyboard came up, or
  /// another field is typed in), so the field can be kept in sight.
  final ValueChanged<Size> onPanelSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = formFillingProvider(document);
    final saving = ref.watch(provider.select((s) => s.saving));
    // On Windows its tools are in the toolbar (`windows_toolbar.dart`).
    if (saving) {
      return onWindows
          ? const SizedBox.shrink()
          : DockProgress(l10n.formSaving);
    }
    final field = ref.watch(provider.select((s) => s.field(s.typing)));
    if (field == null || field.isChoice) {
      return _FormDock(
        document: document,
        choosing: field,
        onSave: onSave,
        onPanelSize: onPanelSize,
      );
    }
    return FormTypingPanel(
      document: document,
      name: field.name,
      onSize: onPanelSize,
    );
  }
}

/// Previous and next field round how much is filled in, with Save beside
/// them. A list's choices ([choosing]) stand over it.
class _FormDock extends ConsumerWidget {
  const _FormDock({
    required this.document,
    required this.choosing,
    required this.onSave,
    required this.onPanelSize,
  });

  final OpenedDocument document;
  final FillableField? choosing;
  final VoidCallback onSave;
  final ValueChanged<Size> onPanelSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = formFillingProvider(document);
    final state = ref.watch(provider);
    final form = ref.read(provider.notifier);
    final fields = state.textFieldsAndLists;
    // Before the first when none has been opened yet.
    final at = fields.indexWhere((f) => f.name == state.lastTyped);
    VoidCallback? go(int to) =>
        to < 0 || to >= fields.length ? null : () => form.type(fields[to].name);
    final dock = FloatingDock(
      label: l10n.formMenu,
      tools: [
        if (fields.isNotEmpty)
          DockTool(
            icon: const Icon(Icons.keyboard_arrow_up),
            label: l10n.dockPrevious,
            onPressed: go(at - 1),
          ),
        _Filled(state),
        if (fields.isNotEmpty)
          DockTool(
            icon: const Icon(Icons.keyboard_arrow_down),
            label: l10n.dockNext,
            onPressed: go(at + 1),
          ),
      ],
      button: MainButton(
        icon: Icons.check,
        label: l10n.formSave,
        name: MainButtonName.under,
        round: true,
        onPressed: state.changed ? onSave : null,
      ),
    );
    final field = choosing;
    if (field == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!state.changed)
            DockHint(onWindows ? l10n.readerFormHint : l10n.formTapField),
          if (onWindows) const SizedBox(height: Tokens.space4) else dock,
        ],
      );
    }
    return PanelSize(
      onSize: onPanelSize,
      subject: (field.name, state.typingAt),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FieldChoicesPanel(
            field: field,
            chosen: state.values.choices[field.name],
            onChosen: (option) => form
              ..choose(field.name, option)
              ..type(null),
          ),
          if (onWindows) const SizedBox(height: Tokens.space4) else dock,
        ],
      ),
    );
  }
}

/// "4 of 9 filled" over a wick that burns down with it.
class _Filled extends StatelessWidget {
  const _Filled(this.state);

  final FormFillingState state;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final (filled, total) = (state.filledCount, state.answerable);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Tokens.space2),
      child: SizedBox(
        width: 104,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Semantics(
                liveRegion: true,
                child: Text(
                  // Only tick boxes: there's nothing to be "0 of 0" of.
                  total == 0
                      ? l10n.formTickedCount(state.tickedCount)
                      : l10n.formFilledCount(filled, total),
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: maxDockNameScale),
                  style: TextStyle(
                    fontSize: 14,
                    height: 18 / 14,
                    fontWeight: FontWeight.w700,
                    color: decor.onBar,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            if (total > 0)
              Wick(
                value: filled / total,
                colour: decor.barMark,
                track: decor.onBar.withValues(alpha: 0.3),
                small: true,
              ),
          ],
        ),
      ),
    );
  }
}

/// Typing in one text field: what it's called and which it is, the text,
/// previous and next field, and Done. Sits above the keyboard.
class FormTypingPanel extends ConsumerStatefulWidget {
  const FormTypingPanel({
    super.key,
    required this.document,
    required this.name,
    required this.onSize,
  });

  final OpenedDocument document;
  final String name;
  final ValueChanged<Size> onSize;

  @override
  ConsumerState<FormTypingPanel> createState() => _FormTypingPanelState();
}

class _FormTypingPanelState extends ConsumerState<FormTypingPanel> {
  late final FormFillingController _form = ref.read(
    formFillingProvider(widget.document).notifier,
  );
  late final TextEditingController _text = TextEditingController(
    text:
        ref
            .read(formFillingProvider(widget.document))
            .values
            .texts[widget.name] ??
        '',
  );

  /// The viewer has the focus after a tap on the page, so the box asks for
  /// it: `autofocus` only takes it when nothing else has it.
  final _focus = FocusNode();

  /// The first letter typed is a change for Undo; the rest join it.
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _askForFocus();
  }

  void _askForFocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted) _focus.requestFocus();
  });

  /// Another field: the same box, so the keyboard stays up.
  @override
  void didUpdateWidget(FormTypingPanel old) {
    super.didUpdateWidget(old);
    if (old.name == widget.name) return;
    final text =
        ref
            .read(formFillingProvider(widget.document))
            .values
            .texts[widget.name] ??
        '';
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _changed = false;
    _askForFocus();
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _form.setText(widget.name, text, sameChange: _changed);
    _changed = true;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(formFillingProvider(widget.document));
    final field = state.field(widget.name);
    if (field == null) return const SizedBox.shrink();
    final fields = state.textFieldsAndLists;
    final at = fields.indexWhere((f) => f.name == widget.name);
    final last = at == fields.length - 1;
    void go(int by) => _form.type(fields[at + by].name);
    final most = field.maxLength;
    final length = (state.values.texts[field.name] ?? '').length;
    final place = l10n.formFieldPlace(at + 1, fields.length);
    return TypingPanel(
      onSize: widget.onSize,
      label: field.label,
      place: place,
      // Another field may be out of sight, whatever the panel's size.
      subject: (widget.name, state.typingAt),
      field: TextField(
        controller: _text,
        focusNode: _focus,
        onChanged: _onChanged,
        // Or Flutter moves the focus elsewhere at "next".
        onEditingComplete: () {},
        obscureText: field.first.secret,
        maxLines: !field.first.multiline
            ? 1
            : isShortScreen(context)
            ? 2
            : 4,
        minLines: 1,
        keyboardType: field.first.multiline
            ? TextInputType.multiline
            : TextInputType.text,
        textInputAction: field.first.multiline
            ? TextInputAction.newline
            : last
            ? TextInputAction.done
            : TextInputAction.next,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: field.first.multiline
            ? null
            : (_) => last ? _form.type(null) : go(1),
        inputFormatters: [
          if (!field.first.multiline) FilteringTextInputFormatter.deny('\n'),
          if (most > 0) _FieldLimit(most),
        ],
        decoration: TypingPanel.decoration(
          context,
          label: field.label,
          place: place,
          // Only once it matters: many forms set a limit of 100
          // or more on every field.
          counter: most > 0 && most - length <= 20
              ? l10n.formFieldLength(length, most)
              : null,
        ),
      ),
      buttons: [
        IconButton(
          icon: Icon(
            onWindows ? WindowsIcons.chevronUp : Icons.keyboard_arrow_up,
          ),
          tooltip: l10n.formPreviousField,
          onPressed: at > 0 ? () => go(-1) : null,
        ),
        IconButton(
          icon: Icon(
            onWindows ? WindowsIcons.chevronDown : Icons.keyboard_arrow_down,
          ),
          tooltip: l10n.formNextField,
          onPressed: !last ? () => go(1) : null,
        ),
        const Spacer(),
        FilledButton(
          style: onWindows
              ? null
              : FilledButton.styleFrom(minimumSize: const Size(64, 44)),
          onPressed: () => _form.type(null),
          child: Text(l10n.formDone),
        ),
      ],
    );
  }
}

/// Stops at a field's most characters, counted the way PDFs do: an emoji is
/// two. A letter is never cut in half.
class _FieldLimit extends TextInputFormatter {
  const _FieldLimit(this.most);

  final int most;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.length <= most ||
        newValue.text.length <= oldValue.text.length) {
      return newValue;
    }
    // A full field takes nothing more, wherever the cursor is.
    if (oldValue.text.length >= most) return oldValue;
    final kept = StringBuffer();
    for (final letter in newValue.text.characters) {
      if (kept.length + letter.length > most) break;
      kept.write(letter);
    }
    final text = kept.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// "This PDF is a form", with Fill in, offered once when a form opens.
class FormCard extends ConsumerWidget {
  const FormCard({super.key, required this.document, required this.onFill});

  final OpenedDocument document;
  final VoidCallback onFill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = formFillingProvider(document);
    // Not over another tool's bars and hints: it comes back afterwards.
    final reading = ref.watch(
      readerProvider(document).select(
        (s) =>
            !s.searchOpen && !s.placingNote && !s.drawing && s.selected == null,
      ),
    );
    final signing = ref.watch(
      signingProvider(document).select((s) => s.active),
    );
    final recognising = ref.watch(ocrJobProvider(document)) is OcrRunning;
    final offer = ref.watch(provider.select((s) => s.offerCard));
    if (!offer || !reading || signing || recognising) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Center(
      child: ConstrainedBox(
        // Wider with large text, so the words keep a line or two.
        constraints: BoxConstraints(maxWidth: large ? 720 : 480),
        child: Card(
          color: onWindows
              ? scheme.surfaceContainerLowest
              : scheme.surfaceContainerHigh,
          elevation: 3,
          margin: EdgeInsets.zero,
          // As [FloatingPanel] there.
          shape: onWindows
              ? RoundedRectangleBorder(
                  side: BorderSide(color: scheme.outlineVariant),
                  borderRadius: BorderRadius.circular(8),
                )
              : null,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Tokens.space4,
              Tokens.space3,
              Tokens.space1,
              Tokens.space3,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final text = MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.formCardTitle,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        l10n.formCardBody,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
                final fillIn = FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: Size(64, onWindows ? 32 : 44),
                  ),
                  onPressed: onFill,
                  child: Text(l10n.formCardFillIn),
                );
                final notNow = IconButton(
                  icon: Icon(onWindows ? WindowsIcons.clear : Icons.close),
                  tooltip: l10n.formCardNotNow,
                  onPressed: ref.read(provider.notifier).dismissCard,
                );
                final icon = Icon(
                  onWindows ? WindowsIcons.form : Icons.edit_note,
                  color: scheme.primary,
                );
                // With large text the buttons go under the words, which
                // would otherwise be squeezed into a narrow column.
                if (large && constraints.maxWidth < 560) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          icon,
                          const SizedBox(width: Tokens.space3),
                          Expanded(child: text),
                          notNow,
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          end: Tokens.space3,
                        ),
                        child: Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: fillIn,
                        ),
                      ),
                    ],
                  );
                }
                return Row(
                  children: [
                    icon,
                    const SizedBox(width: Tokens.space3),
                    Expanded(child: text),
                    const SizedBox(width: Tokens.space2),
                    fillIn,
                    notNow,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
