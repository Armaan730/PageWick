// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Pagewick';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsTooltip => 'Settings';

  @override
  String get homeEmptyTitle => 'No PDFs yet';

  @override
  String get homeEmptyBody => 'Opening PDFs arrives in the next update.';

  @override
  String get themeLabel => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get errorTitle => 'Something went wrong';

  @override
  String get errorBody =>
      'This part of the app couldn\'t be shown. The problem has been saved to the app\'s log.';

  @override
  String get debugSectionTitle => 'Developer (debug builds only)';

  @override
  String get debugThrowBuildError => 'Show a build error';

  @override
  String get debugThrowAsyncError => 'Throw an async error';

  @override
  String get debugAsyncErrorThrown => 'Async error thrown. Check the log.';
}
