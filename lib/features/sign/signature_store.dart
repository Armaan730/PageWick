import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/app_storage.dart';
import '../../core/util/logger.dart';
import 'signature.dart';

/// Where signatures are kept: one file in the app's own storage, which other
/// apps can't read. It's left out of library backups, and of Android's own
/// backup (`res/xml/data_extraction_rules.xml` names this folder), so a
/// signature never leaves the phone except in a PDF the user signed.
class SignatureStore {
  SignatureStore(Directory appStorage)
    : _file = File(p.join(appStorage.path, 'signatures', 'signatures.json'));

  final File _file;

  Future<List<Signature>> load() async => await _file.exists()
      ? decodeSignatures(await _file.readAsString())
      : const [];

  Future<void> save(List<Signature> signatures) async {
    await _file.parent.create(recursive: true);
    // Written beside it first, so a full disk can't lose the saved ones.
    final temp = File('${_file.path}.tmp');
    await temp.writeAsString(encodeSignatures(signatures), flush: true);
    await temp.rename(_file.path);
  }
}

final signatureStoreProvider = Provider<SignatureStore>(
  (ref) => SignatureStore(ref.watch(appStorageDirProvider)),
);

/// The saved signatures, oldest first.
class SavedSignatures extends AsyncNotifier<List<Signature>> {
  @override
  Future<List<Signature>> build() async {
    try {
      return await ref.read(signatureStoreProvider).load();
    } on Object catch (e, stack) {
      // Can't be read: the user draws a new one rather than being stuck.
      ref.read(loggerProvider).error(e, stack, context: 'load signatures');
      return const [];
    }
  }

  Future<void> add(Signature signature) => _save((all) => [...all, signature]);

  Future<void> delete(Signature signature) => _save(
    (all) => [
      for (final one in all)
        if (one.id != signature.id) one,
    ],
  );

  /// Throws when it can't be saved; the list is then as it was.
  Future<void> _save(
    List<Signature> Function(List<Signature> all) change,
  ) async {
    final changed = change(await future);
    await ref.read(signatureStoreProvider).save(changed);
    state = AsyncData(changed);
  }
}

final savedSignaturesProvider =
    AsyncNotifierProvider<SavedSignatures, List<Signature>>(
      SavedSignatures.new,
    );
