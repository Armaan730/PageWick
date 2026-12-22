import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import '../opening/open_document.dart';
import '../tools/tool_bar.dart';
import 'form_filling.dart';

/// The reader's top bar while filling in a form: a way out, what's going
/// on, and Undo.
class FormTopBar extends ConsumerWidget {
  const FormTopBar({
    super.key,
    required this.document,
    required this.onClose,
    this.title,
  });

  final OpenedDocument document;
  final VoidCallback onClose;

  /// "Fill in" unless said otherwise.
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final decor = PageWickDecor.of(context);
    final provider = formFillingProvider(document);
    final canUndo = ref.watch(
      provider.select((s) => s.history.isNotEmpty && !s.saving),
    );
    return AppBar(
      backgroundColor: decor.barBackground,
      foregroundColor: decor.onBar,
      shape: Border(bottom: decor.barEdge),
      leading: IconButton(
        icon: const Icon(Icons.close),
        tooltip: l10n.formStop,
        onPressed: onClose,
      ),
      // As high as the reader's own bar, so the pages don't move.
      title: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title ?? l10n.formTitle,
              style: TextStyle(height: 1.2, color: decor.onBar),
            ),
            Text(
              document.displayName,
              maxLines: 1,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: decor.onBar),
            ),
          ],
        ),
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.undo),
          tooltip: l10n.undo,
          onPressed: canUndo ? ref.read(provider.notifier).undo : null,
        ),
      ],
    );
  }
}

/// The reader's bottom bar while filling in a form: how much is filled in
/// and Save, or, while a field is typed in, the typing panel.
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
    if (saving) return ToolBarProgress(label: l10n.formSaving);
    final typing = ref.watch(provider.select((s) => s.typing));
    if (typing != null) {
      return FormTypingPanel(
        key: ValueKey(typing),
        document: document,
        name: typing,
        onSize: onPanelSize,
      );
    }
    final (filled, total, changed) = ref.watch(
      provider.select((s) => (s.filledCount, s.answerable, s.changed)),
    );
    return ToolBar(
      title: l10n.formFilledCount(filled, total),
      detail: l10n.formTapField,
      actions: [
        ToolBarButton(label: l10n.formSave, onPressed: changed ? onSave : null),
      ],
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

  /// The first letter typed is a change for Undo; the rest join it.
  bool _changed = false;
  Size? _reported;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _form.setText(widget.name, text, sameChange: _changed);
    _changed = true;
  }

  void _report() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final size = context.size;
      if (size == null || size == _reported) return;
      _reported = size;
      widget.onSize(size);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = ref.watch(formFillingProvider(widget.document));
    final field = state.field(widget.name);
    if (field == null) return const SizedBox.shrink();
    final fields = state.textFields;
    final at = fields.indexWhere((f) => f.name == widget.name);
    final last = at == fields.length - 1;
    void go(int by) => _form.type(fields[at + by].name);
    // Again whenever the keyboard comes or goes.
    MediaQuery.viewInsetsOf(context);
    _report();
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    return Material(
      color: scheme.surfaceContainerLow,
      shape: Border(top: BorderSide(color: scheme.outlineVariant)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: readableInsets(
            context,
            const EdgeInsets.fromLTRB(
              Tokens.space4,
              Tokens.space3,
              Tokens.space4,
              Tokens.space1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _text,
                autofocus: true,
                onChanged: _onChanged,
                obscureText: field.first.secret,
                maxLines: field.first.multiline ? 4 : 1,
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
                  if (!field.first.multiline)
                    FilteringTextInputFormatter.deny('\n'),
                ],
                decoration: InputDecoration(
                  labelText: field.label,
                  suffixText: l10n.formFieldPlace(at + 1, fields.length),
                  suffixStyle: muted,
                  border: const OutlineInputBorder(),
                ),
              ),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up),
                    tooltip: l10n.formPreviousField,
                    onPressed: at > 0 ? () => go(-1) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_down),
                    tooltip: l10n.formNextField,
                    onPressed: !last ? () => go(1) : null,
                  ),
                  const Spacer(),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(64, 44),
                    ),
                    onPressed: () => _form.type(null),
                    child: Text(l10n.formDone),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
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
    if (!ref.watch(provider.select((s) => s.offerCard))) {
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
          color: scheme.surfaceContainerHigh,
          elevation: 3,
          margin: EdgeInsets.zero,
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
                    minimumSize: const Size(64, 44),
                  ),
                  onPressed: onFill,
                  child: Text(l10n.formCardFillIn),
                );
                final notNow = IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: l10n.formCardNotNow,
                  onPressed: ref.read(provider.notifier).dismissCard,
                );
                final icon = Icon(Icons.edit_note, color: scheme.primary);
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
