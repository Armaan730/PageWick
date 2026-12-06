import 'package:flutter/foundation.dart';

import '../../core/storage/database.dart';
import 'annotations_repository.dart';

/// One change to the annotations: the rows it touched as they were before,
/// and as they are after (an added row has no "before", a deleted one no
/// "after").
class AnnotationChange {
  AnnotationChange(this.before, this.after, {this.group});

  final List<Annotation> before;
  final List<Annotation> after;

  /// Changes with the same group (one sweep of the eraser) undo together.
  final Object? group;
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
  Future<void> change(
    Iterable<int> ids,
    Future<void> Function() apply, {
    Object? group,
  }) => _serial(() async {
    final touched = ids.toList();
    final before = await _repository.rows(touched);
    await apply();
    _push(
      AnnotationChange(before, await _repository.rows(touched), group: group),
    );
  });

  /// Takes back the last change, and returns it. Null when there was none.
  Future<AnnotationChange?> undo() => _serial(() async {
    if (_undo.isEmpty) return null;
    final change = _undo.removeLast();
    await _repository.swap(
      remove: change.after.map((a) => a.id),
      restore: change.before,
    );
    _redo.add(change);
    notifyListeners();
    return change;
  });

  /// Makes the last undone change again, and returns it. Null when there
  /// was none.
  Future<AnnotationChange?> redo() => _serial(() async {
    if (_redo.isEmpty) return null;
    final change = _redo.removeLast();
    await _repository.swap(
      remove: change.before.map((a) => a.id),
      restore: change.after,
    );
    _undo.add(change);
    notifyListeners();
    return change;
  });

  void _push(AnnotationChange change) {
    final last = _undo.isEmpty ? null : _undo.last;
    if (change.group != null && last != null && last.group == change.group) {
      _undo[_undo.length - 1] = AnnotationChange(
        [...last.before, ...change.before],
        [...last.after, ...change.after],
        group: change.group,
      );
    } else {
      _undo.add(change);
      if (_undo.length > limit) _undo.removeAt(0);
    }
    _redo.clear();
    notifyListeners();
  }
}
