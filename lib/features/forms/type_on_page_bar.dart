import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/parts/floating_dock.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../sign/signing.dart';
import '../tools/tool_bar.dart';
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

  static const _switchWidth = 184.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final provider = signingProvider(document);
    final saving = ref.watch(provider.select((s) => s.saving));
    final floating = PageWickDecor.of(context).floatingBars;
    if (saving) return ToolBarProgress(label: l10n.formSaving);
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
        ? l10n.formFlatTapText
        : l10n.formFlatTapTick;
    if (floating) {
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
    return ToolBar(
      leading: _ToolSwitch(document: document, tool: tool),
      leadingWidth: _switchWidth,
      title: hint,
      detail: l10n.signAdded(count),
      actions: [
        ToolBarButton(
          label: l10n.formSave,
          onPressed: count > 0 ? onSave : null,
        ),
      ],
    );
  }
}

/// Text or Tick: what the next tap on the page adds.
class _ToolSwitch extends ConsumerWidget {
  const _ToolSwitch({required this.document, required this.tool});

  final OpenedDocument document;
  final TypeTool tool;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    Widget option(TypeTool value, IconData icon, String label) {
      final on = value == tool;
      return Expanded(
        child: Semantics(
          inMutuallyExclusiveGroup: true,
          checked: on,
          button: true,
          excludeSemantics: true,
          label: label,
          onTap: () =>
              ref.read(signingProvider(document).notifier).setTool(value),
          child: Material(
            color: on ? decor.barMark : Colors.transparent,
            child: InkWell(
              onTap: () =>
                  ref.read(signingProvider(document).notifier).setTool(value),
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Tokens.space2,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          icon,
                          size: 20,
                          color: on ? decor.onBarMark : decor.onBar,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: TextStyle(
                            fontWeight: FontWeight.w500,
                            color: on ? decor.onBarMark : decor.onBar,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: l10n.formFlatTools,
      container: true,
      child: Container(
        // 48 inside the border, for each option's tap target.
        height: 50,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          border: Border.all(color: decor.onBar),
          borderRadius: BorderRadius.circular(Tokens.space2 + 2),
        ),
        child: Row(
          children: [
            option(TypeTool.text, Icons.title, l10n.formFlatText),
            option(TypeTool.tick, Icons.check, l10n.formFlatTick),
          ],
        ),
      ),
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
    final points = ref.watch(
      signingProvider(widget.document).select(
        (s) => s.selected == null || s.editing == null
            ? null
            : textPoints(s.placed[s.selected!]).round(),
      ),
    );
    return TypingPanel(
      onSize: widget.onSize,
      field: TextField(
        controller: _text,
        focusNode: _focus,
        onChanged: _signing.setText,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (_) => _signing.select(null),
        decoration: InputDecoration(
          labelText: l10n.formTextOnPage,
          hintText: l10n.formTypeHere,
          border: TypingPanel.border(context),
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
          style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
          onPressed: () => _signing.select(null),
          child: Text(l10n.formDone),
        ),
      ],
    );
  }
}
