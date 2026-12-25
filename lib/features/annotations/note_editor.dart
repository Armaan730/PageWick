import 'package:material_ui/material_ui.dart';

import '../../app/parts/typing_dialog.dart';
import '../../l10n/app_localizations.dart';

/// What the user did in the note editor.
sealed class NoteEdit {
  const NoteEdit();
}

class NoteSaved extends NoteEdit {
  const NoteSaved(this.text);
  final String text;
}

class NoteDeleted extends NoteEdit {
  const NoteDeleted();
}

/// Opens the editor for a new note, or for an existing one with [text] (it
/// can then also be deleted). Null when the user cancels. With [comment]
/// it's titled as a comment on marked text instead of a sticky note.
Future<NoteEdit?> showNoteEditor(
  BuildContext context, {
  String? text,
  bool comment = false,
}) => showDialog<NoteEdit>(
  context: context,
  builder: (_) => _NoteEditor(text: text, comment: comment),
);

class _NoteEditor extends StatefulWidget {
  const _NoteEditor({this.text, this.comment = false});

  final String? text;
  final bool comment;

  @override
  State<_NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<_NoteEditor> {
  late final _field = TextEditingController(text: widget.text);

  bool get _existing => widget.text != null;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void close([NoteEdit? result]) => Navigator.of(context).pop(result);
    return TypingDialog(
      title: widget.comment ? l10n.commentTitle : l10n.noteTitle,
      content: SizedBox(
        width: 400,
        child: TextField(
          controller: _field,
          // A new note is for writing; an existing one is usually opened to
          // read, so the keyboard waits for a tap.
          autofocus: !_existing,
          minLines: 3,
          maxLines: 8,
          maxLength: 2000,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(
            hintText: widget.comment ? l10n.commentHint : l10n.noteHint,
            border: const OutlineInputBorder(),
            // The limit is far beyond a note; counting towards it is noise.
            counterText: '',
          ),
        ),
      ),
      actions: [
        if (_existing)
          TextButton(
            onPressed: () => close(const NoteDeleted()),
            child: Text(l10n.noteDelete),
          ),
        TextButton(onPressed: close, child: Text(l10n.cancel)),
        // Save only once there's something to save.
        ListenableBuilder(
          listenable: _field,
          builder: (context, _) {
            final text = _field.text.trim();
            return FilledButton(
              onPressed: text.isEmpty ? null : () => close(NoteSaved(text)),
              child: Text(l10n.noteSave),
            );
          },
        ),
      ],
    );
  }
}
