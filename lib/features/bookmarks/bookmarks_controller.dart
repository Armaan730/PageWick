import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/util/logger.dart';
import '../library/library_repository.dart';

/// The bookmarked pages of one document (by its hash), in page order.
///
/// Changes show at once and are written to the database behind them; if a
/// write fails, the list is read back from the database.
class BookmarksController extends AsyncNotifier<List<int>> {
  BookmarksController(this.hash);

  final String hash;

  LibraryRepository get _library => ref.read(libraryRepositoryProvider);

  @override
  Future<List<int>> build() => _library.bookmarkedPages(hash);

  bool isBookmarked(int page) => state.value?.contains(page) ?? false;

  Future<void> toggle(int page) =>
      isBookmarked(page) ? remove(page) : add(page);

  Future<void> add(int page) async {
    final pages = await future;
    if (pages.contains(page)) return;
    state = AsyncData([...pages, page]..sort());
    await _write(() => _library.addBookmark(hash, page, at: DateTime.now()));
  }

  Future<void> remove(int page) async {
    final pages = await future;
    if (!pages.contains(page)) return;
    state = AsyncData([...pages]..remove(page));
    await _write(() => _library.removeBookmark(hash, page));
  }

  Future<void> _write(Future<void> Function() change) async {
    try {
      await change();
    } on Object catch (e, stack) {
      ref.read(loggerProvider).error(e, stack, context: 'bookmarks');
      ref.invalidateSelf();
    }
  }
}

final bookmarksProvider = AsyncNotifierProvider.autoDispose
    .family<BookmarksController, List<int>, String>(BookmarksController.new);
