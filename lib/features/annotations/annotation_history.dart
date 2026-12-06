import 'package:flutter/foundation.dart';

import '../../core/storage/database.dart';
import 'annotations_repository.dart';

/// One change to the annotations: the rows it touched as they were before,
/// and as they are after (an added row has no "before", a deleted one no
/// "after").
class AnnotationChange {
  AnnotationChange(this.before, this.after);

  final List<Annotation> before;
  final List<Annotation> after;
}

/// Undo and redo for the annotations of the document being read, for as
/// long as it's open (PLAN.md, Phase 9). Every change goes through here:
/// it notes the rows before and after, so undo puts the old rows back
/// exactly, ids included, and redo the new ones.
///
/// Changes run one at a time, in order, so an undo never overtakes the
/// change it undoes.
class AnnotationHistory extends ChangeNotifier {
  AnnotationHistory(this._repository, {this.limit = 100});

  final AnnotationsRepository _repository;

  /// The most changes kept; the oldest go first.
  final int limit;

  final _undo = <AnnotationChange>[];
  final _redo = <AnnotationChange>[];
  Future<void> _queue = Future.value();

  /// After the reader closes, a change already queued still finishes (the
  /// stroke is saved), but nobody is listening any more.
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Runs [work] after everything already queued.
  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _queue.then((_) => work());
    _queue = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  /// Adds rows: [insert] saves them and returns their ids.
  Future<List<int>> add(Future<List<int>> Function() insert) =>
      _serial(() async {
        final ids = await insert();
        _push(AnnotationChange(const [], await _repository.rows(ids)));
        return ids;
      });

  /// Changes or deletes the rows [ids] by running [apply].
  Future<void> change(Iterable<int> ids, Future<void> Function() apply) =>
      _serial(() async {
        final touched = ids.toList();
        final before = await _repository.rows(touched);
        await apply();
        _push(AnnotationChange(before, await _repository.rows(touched)));
      });

  /// Takes back the last change, and returns it. Null when there was none.
  Future<AnnotationChange?> undo() => _serial(() async {
    if (_disposed || _undo.isEmpty) return null;
    final change = _undo.removeLast();
    await _repository.swap(
      remove: change.after.map((a) => a.id),
      restore: change.before,
    );
    _redo.add(change);
    _changed();
    return change;
  });

  /// Makes the last undone change again, and returns it. Null when there
  /// was none.
  Future<AnnotationChange?> redo() => _serial(() async {
    if (_disposed || _redo.isEmpty) return null;
    final change = _redo.removeLast();
    await _repository.swap(
      remove: change.before.map((a) => a.id),
      restore: change.after,
    );
    _undo.add(change);
    _changed();
    return change;
  });

  void _push(AnnotationChange change) {
    // Nothing was saved or changed (marked text with no boxes on any page,
    // or rows already gone): there's nothing to undo, so Undo stays as it
    // was and what can be redone is kept.
    if (change.before.isEmpty && change.after.isEmpty) return;
    _undo.add(change);
    if (_undo.length > limit) _undo.removeAt(0);
    _redo.clear();
    _changed();
  }
}
