import 'package:flutter/foundation.dart' show immutable, mapEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/pdf/pdf_service.dart';
import '../opening/open_document.dart';
import '../sign/signature.dart';

/// One field of a form, with its places on the pages ([widgets]): a group
/// of round buttons is one field with a place per button.
@immutable
class FillableField {
  const FillableField({required this.name, required this.widgets});

  final String name;

  /// In the order the PDF has them; never empty.
  final List<PdfFormWidget> widgets;

  PdfFormWidget get first => widgets.first;
  PdfFieldKind get kind => first.kind;

  /// What it's called on screen: the PDF author's name for people, else the
  /// field's own name made readable ("applicant.phone" → "Phone").
  String get label => first.label ?? readableFieldName(name);

  bool get isText => kind == PdfFieldKind.text;
  bool get isChoice =>
      kind == PdfFieldKind.comboBox || kind == PdfFieldKind.listBox;

  /// The most characters it takes; 0 when there's no limit.
  int get maxLength => widgets
      .map((widget) => widget.maxLength)
      .firstWhere((limit) => limit > 0, orElse: () => 0);

  /// The pages it has a place on.
  List<int> get pages => {for (final widget in widgets) widget.page}.toList();

  /// The choices to offer: a blank one stands for nothing chosen yet.
  List<(int, String)> get choices => [
    for (final (index, option) in first.options.indexed)
      if (option.trim().isNotEmpty) (index, option),
  ];
}

/// A field's name as a label: its last part, words split, first letter
/// capital. "applicant.phone" → "Phone", "dateOfBirth" → "Date of birth",
/// "Text1" → "Text 1".
String readableFieldName(String name) {
  final last = name
      .split('.')
      .lastWhere((part) => part.trim().isNotEmpty, orElse: () => name);
  final words = last
      .replaceAll(RegExp(r'[_\-]+'), ' ')
      .replaceAllMapped(
        RegExp(r'(?<=[a-z])(?=[A-Z])|(?<=[A-Za-z])(?=\d)'),
        (_) => ' ',
      )
      .trim()
      .split(RegExp(r'\s+'));
  if (words.isEmpty || words.first.isEmpty) return name;
  final text = [
    for (final (i, word) in words.indexed)
      // Leave "ID", "PIN" and the like as they are.
      i > 0 && word != word.toUpperCase() ? word.toLowerCase() : word,
  ].join(' ');
  return text[0].toUpperCase() + text.substring(1);
}

/// The fields PageWick can fill in, in reading order: page by page, then
/// down the page, then across. A list with nothing but blank choices is left
/// out: there's no answer to give.
List<FillableField> fillableFields(PdfForm form) {
  final byName = <String, List<PdfFormWidget>>{};
  for (final widget in form.widgets) {
    if (!widget.fillable) continue;
    (byName[widget.name] ??= []).add(widget);
  }
  final fields = [
    for (final MapEntry(:key, :value) in byName.entries)
      if (FillableField(name: key, widgets: value) case final field
          when !field.isChoice || field.choices.isNotEmpty)
        field,
  ];
  int place(PdfFormWidget a, PdfFormWidget b) {
    if (a.page != b.page) return a.page.compareTo(b.page);
    // Within a couple of points counts as the same line.
    if ((a.rect.top - b.rect.top).abs() > 2) {
      return b.rect.top.compareTo(a.rect.top);
    }
    return a.rect.left.compareTo(b.rect.left);
  }

  fields.sort((a, b) => place(a.first, b.first));
  return fields;
}

/// Where a widget is: its page and its annotation's index there.
typedef WidgetKey = (int page, int index);

WidgetKey keyOf(PdfFormWidget widget) => (widget.page, widget.index);

/// What has been filled in. Text, choices and round buttons by field name;
/// tick boxes by widget: of a field's boxes, only those standing for the
/// same answer can be on together.
@immutable
class FormValues {
  const FormValues({
    this.texts = const {},
    this.choices = const {},
    this.radios = const {},
    this.checks = const {},
    this.signatures = const {},
  });

