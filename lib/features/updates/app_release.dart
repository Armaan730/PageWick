/// A published PageWick release, as GitHub's "latest release" API reports it.
class AppRelease {
  const AppRelease({
    required this.version,
    required this.apkUrl,
    required this.apkSize,
    required this.pageUrl,
    this.sha256,
    this.notes = '',
  });

  /// "1.2.0", without the tag's leading "v".
  final String version;
  final Uri apkUrl;
  final int apkSize;

  /// The release's page on GitHub, for opening in the browser.
  final Uri pageUrl;

  /// The APK's SHA-256 as lowercase hex, when GitHub publishes it.
  final String? sha256;

  /// The release notes, in Markdown.
  final String notes;

  /// Saved between launches, so a found update is still shown tomorrow
  /// without asking GitHub again.
  Map<String, Object?> toJson() => {
    'version': version,
    'apkUrl': apkUrl.toString(),
    'apkSize': apkSize,
    'pageUrl': pageUrl.toString(),
    'sha256': sha256,
    'notes': notes,
  };

  static AppRelease? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final (version, apkUrl, apkSize, pageUrl) = (
      json['version'],
      json['apkUrl'],
      json['apkSize'],
      json['pageUrl'],
    );
    if (version is! String ||
        apkUrl is! String ||
        apkSize is! int ||
        pageUrl is! String) {
      return null;
    }
    final sha = json['sha256'];
    final notes = json['notes'];
    return AppRelease(
      version: version,
      apkUrl: Uri.parse(apkUrl),
      apkSize: apkSize,
      pageUrl: Uri.parse(pageUrl),
      sha256: sha is String ? sha : null,
      notes: notes is String ? notes : '',
    );
  }
}

/// Reads GitHub's release JSON. Returns null when the release has no
/// PageWick APK attached or its tag isn't a version number.
AppRelease? parseRelease(Map<String, Object?> json) {
  final tag = json['tag_name'];
  final page = json['html_url'];
  final assets = json['assets'];
  if (tag is! String || page is! String || assets is! List) return null;
  final version = tag.startsWith('v') ? tag.substring(1) : tag;
  if (parseVersion(version) == null) return null;
  for (final asset in assets.whereType<Map<String, Object?>>()) {
    final name = asset['name'];
    final url = asset['browser_download_url'];
    final size = asset['size'];
    if (name is! String || url is! String || size is! int) continue;
    if (!_apkName.hasMatch(name)) continue;
    final digest = asset['digest'];
    return AppRelease(
      version: version,
      apkUrl: Uri.parse(url),
      apkSize: size,
      pageUrl: Uri.parse(page),
      sha256: digest is String && digest.startsWith('sha256:')
          ? digest.substring('sha256:'.length).toLowerCase()
          : null,
      notes: cleanNotes(json['body'] is String ? json['body'] as String : ''),
    );
  }
  return null;
}

/// The release APK's name, e.g. `PageWick-1.2.0.apk` (docs/releasing.md).
final _apkName = RegExp(r'^PageWick-[0-9][0-9A-Za-z.+-]*\.apk$');

/// "1.2.0" → [1, 2, 0]. Anything after a "-" or "+" is ignored.
List<int>? parseVersion(String version) {
  final core = version.split(RegExp('[-+]')).first;
  final parts = core.split('.');
  if (parts.isEmpty || parts.length > 3) return null;
  final numbers = parts.map(int.tryParse).toList();
  if (numbers.contains(null)) return null;
  return [...numbers.cast<int>(), ...List.filled(3 - numbers.length, 0)];
}

/// True when [candidate] is a newer version than [installed].
bool isNewer(String candidate, String installed) {
  final a = parseVersion(candidate);
  final b = parseVersion(installed);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

/// Release notes are written in Markdown (the CHANGELOG section) and kept
/// as written; [noteBlocks] and [noteSpans] read them for the update sheet.
String cleanNotes(String markdown) => markdown
    .replaceAll('\r\n', '\n')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();

/// [version]'s section of CHANGELOG.md (under "## 1.4.0 (2026-12-09)"),
/// or null when it has none.
String? changelogSection(String changelog, String version) {
  final lines = changelog.replaceAll('\r\n', '\n').split('\n');
  final start = lines.indexWhere(
    (l) => RegExp('^## ${RegExp.escape(version)}(\\s|\$)').hasMatch(l),
  );
  if (start < 0) return null;
  final end = lines.indexWhere((l) => l.startsWith('## '), start + 1);
  final section = cleanNotes(
    lines.sublist(start + 1, end < 0 ? lines.length : end).join('\n'),
  );
  return section.isEmpty ? null : section;
}

enum NoteKind { heading, bullet, paragraph }

/// The notes' headings, bullet points and paragraphs, in order. Notes saved
/// by PageWick 1.4 and earlier are already plain, with "•" bullets.
List<({NoteKind kind, String text})> noteBlocks(String notes) {
  final blocks = <({NoteKind kind, String text})>[];
  NoteKind? open;
  final lines = <String>[];
  void close() {
    if (open != null) blocks.add((kind: open!, text: lines.join(' ')));
    open = null;
    lines.clear();
  }

  for (final raw in notes.replaceAll('\r\n', '\n').split('\n')) {
    final line = raw.trim();
    final heading = RegExp(r'^#+\s+(.*)$').firstMatch(line);
    final bullet = RegExp(r'^[-*•]\s+(.*)$').firstMatch(line);
    if (line.isEmpty) {
      close();
    } else if (heading != null) {
      close();
      blocks.add((kind: NoteKind.heading, text: heading[1]!));
    } else if (bullet != null) {
      close();
      open = NoteKind.bullet;
      lines.add(bullet[1]!);
    } else {
      // A line that carries on a bullet point or a paragraph.
      open ??= NoteKind.paragraph;
      lines.add(line);
    }
  }
  close();
  return blocks;
}

/// [text] in pieces, with Markdown's **bold**, *italic*, `code` and
/// [links](…) marks taken off. Code and links read as plain words.
List<({String text, bool bold, bool italic})> noteSpans(String text) {
  final spans = <({String text, bool bold, bool italic})>[];
  final marks = RegExp(
    r'\*\*(.+?)\*\*|\*(\S(?:.*?\S)?)\*|`([^`]+)`|\[([^\]]+)\]\([^)]*\)',
  );
  var at = 0;
  void plain(String s) {
    if (s.isNotEmpty) spans.add((text: s, bold: false, italic: false));
  }

  for (final m in marks.allMatches(text)) {
    plain(text.substring(at, m.start));
    if (m[1] != null) {
      spans.add((text: m[1]!, bold: true, italic: false));
    } else if (m[2] != null) {
      spans.add((text: m[2]!, bold: false, italic: true));
    } else {
      plain(m[3] ?? m[4]!);
    }
    at = m.end;
  }
  plain(text.substring(at));
  return spans;
}
