import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'app_release.dart';

/// Where releases come from. The app talks to GitHub; tests use a fake.
abstract class UpdateSource {
  /// The newest published release, or null if there is none yet.
  Future<AppRelease?> latest();

  /// Downloads [release]'s APK to [target], reporting progress from 0 to 1.
  /// Throws [UpdateDownloadException] if the file isn't exactly the one
  /// GitHub published.
  Future<void> download(
    AppRelease release,
    File target, {
    void Function(double fraction)? onProgress,
  });
}

class UpdateCheckException implements Exception {
  const UpdateCheckException(this.detail);
  final String detail;
  @override
  String toString() => 'UpdateCheckException: $detail';
}

class UpdateDownloadException implements Exception {
  const UpdateDownloadException(this.detail, {this.corrupt = false});
  final String detail;

  /// The download finished but its size or checksum is wrong.
  final bool corrupt;
  @override
  String toString() => 'UpdateDownloadException: $detail';
}

/// GitHub's public API. Nothing is sent but the request itself: no
/// identifiers, only a User-Agent naming the app and its version (GitHub
/// requires one).
class GitHubUpdateSource implements UpdateSource {
  GitHubUpdateSource({
    required this.latestReleaseUrl,
    required this.appVersion,
    HttpClient Function()? httpClient,
  }) : _newClient = httpClient ?? HttpClient.new;

  final Uri latestReleaseUrl;
  final String appVersion;
  final HttpClient Function() _newClient;

  static const _timeout = Duration(seconds: 20);

  HttpClient _client() => _newClient()
    ..connectionTimeout = _timeout
    ..userAgent = 'PageWick/$appVersion';

  @override
  Future<AppRelease?> latest() async {
    final client = _client();
    try {
      final request = await client.getUrl(latestReleaseUrl).timeout(_timeout);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'application/vnd.github+json',
      );
      final response = await request.close().timeout(_timeout);
      // No release published yet.
      if (response.statusCode == HttpStatus.notFound) {
        await response.drain<void>();
        return null;
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw UpdateCheckException('HTTP ${response.statusCode}');
      }
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);
      final json = jsonDecode(body);
      if (json is! Map<String, Object?>) {
        throw const UpdateCheckException('unexpected reply');
      }
      return parseRelease(json);
    } on IOException catch (e) {
      throw UpdateCheckException(e.toString());
    } on TimeoutException {
      throw const UpdateCheckException('timed out');
    } on FormatException catch (e) {
      throw UpdateCheckException(e.message);
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> download(
    AppRelease release,
    File target, {
    void Function(double fraction)? onProgress,
  }) async {
    final client = _client();
    final digest = _DigestSink();
    final hasher = sha256.startChunkedConversion(digest);
    var received = 0;
    try {
      await target.parent.create(recursive: true);
      final request = await client.getUrl(release.apkUrl).timeout(_timeout);
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw UpdateDownloadException('HTTP ${response.statusCode}');
      }
      final sink = target.openWrite();
      try {
        // A stalled connection fails instead of hanging forever.
        await for (final chunk in response.timeout(_timeout)) {
          received += chunk.length;
          if (received > release.apkSize) {
            throw const UpdateDownloadException('too large', corrupt: true);
          }
          hasher.add(chunk);
          sink.add(chunk);
          onProgress?.call(received / release.apkSize);
        }
      } finally {
        await sink.close();
      }
      hasher.close();
      if (received != release.apkSize) {
        throw UpdateDownloadException(
          'size $received, expected ${release.apkSize}',
          corrupt: true,
        );
      }
      final expected = release.sha256;
      if (expected != null && digest.value.toString() != expected) {
        throw const UpdateDownloadException('checksum differs', corrupt: true);
      }
    } catch (e) {
      // Never leave a partial or wrong file behind to be installed later.
      if (await target.exists()) await target.delete();
      if (e is IOException) throw UpdateDownloadException(e.toString());
      if (e is TimeoutException) {
        throw const UpdateDownloadException('timed out');
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
