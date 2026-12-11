import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pagewick/features/updates/app_release.dart';
import 'package:pagewick/features/updates/update_source.dart';

Map<String, Object?> githubRelease({
  String tag = 'v1.2.0',
  String assetName = 'PageWick-1.2.0.apk',
  String url = 'https://github.com/Armaan730/PageWick/releases/download/v1.2.0/PageWick-1.2.0.apk',
  int size = 1234,
  String? digest = 'sha256:ABCDEF',
}) => {
  'tag_name': tag,
  'html_url': 'https://github.com/Armaan730/PageWick/releases/tag/$tag',
  'body': '## Reading\r\n- **Bookmarks**\r\n- `Two-page` view\r\n\r\n\r\n\r\nThanks',
  'assets': [
    {'name': 'notes.txt', 'browser_download_url': 'x', 'size': 1},
    {
      'name': assetName,
      'browser_download_url': url,
      'size': size,
      'digest': ?digest,
    },
  ],
};

void main() {
  group('versions', () {
    test('parses and compares', () {
      expect(parseVersion('1.2.0'), [1, 2, 0]);
      expect(parseVersion('1.2'), [1, 2, 0]);
      expect(parseVersion('2.0.1-beta+7'), [2, 0, 1]);
      expect(parseVersion('one'), isNull);
      expect(parseVersion('1.2.3.4'), isNull);
      expect(isNewer('1.2.0', '1.0.0'), isTrue);
      expect(isNewer('1.10.0', '1.9.9'), isTrue);
      expect(isNewer('1.0.0', '1.0.0'), isFalse);
      expect(isNewer('0.9.0', '1.0.0'), isFalse);
      expect(isNewer('nonsense', '1.0.0'), isFalse);
    });
  });

  group('parseRelease', () {
    test('picks the PageWick APK, its size and checksum', () {
      final release = parseRelease(githubRelease())!;
      expect(release.version, '1.2.0');
      expect(release.apkSize, 1234);
      expect(release.apkUrl.path, endsWith('PageWick-1.2.0.apk'));
      expect(release.pageUrl.path, endsWith('/tag/v1.2.0'));
      expect(release.sha256, 'abcdef');
    });

    test('notes keep their Markdown, tidied', () {
      expect(
        parseRelease(githubRelease())!.notes,
        '## Reading\n- **Bookmarks**\n- `Two-page` view\n\nThanks',
      );
    });

    test('notes read as headings, bullet points and paragraphs', () {
      const notes =
          'Intro line one\nand two.\n\n### Home\n- First point\n'
          '  carried on\n* Second\n\nAfter.';
      expect(noteBlocks(notes), [
        (kind: NoteKind.paragraph, text: 'Intro line one and two.'),
        (kind: NoteKind.heading, text: 'Home'),
        (kind: NoteKind.bullet, text: 'First point carried on'),
        (kind: NoteKind.bullet, text: 'Second'),
        (kind: NoteKind.paragraph, text: 'After.'),
      ]);
      // Notes saved as plain text by PageWick 1.4.
      expect(noteBlocks('Reading\n• Bookmarks'), [
        (kind: NoteKind.paragraph, text: 'Reading'),
        (kind: NoteKind.bullet, text: 'Bookmarks'),
      ]);
    });

    test("a version's section of the changelog", () {
      const changelog =
          '# Changelog\n\nIntro.\n\n## 1.4.10 (2026-12-12)\n\nTen.\n\n'
          '## 1.4.1 (2026-12-10)\n\n### Fixes\n- One\n\n'
          '## 1.4.0 (2026-12-09)\n\nZero.\n';
      expect(changelogSection(changelog, '1.4.1'), '### Fixes\n- One');
      expect(changelogSection(changelog, '1.4.10'), 'Ten.');
      expect(changelogSection(changelog, '1.4.0'), 'Zero.');
      expect(changelogSection(changelog, '1.3.0'), isNull);
      expect(changelogSection('## 1.5.0\n', '1.5.0'), isNull);
    });

    test('emphasis, code and links lose their marks', () {
      expect(
        noteSpans(
          'Tap *Recognise text*, **then** `Save` or [read](https://x).',
        ),
        [
          (text: 'Tap ', bold: false, italic: false),
          (text: 'Recognise text', bold: false, italic: true),
          (text: ', ', bold: false, italic: false),
          (text: 'then', bold: true, italic: false),
          (text: ' ', bold: false, italic: false),
          (text: 'Save', bold: false, italic: false),
          (text: ' or ', bold: false, italic: false),
          (text: 'read', bold: false, italic: false),
          (text: '.', bold: false, italic: false),
        ],
      );
      expect(noteSpans('2 * 3 = 6'), [
        (text: '2 * 3 = 6', bold: false, italic: false),
      ]);
    });

    test('works without a published checksum', () {
      expect(parseRelease(githubRelease(digest: null))!.sha256, isNull);
    });

    test('no PageWick APK, or a tag that is not a version: nothing', () {
      expect(parseRelease(githubRelease(assetName: 'other.apk')), isNull);
      expect(parseRelease(githubRelease(tag: 'nightly')), isNull);
      expect(parseRelease({'tag_name': 'v1.0.0'}), isNull);
    });

    test('survives a round trip through the saved JSON', () {
      final release = parseRelease(githubRelease())!;
      final back = AppRelease.fromJson(
        jsonDecode(jsonEncode(release.toJson())),
      )!;
      expect(back.version, release.version);
      expect(back.apkUrl, release.apkUrl);
      expect(back.apkSize, release.apkSize);
      expect(back.sha256, release.sha256);
      expect(back.notes, release.notes);
      expect(AppRelease.fromJson({'version': 1}), isNull);
    });
  });

  group('GitHubUpdateSource against a local server', () {
    late HttpServer server;
    late Uri base;
    late Directory dir;
    final apk = List.generate(50000, (i) => i % 251);
    var latestStatus = HttpStatus.ok;
    var latestBody = '';
    String? userAgent;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('pagewick_update_source');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      base = Uri.parse('http://${server.address.host}:${server.port}');
      latestStatus = HttpStatus.ok;
      server.listen((request) async {
        userAgent = request.headers.value(HttpHeaders.userAgentHeader);
        final response = request.response;
        if (request.uri.path == '/latest') {
          response.statusCode = latestStatus;
          response.write(latestBody);
        } else if (request.uri.path == '/redirect.apk') {
          // GitHub's download links redirect to its file servers.
          response.redirect(base.replace(path: '/PageWick-1.2.0.apk'));
          return;
        } else if (request.uri.path == '/PageWick-1.2.0.apk') {
          response.add(apk);
        } else {
          response.statusCode = HttpStatus.notFound;
        }
        await response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      dir.deleteSync(recursive: true);
    });

    GitHubUpdateSource source() => GitHubUpdateSource(
      latestReleaseUrl: base.replace(path: '/latest'),
      appVersion: '1.0.0',
    );

    AppRelease release({
      int? size,
      String? sha,
      String path = '/redirect.apk',
    }) => AppRelease(
      version: '1.2.0',
      apkUrl: base.replace(path: path),
      apkSize: size ?? apk.length,
      pageUrl: base,
      sha256: sha ?? sha256.convert(apk).toString(),
    );

    test('reads the latest release and names itself', () async {
      latestBody = jsonEncode(githubRelease());
      final release = await source().latest();
      expect(release!.version, '1.2.0');
      expect(userAgent, 'PageWick/1.0.0');
    });

    test('no release yet (404) is not an error', () async {
      latestStatus = HttpStatus.notFound;
      expect(await source().latest(), isNull);
    });

    test('a server error is a failed check', () async {
      latestStatus = HttpStatus.internalServerError;
      await expectLater(
        source().latest(),
        throwsA(isA<UpdateCheckException>()),
      );
    });

    test('nothing listening is a failed check', () async {
      final closed = GitHubUpdateSource(
        latestReleaseUrl: Uri.parse('http://127.0.0.1:1/latest'),
        appVersion: '1.0.0',
      );
      await expectLater(closed.latest(), throwsA(isA<UpdateCheckException>()));
    });

    test('downloads through the redirect and checks the file', () async {
      final target = File('${dir.path}/updates/PageWick-1.2.0.apk');
      final progress = <double>[];
      await source().download(release(), target, onProgress: progress.add);
      expect(target.readAsBytesSync(), apk);
      expect(progress.last, 1);
    });

    test('a different checksum is refused and the file deleted', () async {
      final target = File('${dir.path}/PageWick-1.2.0.apk');
      await expectLater(
        source().download(release(sha: 'ab' * 32), target),
        throwsA(
          isA<UpdateDownloadException>().having(
            (e) => e.corrupt,
            'corrupt',
            isTrue,
          ),
        ),
      );
      expect(target.existsSync(), isFalse);
    });

    test('a different size is refused', () async {
      final target = File('${dir.path}/PageWick-1.2.0.apk');
      for (final size in [apk.length - 1, apk.length + 1]) {
        await expectLater(
          source().download(release(size: size), target),
          throwsA(
            isA<UpdateDownloadException>().having(
              (e) => e.corrupt,
              'corrupt',
              isTrue,
            ),
          ),
        );
        expect(target.existsSync(), isFalse);
      }
    });

    test('a missing file is a failed download, not a corrupt one', () async {
      final target = File('${dir.path}/PageWick-1.2.0.apk');
      await expectLater(
        source().download(release(path: '/gone.apk'), target),
        throwsA(
          isA<UpdateDownloadException>().having(
            (e) => e.corrupt,
            'corrupt',
            isFalse,
          ),
        ),
      );
    });
  });
}
