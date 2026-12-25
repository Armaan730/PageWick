import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app/links.dart';
import '../../app/parts/large_app_bar.dart';
import '../../app/readable_width.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../l10n/app_localizations.dart';
import 'logs_screen.dart';
import 'settings_group.dart';

/// The installed version, read from the APK (pubspec.yaml's `version:`).
final packageInfoProvider = FutureProvider<PackageInfo>(
  (ref) => PackageInfo.fromPlatform(),
);

const appName = 'PageWick';

class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final version = ref.watch(packageInfoProvider).value?.version;
    final textTheme = Theme.of(context).textTheme;
    final rows = [
      ListTile(
        leading: const SettingsIcon(Icons.code),
        title: Text(l10n.aboutSourceCode),
        onTap: () => _open(context, Links.repository),
      ),
      ListTile(
        leading: const SettingsIcon(Icons.bug_report_outlined),
        title: Text(l10n.aboutReportProblem),
        onTap: () => _open(context, Links.issues),
      ),
      ListTile(
        leading: const SettingsIcon(Icons.privacy_tip_outlined),
        title: Text(l10n.aboutPrivacy),
        onTap: () => _open(context, Links.privacy),
      ),
      ListTile(
        leading: const SettingsIcon(Icons.description_outlined),
        title: Text(l10n.aboutLicenses),
        onTap: () => showLicensePage(
          context: context,
          applicationName: appName,
          applicationVersion: version,
          applicationLegalese: 'MIT License',
        ),
      ),
      ListTile(
        leading: const SettingsIcon(Icons.receipt_long_outlined),
        title: Text(l10n.aboutShareLogs),
        subtitle: Text(l10n.aboutShareLogsSubtitle),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const LogsScreen())),
      ),
    ];
    return Scaffold(
      appBar: titleAppBar(context, l10n.aboutTitle),
      body: ListView(
        padding: readableInsets(context),
        children: [
          Padding(
            padding: const EdgeInsets.all(Tokens.space4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(appName, style: textTheme.headlineSmall),
                if (version != null) Text(l10n.aboutVersion(version)),
                const SizedBox(height: Tokens.space2),
                Text(l10n.aboutTagline),
              ],
            ),
          ),
          if (PageWickDecor.of(context).floatingBars)
            SettingsGroup(title: null, children: rows)
          else ...[
            const Divider(),
            ...rows,
          ],
        ],
      ),
    );
  }

  /// PageWick's own pages, opened in the browser.
  Future<void> _open(BuildContext context, Uri link) async {
    final messenger = ScaffoldMessenger.of(context);
    final message = AppLocalizations.of(context).linkCannotOpen;
    final opened = await launchUrl(
      link,
      mode: LaunchMode.externalApplication,
    ).catchError((Object _) => false);
    if (!opened) messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}