  /// As the PDF has them.
  factory FormValues.of(List<FillableField> fields) {
    final texts = <String, String>{};
    final choices = <String, int>{};
    final radios = <String, String>{};
    final checks = <WidgetKey, bool>{};
    for (final field in fields) {
      switch (field.kind) {
        case PdfFieldKind.text:
          texts[field.name] = field.first.value;
        case PdfFieldKind.comboBox || PdfFieldKind.listBox:
          final chosen = field.first.selected;
          if (chosen.isNotEmpty) choices[field.name] = chosen.first;
        case PdfFieldKind.radio:
          for (final widget in field.widgets) {
            if (widget.checked) radios[field.name] = widget.exportValue;
          }
        case PdfFieldKind.checkBox:
          for (final widget in field.widgets) {
            checks[keyOf(widget)] = widget.checked;
          }
        case PdfFieldKind.signature || PdfFieldKind.other:
          break;
      }
    }
    return FormValues(
      texts: texts,
      choices: choices,
      radios: radios,
      checks: checks,
    );
  }

  final Map<String, String> texts;
  final Map<String, int> choices;
  final Map<String, String> radios;
  final Map<WidgetKey, bool> checks;
  final Map<String, Signature> signatures;

  FormValues copyWith({
    Map<String, String>? texts,
    Map<String, int>? choices,
    Map<String, String>? radios,
    Map<WidgetKey, bool>? checks,
    Map<String, Signature>? signatures,
  }) => FormValues(
    texts: texts ?? this.texts,
    choices: choices ?? this.choices,
    radios: radios ?? this.radios,
    checks: checks ?? this.checks,
    signatures: signatures ?? this.signatures,
  );

  /// Whether [field] has something in it (a tick box never counts: an
  /// unticked box is an answer too).
  bool filled(FillableField field) => switch (field.kind) {
    PdfFieldKind.text => (texts[field.name] ?? '').trim().isNotEmpty,
    PdfFieldKind.comboBox || PdfFieldKind.listBox => field.choices.any(
      (choice) => choice.$1 == choices[field.name],
    ),
    PdfFieldKind.radio => radios.containsKey(field.name),
    PdfFieldKind.signature => signatures.containsKey(field.name),
    PdfFieldKind.checkBox || PdfFieldKind.other => false,
  };

  bool checked(PdfFormWidget widget) => switch (widget.kind) {
    PdfFieldKind.radio => radios[widget.name] == widget.exportValue,
    _ => checks[keyOf(widget)] ?? false,
  };

