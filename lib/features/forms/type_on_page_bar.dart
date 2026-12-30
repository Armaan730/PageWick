import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/theme/tokens.dart';
import '../../core/platform/on_windows.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../sign/signing.dart';
import 'panel_size.dart';

/// The reader's bottom bar while typing on a form without fields: what a
/// tap adds (text or a tick) and Save, or, while text is typed, the typing
/// panel.
class TypeOnPageBar extends ConsumerWidget {
  const TypeOnPageBar({
    super.key,
    required this.document,
    required this.onSave,
    required this.onPanelSize,
  });

  final OpenedDocument document;
  final VoidCallback onSave;

  /// The typing panel's size whenever it changes, so the text can be kept
  /// in sight.
  final ValueChanged<Size> onPanelSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = signingProvider(document);
    final saving = ref.watch(provider.select((s) => s.saving));
    // On Windows its tools are in the toolbar (`windows_toolbar.dart`).
    if (saving) {
      return onWindows
          ? const SizedBox.shrink()
          : DockProgress(l10n.formSaving);
    }
    final editing = ref.watch(
      provider.select((s) => s.editing == null ? null : s.selected),
    );
    if (editing != null) {
      return _TextPanel(
        key: ValueKey(editing),
        document: document,
        onSize: onPanelSize,
      );
    }
    final (tool, count) = ref.watch(
      provider.select((s) => (s.tool, s.placed.length)),
    );
    final hint = tool == TypeTool.text
        ? (onWindows ? l10n.readerTypeHint : l10n.formFlatTapText)
        : (onWindows ? l10n.readerTickHint : l10n.formFlatTapTick);
    if (onWindows) {
      return Padding(
        padding: const EdgeInsets.only(bottom: Tokens.space4),
        child: count == 0 ? DockHint(hint) : null,
      );
    }

    final signing = ref.read(provider.notifier);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (count == 0) DockHint(hint),
        FloatingDock(
          label: l10n.formFlatTools,
          tools: [
            DockTool(
              icon: const Icon(Icons.title),
              label: l10n.formFlatText,
              roomy: true,
              chosen: tool == TypeTool.text,
              onPressed: () => signing.setTool(TypeTool.text),
            ),
            DockTool(
              icon: const Icon(Icons.check_box_outlined),
              label: l10n.formFlatTick,
              roomy: true,
              chosen: tool == TypeTool.tick,
              onPressed: () => signing.setTool(TypeTool.tick),
            ),
          ],
          button: MainButton(
            icon: Icons.check,
            label: l10n.formSave,
            name: MainButtonName.under,
            round: true,
            onPressed: count > 0 ? onSave : null,
          ),
        ),
      ],
    );
  }
}

/// Typing the selected text: the text, its size, and Done. Sits above the
/// keyboard.
class _TextPanel extends ConsumerStatefulWidget {
  const _TextPanel({super.key, required this.document, required this.onSize});

  final OpenedDocument document;
  final ValueChanged<Size> onSize;

  @override
  ConsumerState<_TextPanel> createState() => _TextPanelState();
}

class _TextPanelState extends ConsumerState<_TextPanel> {
  late final SigningController _signing = ref.read(
    signingProvider(widget.document).notifier,
  );
  late final TextEditingController _text = TextEditingController(
    text: ref.read(signingProvider(widget.document)).editing?.text ?? '',
  );

  /// The viewer has the focus after a tap on the page, so the box asks for
  /// it: `autofocus` only takes it when nothing else has it.
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Leaving an empty text for the next one takes it away, and the next one
    // gets its number: this panel stays, and shows the other text.
    ref.listen(
      signingProvider(widget.document).select((s) => s.editing?.text),
      (_, text) {
        if (text == null || text == _text.text) return;
        _text.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      },
    );
    final points = ref.watch(
      signingProvider(widget.document).select(
        (s) => s.selected == null || s.editing == null
            ? null
            : textPoints(s.placed[s.selected!]).round(),
      ),
    );
    return TypingPanel(
      onSize: widget.onSize,
      label: l10n.formTextOnPage,
      field: TextField(
        controller: _text,
        focusNode: _focus,
        onChanged: _signing.setText,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (_) => _signing.select(null),
        decoration: TypingPanel.decoration(
          context,
          label: l10n.formTextOnPage,
          hint: l10n.formTypeHere,
        ),
      ),
      buttons: [
        Expanded(
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.text_decrease),
                tooltip: l10n.formSmaller,
                onPressed: () => _signing.resizeText(-1),
              ),
              // Smaller when large text leaves it too little room.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 44),
                    child: Text(
                      points == null ? '' : l10n.formTextSize(points),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.text_increase),
                tooltip: l10n.formLarger,
                onPressed: () => _signing.resizeText(1),
              ),
            ],
          ),
        ),
        FilledButton(
          style: onWindows
              ? null
              : FilledButton.styleFrom(minimumSize: const Size(64, 44)),
          onPressed: () => _signing.select(null),
          child: Text(l10n.formDone),
        ),
      ],
    );
  }
}
