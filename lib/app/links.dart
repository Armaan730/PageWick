/// PageWick's public pages (PLAN.md, Phase 5: About screen).
abstract final class Links {
  static final repository = Uri.parse('https://github.com/Armaan730/PageWick');
  static final issues = Uri.parse(
    'https://github.com/Armaan730/PageWick/issues',
  );
  static final privacy = Uri.parse(
    'https://github.com/Armaan730/PageWick/blob/main/PRIVACY.md',
  );
  static final releases = Uri.parse(
    'https://github.com/Armaan730/PageWick/releases',
  );

  /// GitHub's API for the newest published release (used by the updater).
  /// Debug builds can point it elsewhere for testing:
  /// `--dart-define=PAGEWICK_UPDATE_URL=http://10.0.2.2:8000/latest.json`.
  static final latestRelease = Uri.parse(
    const String.fromEnvironment(
      'PAGEWICK_UPDATE_URL',
      defaultValue:
          'https://api.github.com/repos/Armaan730/PageWick/releases/latest',
    ),
  );
}