  @override
  bool operator ==(Object other) =>
      other is FormValues &&
      mapEquals(other.texts, texts) &&
      mapEquals(other.choices, choices) &&
      mapEquals(other.radios, radios) &&
      mapEquals(other.checks, checks) &&
      mapEquals(other.signatures, signatures);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(texts.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(choices.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(radios.entries.map((e) => (e.key, e.value))),
    Object.hashAllUnordered(checks.entries.map((e) => (e.key, e.value))),
    signatures.length,
  );
}

/// What to write into the PDF: every value that differs from what it has.
/// Signatures aren't among them: they're drawn on the page
/// (`signatureStamps`).
List<PdfFieldEntry> changedEntries(
  List<FillableField> fields,
  FormValues original,
  FormValues now,
) {
  final entries = <PdfFieldEntry>[];
  for (final field in fields) {
    final first = field.first;
    final pages = field.pages;
    switch (field.kind) {
      case PdfFieldKind.text:
        final text = now.texts[field.name] ?? '';
        if (text != (original.texts[field.name] ?? '')) {
          entries.add(
            PdfTextEntry(
              page: first.page,
              index: first.index,
              name: field.name,
              text: text,
              alsoOn: pages,
            ),
          );
        }
      case PdfFieldKind.comboBox || PdfFieldKind.listBox:
        final option = now.choices[field.name];
        if (option != null && option != original.choices[field.name]) {
          entries.add(
            PdfChoiceEntry(
              page: first.page,
              index: first.index,
              name: field.name,
              option: option,
              alsoOn: pages,
            ),
          );
        }
      case PdfFieldKind.radio:
        final on = now.radios[field.name];
        if (on == null || on == original.radios[field.name]) continue;
        final widget = field.widgets.firstWhere((w) => w.exportValue == on);
        entries.add(
          PdfCheckEntry(
            page: widget.page,
            index: widget.index,
            name: field.name,
            checked: true,
            alsoOn: pages,
          ),
        );
      case PdfFieldKind.checkBox:
        bool changed(PdfFormWidget widget) =>
            now.checked(widget) != original.checked(widget);
        if (!field.widgets.any(changed)) continue;
        // One box is enough, as the field has one answer: the box ticked,
        // or, when none is any more, the one that was.
        final widget = field.widgets.firstWhere(
          now.checked,
          orElse: () => field.widgets.firstWhere(changed),
        );
        entries.add(
          PdfCheckEntry(
            page: widget.page,
            index: widget.index,
            name: field.name,
            checked: now.checked(widget),
            alsoOn: pages,
          ),
        );
      case PdfFieldKind.signature || PdfFieldKind.other:
        break;
    }
  }
  return entries;
}

/// Filling in a form: its fields once read, what's been filled in, and the
/// field being typed in. Nothing is in the PDF until a filled-in copy is
/// saved.
@immutable
class FormFillingState {
  const FormFillingState({
    this.form,
    this.fields = const [],
    this.original = const FormValues(),
    this.values = const FormValues(),
    this.active = false,
    this.typing,
    this.typingAt,
    this.lastTyped,
    this.saving = false,
    this.cardDismissed = false,
    this.history = const [],
  });

  /// Null until the PDF's form has been read.
  final PdfForm? form;
  final List<FillableField> fields;
  final FormValues original;
  final FormValues values;

  /// The reader's bars make way for filling in's.
  final bool active;

  /// The text field being typed in, by name, or the
  /// list whose choices show over the dock.
  final String? typing;

  /// The box tapped to type in it, when the field has several.
  final PdfFormWidget? typingAt;

  /// [typing], or the field it was before it was closed: the dock's
  /// Previous and Next go on from there.
  final String? lastTyped;
  final bool saving;

  /// The "This PDF is a form" card was closed: not offered again while the
  /// document is open.
  final bool cardDismissed;

  /// Earlier [values], for Undo.
  final List<FormValues> history;

  bool get hasFields => fields.isNotEmpty;

  /// Whether the "This PDF is a form" card shows.
  bool get offerCard =>
      !active && !cardDismissed && hasFields && (form?.fillingAllowed ?? false);

  bool get changed => values != original;

  /// Whether Undo would change something: a letter typed and deleted again
  /// leaves a step that doesn't.
  bool get canUndo => history.any((earlier) => earlier != values);

  /// The fields a value can be given (tick boxes aside).
  int get answerable =>
      fields.where((field) => field.kind != PdfFieldKind.checkBox).length;

  /// The tick boxes that are on.
  int get tickedCount => fields
      .expand((field) => field.widgets)
      .where((w) => w.kind == PdfFieldKind.checkBox && values.checked(w))
      .length;

  int get filledCount => fields
      .where((f) => f.kind != PdfFieldKind.checkBox && values.filled(f))
      .length;

  /// The text fields, in order: previous and next go through these.
  List<FillableField> get textFields => [
    for (final field in fields)
      if (field.isText) field,
  ];

  /// The text fields and lists, in order: previous and next go through
  /// these.
  List<FillableField> get textFieldsAndLists => [
    for (final field in fields)
      if (field.isText || field.isChoice) field,
  ];

  FillableField? field(String? name) {
    if (name == null) return null;
    for (final field in fields) {
      if (field.name == name) return field;
    }
    return null;
  }

