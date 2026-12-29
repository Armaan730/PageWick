import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'on_windows.dart';

/// The scanner couldn't start: Google Play services is missing, out of date
/// or still fetching the scanner, or the phone can't run it.
class ScannerUnavailable implements Exception {
  const ScannerUnavailable(this.detail);

  final String? detail;

  @override
  String toString() => 'ScannerUnavailable($detail)';
}

/// The camera scanner (PLAN.md Phase 10, design rule 10). On Android it's
/// Google's ML Kit Document Scanner, which needs Google Play services; a
/// phone or a build without them gets [NoScanner], and New PDF offers only
/// photos.
abstract interface class ScannerService {
  /// Whether this phone can scan at all.
  Future<bool> isAvailable();

  /// Opens the scanner. Returns the pages scanned, as JPEGs in the same
  /// folder as picked photos (emptied first when [fresh]), in order; empty
  /// when the user backs out. Throws [ScannerUnavailable].
  Future<List<String>> scan({bool fresh = false});
}

class AndroidScanner implements ScannerService {
  static const _channel = MethodChannel('pagewick/scanner');

  @override
  Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<List<String>> scan({bool fresh = false}) async {
    try {
      final pages = await _channel.invokeListMethod<String>('scan', {
        'fresh': fresh,
      });
      return pages ?? const [];
    } on PlatformException catch (e) {
      throw ScannerUnavailable('${e.code}: ${e.message}');
    }
  }
}

/// No scanner: Windows, and phones and builds without Google's parts.
class NoScanner implements ScannerService {
  const NoScanner();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<List<String>> scan({bool fresh = false}) async =>
      throw const ScannerUnavailable('no scanner');
}

final scannerServiceProvider = Provider<ScannerService>(
  (ref) => onWindows ? const NoScanner() : AndroidScanner(),
);

/// Whether to offer scanning; asked once per run.
final scannerAvailableProvider = FutureProvider<bool>(
  (ref) => ref.watch(scannerServiceProvider).isAvailable(),
);
