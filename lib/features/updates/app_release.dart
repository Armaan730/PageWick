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

  /// The release notes, as plain text.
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
      notes: plainNotes(json['body'] is String ? json['body'] as String : ''),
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

/// Release notes are written in Markdown (the CHANGELOG section). Shown as
/// plain text: headings and bullets keep their words, emphasis marks go.
String plainNotes(String markdown) => markdown
    .replaceAll('\r\n', '\n')
    .split('\n')
    .map(
      (line) => line
          .replaceFirst(RegExp(r'^#+\s*'), '')
          .replaceFirst(RegExp(r'^\s*[-*]\s+'), '• ')
          .replaceAll('**', '')
          .replaceAll('`', '')
          .trimRight(),
    )
    .join('\n')
    .replaceAll(RegExp(r'\n{3,}'), '\n\n')
    .trim();
