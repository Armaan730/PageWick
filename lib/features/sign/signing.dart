import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../opening/open_document.dart';
import 'signature.dart';
import 'stamps.dart';

/// Signing a document: what's waiting to be placed, and what has been.
/// Nothing is in the PDF until a signed copy is saved.
@immutable
class SigningState {
  const SigningState({
    this.holding,
    this.placed = const [],
    this.selected,
    this.saving = false,
    this.unsaved = const [],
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

  /// The reader's bars make way for signing's.
  bool get active => holding != null || placed.isNotEmpty;

  SigningState _with({
    Object? holding = _keep,
    List<PlacedStamp>? placed,
    Object? selected = _keep,
    bool? saving,
    List<Signature>? unsaved,
  }) => SigningState(
    holding: identical(holding, _keep) ? this.holding : holding as Stamp?,
    placed: placed ?? this.placed,
    selected: identical(selected, _keep) ? this.selected : selected as int?,
    saving: saving ?? this.saving,
    unsaved: unsaved ?? this.unsaved,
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

  void select(int? index) => state = state._with(selected: index);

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

/// One per open document, kept while its reader is open.
final signingProvider = NotifierProvider.autoDispose
    .family<SigningController, SigningState, OpenedDocument>(
      SigningController.new,
    );
