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

  @override
  String get onboardingTitle => 'Let Pagewick find your PDFs';

  @override
  String get onboardingBody =>
      'To show every PDF on your phone and open them where they are, Pagewick needs \"All files access\". It never connects to the internet, so your files stay on your phone.';

  @override
  String get onboardingWithout =>
      'You can skip this. PDFs you open from other apps, like Files, Gmail or WhatsApp, still work.';

  @override
  String get onboardingAllow => 'Allow access';

  @override
  String get onboardingNotNow => 'Not now';

  @override
  String get noAccessTitle => 'Pagewick can\'t see your folders';

  @override
  String get noAccessBody =>
      'To browse folders, allow \"All files access\" in Android settings. You can still open PDFs from other apps.';

  @override
  String get noAccessGrant => 'Allow access';

  @override
  String get sdCard => 'SD card';

  @override
  String get folderEmpty => 'No PDFs or folders here';

  @override
  String get folderReadError => 'This folder couldn\'t be read.';

  @override
  String get sortTooltip => 'Sort';

  @override
  String get sortByName => 'Name';

  @override
  String get sortByDate => 'Date modified';

  @override
  String get openingComesNext => 'Opening PDFs arrives in the next update.';

  @override
  String get incomingTitle => 'Incoming file';

  @override
  String get incomingFinding => 'Finding the file…';

  @override
  String incomingCopying(int percent) {
    return 'Copying into Pagewick… $percent%';
  }

  @override
  String get incomingCopyingUnknown => 'Copying into Pagewick…';

  @override
  String get incomingName => 'Name';

  @override
  String get incomingLocation => 'Location';

  @override
  String get incomingHow => 'How it was opened';

  @override
  String get incomingInPlace => 'In place, from its folder';

  @override
  String get incomingImported => 'Copied into Pagewick';

  @override
  String get incomingIsPdf => 'Looks like a PDF';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get errorNoSpace =>
      'There isn\'t enough free space to copy this file. Free up some space and try again.';

  @override
  String get errorNotFound =>
      'This file isn\'t there any more. It may have been moved or deleted.';

  @override
  String get errorPermission =>
      'Pagewick isn\'t allowed to read this file. Try sharing it again from the other app.';

  @override
  String get errorIo => 'This file couldn\'t be read.';
}
