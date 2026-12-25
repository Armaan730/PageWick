import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pagewick/features/library/recent_list.dart';
import 'package:pagewick/features/library/thumbnail_cache.dart';
import 'package:pagewick/l10n/app_localizations_en.dart';

void main() {
  // In the app, Material's localizations load the date formats.
  setUpAll(() => initializeDateFormatting('en'));

  final l10n = AppLocalizationsEn();
  final now = DateTime(2026, 12, 2, 15, 30);

  group('openedAgo', () {
    String ago(DateTime opened) => openedAgo(l10n, opened, now);

    test('moments ago', () {
      expect(ago(now.subtract(const Duration(seconds: 20))), 'Just now');
    });

    test('minutes and hours, with singular forms', () {
      expect(ago(now.subtract(const Duration(minutes: 1))), '1 minute ago');
      expect(ago(now.subtract(const Duration(minutes: 5))), '5 minutes ago');
      expect(ago(now.subtract(const Duration(hours: 1))), '1 hour ago');
      expect(ago(now.subtract(const Duration(hours: 3))), '3 hours ago');
    });

    test('yesterday, even if under 24 hours ago', () {
      expect(ago(DateTime(2026, 12, 1, 23, 0)), 'Yesterday');
      expect(ago(DateTime(2026, 12, 1, 9, 0)), 'Yesterday');
    });

    test('older ones show the date', () {
      expect(ago(DateTime(2026, 11, 20)), 'Nov 20, 2026');
    });
  });

  test('ThumbnailCache saves one PNG per document hash', () async {
    final dir = Directory.systemTemp.createTempSync('pagewick_thumbs');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = ThumbnailCache(dir);

    expect(cache.has('abc'), isFalse);
    final file = await cache.save('abc', Uint8List.fromList([1, 2, 3]));

    expect(cache.has('abc'), isTrue);
    expect(file.path, cache.fileFor('abc').path);
    expect(file.path, endsWith('abc.png'));
  });

  test('a picture saved smaller by an older version is made again', () async {
    final dir = Directory.systemTemp.createTempSync('pagewick_thumbs');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cache = ThumbnailCache(dir);
    // A PNG's start: its signature, then a header with the width.
    Uint8List png(int width) =>
        Uint8List(33)..buffer.asByteData().setUint32(16, width);

    expect(await cache.isSharp('abc'), isFalse);
    await cache.save('abc', png(160));
    expect(await cache.isSharp('abc'), isFalse);
    await cache.save('abc', png(360));
    expect(await cache.isSharp('abc'), isTrue);
    await cache.save('abc', Uint8List(3));
    expect(await cache.isSharp('abc'), isFalse, reason: 'cut short');
  });
}