  FormFillingState _with({
    PdfForm? form,
    List<FillableField>? fields,
    FormValues? original,
    FormValues? values,
    bool? active,
    Object? typing = _keep,
    PdfFormWidget? typingAt,
    Object? lastTyped = _keep,
    bool? saving,
    bool? cardDismissed,
    List<FormValues>? history,
  }) => FormFillingState(
    form: form ?? this.form,
    fields: fields ?? this.fields,
    original: original ?? this.original,
    values: values ?? this.values,
    active: active ?? this.active,
    typing: identical(typing, _keep) ? this.typing : typing as String?,
    typingAt: identical(typing, _keep) ? this.typingAt : typingAt,
    lastTyped: identical(lastTyped, _keep)
        ? this.lastTyped
        : lastTyped as String?,
    saving: saving ?? this.saving,
    cardDismissed: cardDismissed ?? this.cardDismissed,
    history: history ?? this.history,
  );

  static const _keep = Object();
}

class FormFillingController extends Notifier<FormFillingState> {
  FormFillingController(this.document);

  final OpenedDocument document;

  @override
  FormFillingState build() => const FormFillingState();

  /// The PDF's form, once read.
  void setForm(PdfForm form) {
    final fields = fillableFields(form);
    final values = FormValues.of(fields);
    state = state._with(
      form: form,
      fields: fields,
      original: values,
      values: values,
    );
  }

  void dismissCard() => state = state._with(cardDismissed: true);

  void start() => state = state._with(active: true, cardDismissed: true);

  /// Back to reading: what was filled in is dropped.
  void stop() => state = state._with(
    active: false,
    values: state.original,
    typing: null,
    lastTyped: null,
    saving: false,
    history: const [],
  );

  void setSaving(bool saving) =>
      state = state._with(saving: saving, typing: null);

  void _change(FormValues values) {
    if (values == state.values) return;
    state = state._with(
      values: values,
      history: [...state.history, state.values],
    );
  }

  /// Starts typing in [name], keeping what's typed in the field being left
  /// as one change. [at] is the box tapped, if one was.
  void type(String? name, {PdfFormWidget? at}) => state = state._with(
    typing: name,
    typingAt: at,
    lastTyped: name ?? state.lastTyped,
  );

  /// The text of [name] while it's typed in: one change for Undo however
  /// many letters, made when the first letter is.
  void setText(String name, String text, {required bool sameChange}) {
    final values = state.values.copyWith(
      texts: {...state.values.texts, name: text},
    );
    if (sameChange && state.history.isNotEmpty) {
      state = state._with(values: values);
    } else {
      _change(values);
    }
  }

  void choose(String name, int option) => _change(
    state.values.copyWith(choices: {...state.values.choices, name: option}),
  );

  void toggle(PdfFormWidget widget) {
    final values = state.values;
    if (widget.kind == PdfFieldKind.radio) {
      // As on paper and in other apps: choosing another is the way to
      // change it.
      if (values.radios[widget.name] == widget.exportValue) return;
      _change(
        values.copyWith(
          radios: {...values.radios, widget.name: widget.exportValue},
        ),
      );
      return;
    }
    final on = !values.checked(widget);
    final checks = {...values.checks};
    final boxes = state.field(widget.name)?.widgets ?? [widget];
    for (final box in boxes) {
      if (box.exportValue == widget.exportValue) {
        checks[keyOf(box)] = on;
      } else if (on) {
        // Yes and No as two boxes of one field: the PDF keeps one answer.
        checks[keyOf(box)] = false;
      }
    }
    _change(values.copyWith(checks: checks));
  }

  void sign(String name, Signature? signature) {
    final signatures = {...state.values.signatures};
    signature == null ? signatures.remove(name) : signatures[name] = signature;
    _change(state.values.copyWith(signatures: signatures));
  }

  void undo() {
    final step = state.history.lastIndexWhere(
      (earlier) => earlier != state.values,
    );
    if (step < 0) return;
    state = state._with(
      values: state.history[step],
      history: state.history.sublist(0, step),
      typing: null,
    );
  }
}

/// One per open document, kept while its reader is open.
final formFillingProvider = NotifierProvider.autoDispose
    .family<FormFillingController, FormFillingState, OpenedDocument>(
      FormFillingController.new,
    );
