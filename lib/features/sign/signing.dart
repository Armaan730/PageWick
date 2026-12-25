import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../opening/open_document.dart';
import 'signature.dart';
import 'stamps.dart';

/// What a tap on the page adds while typing on a form without fields.
enum TypeTool { text, tick }

/// Signing a document: what's waiting to be placed, and what has been.
/// Nothing is in the PDF until a signed copy is saved.
///
/// Typing on the page ([typing]: *Fill in form* on a form without fields)
/// places text and ticks the same way, where the page is tapped.
@immutable
class SigningState {
  const SigningState({
    this.holding,
    this.placed = const [],
    this.selected,
    this.saving = false,
    this.unsaved = const [],
    this.typing = false,
    this.tool = TypeTool.text,
  });

  /// Goes where the next tap on a page is.
  final Stamp? holding;

  final List<PlacedStamp> placed;

  /// The one with a frame round it, to move, resize or remove (an index
  /// into [placed]).
  final int? selected;

  final bool saving;

  /// Signatures drawn without *Keep it for next time*: offered again while
  /// this document is open, then gone.
  final List<Signature> unsaved;

  /// Typing on a form without fields, rather than signing.
  final bool typing;
  final TypeTool tool;

  /// The reader's bars make way for signing's.
  bool get active => holding != null || placed.isNotEmpty || typing;

  /// The text being typed: the selected stamp, when it's text and the page
  /// is being typed on.
  TextStamp? get editing {
    final index = selected;
    if (!typing || index == null || index >= placed.length) return null;
    final stamp = placed[index].stamp;
    return stamp is TextStamp ? stamp : null;
  }

  SigningState _with({
    Object? holding = _keep,
    List<PlacedStamp>? placed,
    Object? selected = _keep,
    bool? saving,
    List<Signature>? unsaved,
    bool? typing,
    TypeTool? tool,
  }) => SigningState(
    holding: identical(holding, _keep) ? this.holding : holding as Stamp?,
    placed: placed ?? this.placed,
    selected: identical(selected, _keep) ? this.selected : selected as int?,
    saving: saving ?? this.saving,
    unsaved: unsaved ?? this.unsaved,
    typing: typing ?? this.typing,
    tool: tool ?? this.tool,
  );

  static const _keep = Object();
}

class SigningController extends Notifier<SigningState> {
  SigningController(this.document);

  final OpenedDocument document;

  @override
  SigningState build() => const SigningState();

  void hold(Stamp stamp) => state = state._with(holding: stamp, selected: null);

  void letGo() => state = state._with(holding: null);

  /// Puts what's held on [page] ([size] points as shown), at [tap], and
  /// selects it.
  void place(int page, Size size, Offset tap) {
    final stamp = state.holding;
    if (stamp == null) return;
    state = state._with(
      holding: null,
      placed: [
        ...state.placed,
        PlacedStamp(
          page: page,
          stamp: stamp,
          rect: stampRect(stamp, size, tap),
        ),
      ],
      selected: state.placed.length,
    );
  }

  /// Lets go of the selected one; typed text left empty goes.
  void select(int? index) {
    final placed = state.placed;
    final old = state.selected;
    final left = old != null && old != index && old < placed.length
        ? placed[old].stamp
        : null;
    if (old != null && left is TextStamp && left.text.trim().isEmpty) {
      state = state._with(
        placed: [...placed]..removeAt(old),
        selected: index == null || index < old ? index : index - 1,
      );
      return;
    }
    state = state._with(selected: index);
  }

  /// Starts typing on the page, as on a paper form.
  void startTyping() => state = state._with(typing: true, selected: null);

  void setTool(TypeTool tool) {
    select(null);
    state = state._with(tool: tool);
  }

  /// Puts [stamp] on [page] ([size] points as shown) where it was tapped
  /// ([tap]): text starting there on the tapped line, a tick in the middle.
  /// Text is selected, to be typed.
  void put(int page, Size size, Offset tap, Stamp stamp) {
    select(null);
    final own = stamp.size;
    final rect = insidePage(
      stamp is TextStamp
          ? Offset(tap.dx, tap.dy - own.height * stamp.line) & own
          : Rect.fromCenter(center: tap, width: own.width, height: own.height),
      size,
    );
    state = state._with(
      placed: [
        ...state.placed,
        PlacedStamp(page: page, stamp: stamp, rect: rect),
      ],
      selected: stamp is TextStamp ? state.placed.length : null,
    );
  }

  /// Page [page]'s size in points, turned as it's shown.
  Size _shownSize(int page) {
    final shown = document.pdf.document.pages[page - 1];
    return Size(shown.width, shown.height);
  }

  /// Changes the selected text to [text], at the size it's shown. Text that
  /// would run off the page moves back onto it.
  void setText(String text) {
    final index = state.selected;
    final stamp = state.editing;
    if (index == null || stamp == null) return;
    final placed = state.placed[index];
    final next = stamp.withText(text);
    final scale = placed.rect.height / stamp.size.height;
    state = state._with(
      placed: [
        for (final (i, one) in state.placed.indexed)
          i == index
              ? PlacedStamp(
                  page: one.page,
                  stamp: next,
                  rect: insidePage(
                    one.rect.topLeft & next.size * scale,
                    _shownSize(one.page),
                  ),
                )
              : one,
      ],
    );
  }

  /// The selected text, larger or smaller by [points], from 6 to 36 points.
  void resizeText(double points) {
    final index = state.selected;
    final stamp = state.editing;
    if (index == null || stamp == null) return;
    final placed = state.placed[index];
    final now = textPoints(placed);
    final want = (now + points).clamp(6.0, 36.0);
    if (want == now) return;
    state = state._with(
      placed: [
        for (final (i, one) in state.placed.indexed)
          i == index
              ? one.at(
                  insidePage(
                    one.rect.topLeft & one.rect.size * (want / now),
                    _shownSize(one.page),
                  ),
                )
              : one,
      ],
    );
  }

  void moveTo(int index, Rect rect) => state = state._with(
    placed: [
      for (final (i, one) in state.placed.indexed)
        i == index ? one.at(rect) : one,
    ],
  );

  void remove(int index) => state = state._with(
    placed: [
      for (final (i, one) in state.placed.indexed)
        if (i != index) one,
    ],
    selected: null,
  );

  void setSaving(bool saving) =>
      state = state._with(saving: saving, selected: null);

  void remember(Signature signature) =>
      state = state._with(unsaved: [...state.unsaved, signature]);

  void forget(Signature signature) => state = state._with(
    unsaved: [
      for (final one in state.unsaved)
        if (one.id != signature.id) one,
    ],
  );

  /// Back to reading: what was placed is dropped.
  void stop() => state = SigningState(unsaved: state.unsaved);
}

/// The size of typed text as placed, in points, rounded.
double textPoints(PlacedStamp placed) {
  final stamp = placed.stamp as TextStamp;
  return (stamp.fontSize * placed.rect.height / stamp.size.height)
      .roundToDouble();
}

/// One per open document, kept while its reader is open.
final signingProvider = NotifierProvider.autoDispose
    .family<SigningController, SigningState, OpenedDocument>(
      SigningController.new,
    );
