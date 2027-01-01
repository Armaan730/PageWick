import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'PageWick'**
  String get appTitle;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsTooltip.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTooltip;

  /// No description provided for @themeLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get themeLabel;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeSystemBlack.
  ///
  /// In en, this message translates to:
  /// **'System, black'**
  String get themeSystemBlack;

  /// No description provided for @themeDarkBlack.
  ///
  /// In en, this message translates to:
  /// **'Dark, black'**
  String get themeDarkBlack;

  /// No description provided for @blackBackgrounds.
  ///
  /// In en, this message translates to:
  /// **'Black backgrounds'**
  String get blackBackgrounds;

  /// No description provided for @blackBackgroundsNote.
  ///
  /// In en, this message translates to:
  /// **'When the theme is dark'**
  String get blackBackgroundsNote;

  /// No description provided for @errorTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorTitle;

  /// No description provided for @errorBody.
  ///
  /// In en, this message translates to:
  /// **'This part of the app couldn\'t be shown. The problem has been saved to the app\'s log.'**
  String get errorBody;

  /// No description provided for @debugSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Developer (debug builds only)'**
  String get debugSectionTitle;

  /// No description provided for @debugThrowBuildError.
  ///
  /// In en, this message translates to:
  /// **'Show a build error'**
  String get debugThrowBuildError;

  /// No description provided for @debugThrowAsyncError.
  ///
  /// In en, this message translates to:
  /// **'Throw an async error'**
  String get debugThrowAsyncError;

  /// No description provided for @debugAsyncErrorThrown.
  ///
  /// In en, this message translates to:
  /// **'Async error thrown. Check the log.'**
  String get debugAsyncErrorThrown;

  /// No description provided for @onboardingTitle.
  ///
  /// In en, this message translates to:
  /// **'Let PageWick find your PDFs'**
  String get onboardingTitle;

  /// No description provided for @onboardingBody.
  ///
  /// In en, this message translates to:
  /// **'To show every PDF on your phone and open them where they are, PageWick needs \"All files access\". Your files stay on your phone.'**
  String get onboardingBody;

  /// No description provided for @onboardingWithout.
  ///
  /// In en, this message translates to:
  /// **'You can skip this. PDFs you open from other apps, like Files, Gmail or WhatsApp, still work.'**
  String get onboardingWithout;

  /// No description provided for @onboardingAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow access'**
  String get onboardingAllow;

  /// No description provided for @onboardingNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get onboardingNotNow;

  /// No description provided for @noAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'PageWick can\'t see your folders'**
  String get noAccessTitle;

  /// No description provided for @noAccessBody.
  ///
  /// In en, this message translates to:
  /// **'To browse folders, allow \"All files access\" in Android settings. You can still open PDFs from other apps.'**
  String get noAccessBody;

  /// No description provided for @noAccessGrant.
  ///
  /// In en, this message translates to:
  /// **'Allow access'**
  String get noAccessGrant;

  /// No description provided for @sdCard.
  ///
  /// In en, this message translates to:
  /// **'SD card'**
  String get sdCard;

  /// Last row on Folders: the phone's own storage, which opens on every folder in it.
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get phoneStorage;

  /// No description provided for @folderEmpty.
  ///
  /// In en, this message translates to:
  /// **'No PDFs or folders here'**
  String get folderEmpty;

  /// No description provided for @folderReadError.
  ///
  /// In en, this message translates to:
  /// **'This folder couldn\'t be read.'**
  String get folderReadError;

  /// No description provided for @sortTooltip.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sortTooltip;

  /// No description provided for @sortByName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortByName;

  /// No description provided for @sortByDate.
  ///
  /// In en, this message translates to:
  /// **'Date modified'**
  String get sortByDate;

  /// No description provided for @errorNoSpace.
  ///
  /// In en, this message translates to:
  /// **'There isn\'t enough free space to copy this file. Free up some space and try again.'**
  String get errorNoSpace;

  /// No description provided for @errorNotFound.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t there any more. It may have been moved or deleted.'**
  String get errorNotFound;

  /// No description provided for @errorPermission.
  ///
  /// In en, this message translates to:
  /// **'PageWick isn\'t allowed to read this file. Try sharing it again from the other app.'**
  String get errorPermission;

  /// No description provided for @errorIo.
  ///
  /// In en, this message translates to:
  /// **'This file couldn\'t be read.'**
  String get errorIo;

  /// No description provided for @openingCopying.
  ///
  /// In en, this message translates to:
  /// **'Copying into PageWick… {percent}%'**
  String openingCopying(int percent);

  /// No description provided for @openingCopyingUnknown.
  ///
  /// In en, this message translates to:
  /// **'Copying into PageWick…'**
  String get openingCopyingUnknown;

  /// No description provided for @openingInProgress.
  ///
  /// In en, this message translates to:
  /// **'Opening…'**
  String get openingInProgress;

  /// No description provided for @errorCantOpenTitle.
  ///
  /// In en, this message translates to:
  /// **'Can\'t open this file'**
  String get errorCantOpenTitle;

  /// No description provided for @errorNotPdf.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a PDF.'**
  String get errorNotPdf;

  /// No description provided for @errorDamaged.
  ///
  /// In en, this message translates to:
  /// **'This PDF is damaged, so it can\'t be opened.'**
  String get errorDamaged;

  /// No description provided for @passwordTitle.
  ///
  /// In en, this message translates to:
  /// **'Password needed'**
  String get passwordTitle;

  /// No description provided for @passwordBody.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" is protected with a password.'**
  String passwordBody(String name);

  /// No description provided for @passwordLabel.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get passwordLabel;

  /// No description provided for @passwordWrong.
  ///
  /// In en, this message translates to:
  /// **'That password isn\'t right. Try again.'**
  String get passwordWrong;

  /// No description provided for @passwordOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get passwordOpen;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @pageIndicator.
  ///
  /// In en, this message translates to:
  /// **'{page} / {count}'**
  String pageIndicator(int page, int count);

  /// No description provided for @goToPageTitle.
  ///
  /// In en, this message translates to:
  /// **'Go to page'**
  String get goToPageTitle;

  /// No description provided for @goToPageHint.
  ///
  /// In en, this message translates to:
  /// **'1 to {count}'**
  String goToPageHint(int count);

  /// No description provided for @goToPageInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a page from 1 to {count}.'**
  String goToPageInvalid(int count);

  /// No description provided for @goToPageGo.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get goToPageGo;

  /// No description provided for @menuView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get menuView;

  /// No description provided for @menuScroll.
  ///
  /// In en, this message translates to:
  /// **'Scroll'**
  String get menuScroll;

  /// No description provided for @menuOnePage.
  ///
  /// In en, this message translates to:
  /// **'One page'**
  String get menuOnePage;

  /// No description provided for @menuFitWidth.
  ///
  /// In en, this message translates to:
  /// **'Fit width'**
  String get menuFitWidth;

  /// No description provided for @menuFitPage.
  ///
  /// In en, this message translates to:
  /// **'Fit page'**
  String get menuFitPage;

  /// No description provided for @menuPages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get menuPages;

  /// No description provided for @menuShareAndSave.
  ///
  /// In en, this message translates to:
  /// **'Share and save'**
  String get menuShareAndSave;

  /// No description provided for @keepScreenOnLabel.
  ///
  /// In en, this message translates to:
  /// **'Keep the screen on'**
  String get keepScreenOnLabel;

  /// No description provided for @contentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Contents'**
  String get contentsTitle;

  /// No description provided for @contentsEmpty.
  ///
  /// In en, this message translates to:
  /// **'This PDF has no table of contents'**
  String get contentsEmpty;

  /// Under contentsEmpty, above the button that shows the pages. Only for a PDF with more than one page.
  ///
  /// In en, this message translates to:
  /// **'Look through its {count} pages instead.'**
  String contentsEmptyPages(int count);

  /// No description provided for @contentsShowPages.
  ///
  /// In en, this message translates to:
  /// **'Show pages'**
  String get contentsShowPages;

  /// The search button in a long table of contents, and the hint in its field.
  ///
  /// In en, this message translates to:
  /// **'Find a section'**
  String get contentsFind;

  /// No description provided for @contentsFindStop.
  ///
  /// In en, this message translates to:
  /// **'Stop finding'**
  String get contentsFindStop;

  /// Above the sections whose name has the typed words.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No sections found} =1{1 section} other{{count} sections}}'**
  String contentsFound(int count);

  /// Under a section that was found: the one it's part of.
  ///
  /// In en, this message translates to:
  /// **'In {section}'**
  String contentsFoundIn(String section);

  /// No description provided for @contentsExpand.
  ///
  /// In en, this message translates to:
  /// **'Show sections'**
  String get contentsExpand;

  /// No description provided for @contentsCollapse.
  ///
  /// In en, this message translates to:
  /// **'Hide sections'**
  String get contentsCollapse;

  /// No description provided for @bookmarksTitle.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get bookmarksTitle;

  /// No description provided for @bookmarksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet. To bookmark a page, tap the bookmark button at the top while you read it.'**
  String get bookmarksEmpty;

  /// No description provided for @bookmarkAdd.
  ///
  /// In en, this message translates to:
  /// **'Bookmark this page'**
  String get bookmarkAdd;

  /// No description provided for @bookmarkRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove bookmark'**
  String get bookmarkRemove;

  /// Under a bookmark just removed, which stays listed until the sheet closes.
  ///
  /// In en, this message translates to:
  /// **'Removed. Tap the bookmark to keep it.'**
  String get bookmarkRemoved;

  /// No description provided for @bookmarkPage.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String bookmarkPage(int page);

  /// No description provided for @openLinkTitle.
  ///
  /// In en, this message translates to:
  /// **'Open in browser?'**
  String get openLinkTitle;

  /// No description provided for @openLinkBody.
  ///
  /// In en, this message translates to:
  /// **'This link leaves PageWick:\n{url}'**
  String openLinkBody(String url);

  /// No description provided for @openLinkOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openLinkOpen;

  /// No description provided for @linkCannotOpen.
  ///
  /// In en, this message translates to:
  /// **'No app on this phone can open this link.'**
  String get linkCannotOpen;

  /// No description provided for @rotateView.
  ///
  /// In en, this message translates to:
  /// **'Rotate view'**
  String get rotateView;

  /// No description provided for @tabRecent.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get tabRecent;

  /// No description provided for @tabFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get tabFolders;

  /// No description provided for @recentEmpty.
  ///
  /// In en, this message translates to:
  /// **'PDFs you open will appear here.'**
  String get recentEmpty;

  /// No description provided for @recentBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse folders'**
  String get recentBrowse;

  /// No description provided for @recentProgress.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {count}'**
  String recentProgress(int page, int count);

  /// No description provided for @pagesTitle.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get pagesTitle;

  /// No description provided for @moreTooltip.
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get moreTooltip;

  /// No description provided for @documentInfo.
  ///
  /// In en, this message translates to:
  /// **'Document info'**
  String get documentInfo;

  /// No description provided for @sharePdf.
  ///
  /// In en, this message translates to:
  /// **'Share PDF'**
  String get sharePdf;

  /// No description provided for @shareFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t share this file.'**
  String get shareFailed;

  /// No description provided for @pageImageSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to Downloads as {name}'**
  String pageImageSaved(String name);

  /// No description provided for @pageImageFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save this page as an image.'**
  String get pageImageFailed;

  /// No description provided for @printDocument.
  ///
  /// In en, this message translates to:
  /// **'Print'**
  String get printDocument;

  /// No description provided for @twoPagesLabel.
  ///
  /// In en, this message translates to:
  /// **'Two pages side by side'**
  String get twoPagesLabel;

  /// No description provided for @twoPagesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'While the screen is sideways'**
  String get twoPagesSubtitle;

  /// No description provided for @twoPagesMenu.
  ///
  /// In en, this message translates to:
  /// **'Two pages side by side'**
  String get twoPagesMenu;

  /// No description provided for @printNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'This PDF\'s author has turned off printing.'**
  String get printNotAllowed;

  /// No description provided for @printFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t start printing this file.'**
  String get printFailed;

  /// No description provided for @printStopped.
  ///
  /// In en, this message translates to:
  /// **'Printing stopped: the printer didn\'t take it.'**
  String get printStopped;

  /// No description provided for @printingTitle.
  ///
  /// In en, this message translates to:
  /// **'Printing'**
  String get printingTitle;

  /// No description provided for @printingPage.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {count}'**
  String printingPage(int page, int count);

  /// No description provided for @infoName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get infoName;

  /// No description provided for @infoPages.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get infoPages;

  /// No description provided for @infoSize.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get infoSize;

  /// No description provided for @infoModified.
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get infoModified;

  /// No description provided for @infoLocation.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get infoLocation;

  /// No description provided for @infoSource.
  ///
  /// In en, this message translates to:
  /// **'Opened'**
  String get infoSource;

  /// No description provided for @infoSourcePath.
  ///
  /// In en, this message translates to:
  /// **'In place, from its folder'**
  String get infoSourcePath;

  /// No description provided for @infoSourceImported.
  ///
  /// In en, this message translates to:
  /// **'As a copy inside PageWick'**
  String get infoSourceImported;

  /// No description provided for @infoPassword.
  ///
  /// In en, this message translates to:
  /// **'Password protected'**
  String get infoPassword;

  /// No description provided for @infoText.
  ///
  /// In en, this message translates to:
  /// **'Searchable text'**
  String get infoText;

  /// No description provided for @infoTextScanned.
  ///
  /// In en, this message translates to:
  /// **'No. This looks like a scanned PDF.'**
  String get infoTextScanned;

  /// No description provided for @yes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get yes;

  /// No description provided for @no.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get no;

  /// No description provided for @searchTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchTooltip;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search in document'**
  String get searchHint;

  /// No description provided for @searchClose.
  ///
  /// In en, this message translates to:
  /// **'Close search'**
  String get searchClose;

  /// Matches found while none is picked yet; Previous and Next start from the page being read.
  ///
  /// In en, this message translates to:
  /// **'{total} found'**
  String searchFound(int total);

  /// No description provided for @searchFoundMore.
  ///
  /// In en, this message translates to:
  /// **'{total}+ found'**
  String searchFoundMore(int total);

  /// No description provided for @searchRunning.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get searchRunning;

  /// No description provided for @searchNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get searchNoMatches;

  /// No description provided for @searchScanned.
  ///
  /// In en, this message translates to:
  /// **'This looks like a scanned PDF, so it has no text to search.'**
  String get searchScanned;

  /// No description provided for @shareText.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get shareText;

  /// No description provided for @markHighlight.
  ///
  /// In en, this message translates to:
  /// **'Highlight'**
  String get markHighlight;

  /// No description provided for @markUnderline.
  ///
  /// In en, this message translates to:
  /// **'Underline'**
  String get markUnderline;

  /// No description provided for @markStrikeout.
  ///
  /// In en, this message translates to:
  /// **'Strikethrough'**
  String get markStrikeout;

  /// No description provided for @markFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save that. Try again.'**
  String get markFailed;

  /// No description provided for @notePlaceHint.
  ///
  /// In en, this message translates to:
  /// **'Tap where the note goes'**
  String get notePlaceHint;

  /// No description provided for @notePlaceCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel adding a note'**
  String get notePlaceCancel;

  /// No description provided for @noteTitle.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get noteTitle;

  /// No description provided for @noteHint.
  ///
  /// In en, this message translates to:
  /// **'Write a note'**
  String get noteHint;

  /// No description provided for @noteSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get noteSave;

  /// No description provided for @noteDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get noteDelete;

  /// No description provided for @noteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note: {text}'**
  String noteLabel(String text);

  /// No description provided for @drawStart.
  ///
  /// In en, this message translates to:
  /// **'Draw'**
  String get drawStart;

  /// No description provided for @drawCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel drawing'**
  String get drawCancel;

  /// No description provided for @drawKeepDrawing.
  ///
  /// In en, this message translates to:
  /// **'Keep drawing'**
  String get drawKeepDrawing;

  /// No description provided for @drawDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'Everything you drew or erased since you picked up the pen will be undone.'**
  String get drawDiscardBody;

  /// No description provided for @drawHint.
  ///
  /// In en, this message translates to:
  /// **'Draw with one finger. Scroll and zoom with two.'**
  String get drawHint;

  /// No description provided for @penTool.
  ///
  /// In en, this message translates to:
  /// **'Pen'**
  String get penTool;

  /// No description provided for @eraserTool.
  ///
  /// In en, this message translates to:
  /// **'Eraser'**
  String get eraserTool;

  /// No description provided for @penColourLabel.
  ///
  /// In en, this message translates to:
  /// **'Pen colour: {colour}'**
  String penColourLabel(String colour);

  /// No description provided for @penWidthLabel.
  ///
  /// In en, this message translates to:
  /// **'Line width: {width}'**
  String penWidthLabel(String width);

  /// No description provided for @penBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get penBlack;

  /// No description provided for @penBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get penBlue;

  /// No description provided for @penRed.
  ///
  /// In en, this message translates to:
  /// **'Red'**
  String get penRed;

  /// No description provided for @penGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get penGreen;

  /// No description provided for @penOrange.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get penOrange;

  /// No description provided for @penFine.
  ///
  /// In en, this message translates to:
  /// **'Fine'**
  String get penFine;

  /// No description provided for @penMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium'**
  String get penMedium;

  /// No description provided for @penBold.
  ///
  /// In en, this message translates to:
  /// **'Bold'**
  String get penBold;

  /// No description provided for @colourYellow.
  ///
  /// In en, this message translates to:
  /// **'Yellow'**
  String get colourYellow;

  /// No description provided for @colourPink.
  ///
  /// In en, this message translates to:
  /// **'Pink'**
  String get colourPink;

  /// No description provided for @colourOther.
  ///
  /// In en, this message translates to:
  /// **'Other colour'**
  String get colourOther;

  /// No description provided for @undo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// No description provided for @redo.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get redo;

  /// No description provided for @selectionDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get selectionDone;

  /// No description provided for @annotationEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit annotation'**
  String get annotationEdit;

  /// No description provided for @annotationCancelEdit.
  ///
  /// In en, this message translates to:
  /// **'Cancel changes'**
  String get annotationCancelEdit;

  /// No description provided for @annotationKeepEditing.
  ///
  /// In en, this message translates to:
  /// **'Keep editing'**
  String get annotationKeepEditing;

  /// No description provided for @annotationDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'The colour and comment go back to how they were before you tapped it.'**
  String get annotationDiscardBody;

  /// No description provided for @annotationColour.
  ///
  /// In en, this message translates to:
  /// **'Colour: {colour}'**
  String annotationColour(String colour);

  /// In the text selection menu: highlight the text and write a comment on it. Also the comment editor's title.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get commentTitle;

  /// No description provided for @commentHint.
  ///
  /// In en, this message translates to:
  /// **'Write a comment'**
  String get commentHint;

  /// No description provided for @annotationDeleted.
  ///
  /// In en, this message translates to:
  /// **'{kind} deleted'**
  String annotationDeleted(String kind);

  /// No description provided for @annotationsTitle.
  ///
  /// In en, this message translates to:
  /// **'Annotations'**
  String get annotationsTitle;

  /// No description provided for @annotationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No highlights or notes yet. To highlight, press and hold on text and choose Highlight. To add a note, tap the note button at the bottom.'**
  String get annotationsEmpty;

  /// No description provided for @annotationsFilterAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get annotationsFilterAll;

  /// No description provided for @annotationsFilterHighlights.
  ///
  /// In en, this message translates to:
  /// **'Highlights'**
  String get annotationsFilterHighlights;

  /// No description provided for @annotationsFilterUnderlines.
  ///
  /// In en, this message translates to:
  /// **'Underlines'**
  String get annotationsFilterUnderlines;

  /// No description provided for @annotationsFilterStrikeouts.
  ///
  /// In en, this message translates to:
  /// **'Strikethroughs'**
  String get annotationsFilterStrikeouts;

  /// No description provided for @annotationsFilterNotes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get annotationsFilterNotes;

  /// No description provided for @annotationsFilterDrawings.
  ///
  /// In en, this message translates to:
  /// **'Drawings'**
  String get annotationsFilterDrawings;

  /// No description provided for @annotationDrawing.
  ///
  /// In en, this message translates to:
  /// **'Drawing'**
  String get annotationDrawing;

  /// No description provided for @annotationQuote.
  ///
  /// In en, this message translates to:
  /// **'“{text}”'**
  String annotationQuote(String text);

  /// No description provided for @annotationsExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get annotationsExport;

  /// No description provided for @annotationsSaveMarkdown.
  ///
  /// In en, this message translates to:
  /// **'Save as Markdown'**
  String get annotationsSaveMarkdown;

  /// No description provided for @annotationsShareText.
  ///
  /// In en, this message translates to:
  /// **'Share as text'**
  String get annotationsShareText;

  /// No description provided for @annotationsSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to Downloads as {name}'**
  String annotationsSaved(String name);

  /// No description provided for @annotationsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the annotations.'**
  String get annotationsSaveFailed;

  /// No description provided for @annotationsShareFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t share the annotations.'**
  String get annotationsShareFailed;

  /// No description provided for @exportHeading.
  ///
  /// In en, this message translates to:
  /// **'Annotations: {name}'**
  String exportHeading(String name);

  /// No description provided for @exportedOn.
  ///
  /// In en, this message translates to:
  /// **'Exported from PageWick on {date}.'**
  String exportedOn(String date);

  /// No description provided for @exportItem.
  ///
  /// In en, this message translates to:
  /// **'{kind}: {text}'**
  String exportItem(String kind, String text);

  /// The name of the exported file, without its extension.
  ///
  /// In en, this message translates to:
  /// **'{name} - annotations'**
  String exportFileName(String name);

  /// No description provided for @openedJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get openedJustNow;

  /// No description provided for @openedMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 minute ago} other{{count} minutes ago}}'**
  String openedMinutesAgo(int count);

  /// No description provided for @openedHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 hour ago} other{{count} hours ago}}'**
  String openedHoursAgo(int count);

  /// No description provided for @openedYesterday.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get openedYesterday;

  /// No description provided for @recentRemoved.
  ///
  /// In en, this message translates to:
  /// **'Removed from Recent'**
  String get recentRemoved;

  /// No description provided for @favouritesTitle.
  ///
  /// In en, this message translates to:
  /// **'Favourites'**
  String get favouritesTitle;

  /// No description provided for @recentlyOpenedTitle.
  ///
  /// In en, this message translates to:
  /// **'Recently opened'**
  String get recentlyOpenedTitle;

  /// No description provided for @favouriteAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to favourites'**
  String get favouriteAdd;

  /// No description provided for @favouriteRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from favourites'**
  String get favouriteRemove;

  /// No description provided for @recentMissing.
  ///
  /// In en, this message translates to:
  /// **'File not found'**
  String get recentMissing;

  /// No description provided for @missingTitle.
  ///
  /// In en, this message translates to:
  /// **'File not found'**
  String get missingTitle;

  /// No description provided for @missingBody.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" is no longer at:\n{path}\n\nIt may have been moved, renamed or deleted.'**
  String missingBody(String name, String path);

  /// No description provided for @missingRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from Recent'**
  String get missingRemove;

  /// No description provided for @missingRemoveFavourite.
  ///
  /// In en, this message translates to:
  /// **'Remove from Favourites'**
  String get missingRemoveFavourite;

  /// No description provided for @missingRemoveBoth.
  ///
  /// In en, this message translates to:
  /// **'Remove from Recent and Favourites'**
  String get missingRemoveBoth;

  /// No description provided for @missingLocate.
  ///
  /// In en, this message translates to:
  /// **'Locate…'**
  String get missingLocate;

  /// No description provided for @locateTitle.
  ///
  /// In en, this message translates to:
  /// **'Find \"{name}\"'**
  String locateTitle(String name);

  /// No description provided for @locateWrongFile.
  ///
  /// In en, this message translates to:
  /// **'That\'s a different file. Pick the same PDF, wherever it is now.'**
  String get locateWrongFile;

  /// No description provided for @tabAllPdfs.
  ///
  /// In en, this message translates to:
  /// **'All PDFs'**
  String get tabAllPdfs;

  /// No description provided for @allPdfsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search PDFs by name'**
  String get allPdfsSearchHint;

  /// No description provided for @allPdfsClearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get allPdfsClearSearch;

  /// No description provided for @allPdfsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No PDFs found on this phone.'**
  String get allPdfsEmpty;

  /// No description provided for @allPdfsShowAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get allPdfsShowAll;

  /// No description provided for @allPdfsShowNotOpened.
  ///
  /// In en, this message translates to:
  /// **'Not opened yet'**
  String get allPdfsShowNotOpened;

  /// No description provided for @allPdfsShowLabel.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get allPdfsShowLabel;

  /// No description provided for @allPdfsNoFavourites.
  ///
  /// In en, this message translates to:
  /// **'No favourites yet. Tap the star next to a PDF to add it.'**
  String get allPdfsNoFavourites;

  /// No description provided for @allPdfsAllOpened.
  ///
  /// In en, this message translates to:
  /// **'You\'ve opened every PDF on this phone.'**
  String get allPdfsAllOpened;

  /// No description provided for @allPdfsGroupToday.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get allPdfsGroupToday;

  /// No description provided for @allPdfsGroupThisWeek.
  ///
  /// In en, this message translates to:
  /// **'This week'**
  String get allPdfsGroupThisWeek;

  /// No description provided for @allPdfsGroupThisMonth.
  ///
  /// In en, this message translates to:
  /// **'This month'**
  String get allPdfsGroupThisMonth;

  /// No description provided for @allPdfsGroupThisYear.
  ///
  /// In en, this message translates to:
  /// **'Earlier this year'**
  String get allPdfsGroupThisYear;

  /// No description provided for @allPdfsGroupOver10Mb.
  ///
  /// In en, this message translates to:
  /// **'Over 10 MB'**
  String get allPdfsGroupOver10Mb;

  /// No description provided for @allPdfsGroup1To10Mb.
  ///
  /// In en, this message translates to:
  /// **'1 to 10 MB'**
  String get allPdfsGroup1To10Mb;

  /// No description provided for @allPdfsGroupUnder1Mb.
  ///
  /// In en, this message translates to:
  /// **'Under 1 MB'**
  String get allPdfsGroupUnder1Mb;

  /// No description provided for @allPdfsSortByDateModified.
  ///
  /// In en, this message translates to:
  /// **'Date modified'**
  String get allPdfsSortByDateModified;

  /// No description provided for @allPdfsShowAsGrid.
  ///
  /// In en, this message translates to:
  /// **'Show as grid'**
  String get allPdfsShowAsGrid;

  /// No description provided for @allPdfsShowAsList.
  ///
  /// In en, this message translates to:
  /// **'Show as list'**
  String get allPdfsShowAsList;

  /// No description provided for @allPdfsFavourite.
  ///
  /// In en, this message translates to:
  /// **'Favourite'**
  String get allPdfsFavourite;

  /// No description provided for @allPdfsSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get allPdfsSelectHint;

  /// No description provided for @allPdfsUnselectHint.
  ///
  /// In en, this message translates to:
  /// **'Unselect'**
  String get allPdfsUnselectHint;

  /// No description provided for @allPdfsStopSelecting.
  ///
  /// In en, this message translates to:
  /// **'Stop selecting'**
  String get allPdfsStopSelecting;

  /// No description provided for @allPdfsSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String allPdfsSelectedCount(int count);

  /// No description provided for @allPdfsCombine.
  ///
  /// In en, this message translates to:
  /// **'Combine'**
  String get allPdfsCombine;

  /// No description provided for @allPdfsShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get allPdfsShare;

  /// No description provided for @allPdfsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get allPdfsDelete;

  /// No description provided for @allPdfsCombineNeedsTwo.
  ///
  /// In en, this message translates to:
  /// **'Select at least 2 PDFs to combine'**
  String get allPdfsCombineNeedsTwo;

  /// No description provided for @allPdfsTrashed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 PDF moved to the trash} other{{count} PDFs moved to the trash}}'**
  String allPdfsTrashed(int count);

  /// No description provided for @allPdfsTrashedSome.
  ///
  /// In en, this message translates to:
  /// **'Moved {moved} of {total} PDFs to the trash. The others couldn\'t be moved.'**
  String allPdfsTrashedSome(int moved, int total);

  /// No description provided for @allPdfsTrashFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t move the PDFs to the trash.'**
  String get allPdfsTrashFailed;

  /// No description provided for @allPdfsMove.
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get allPdfsMove;

  /// No description provided for @moveTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Move 1 PDF to} other{Move {count} PDFs to}}'**
  String moveTitle(int count);

  /// No description provided for @moveAlreadyHere.
  ///
  /// In en, this message translates to:
  /// **'Already here'**
  String get moveAlreadyHere;

  /// No description provided for @moveShowFolders.
  ///
  /// In en, this message translates to:
  /// **'Show folders in {name}'**
  String moveShowFolders(String name);

  /// No description provided for @moveHideFolders.
  ///
  /// In en, this message translates to:
  /// **'Hide folders in {name}'**
  String moveHideFolders(String name);

  /// No description provided for @allPdfsMoved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Moved 1 PDF to {folder}} other{Moved {count} PDFs to {folder}}}'**
  String allPdfsMoved(int count, String folder);

  /// No description provided for @allPdfsMovedSome.
  ///
  /// In en, this message translates to:
  /// **'Moved {moved} of {total} PDFs to {folder}. The others couldn\'t be moved.'**
  String allPdfsMovedSome(int moved, int total, String folder);

  /// While PDFs are moved to or from an SD card, which takes a while.
  ///
  /// In en, this message translates to:
  /// **'Moving {number} of {count}…'**
  String allPdfsMoving(int number, int count);

  /// No description provided for @allPdfsMoveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t move the PDFs.'**
  String get allPdfsMoveFailed;

  /// No description provided for @allPdfsMoveBackFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t put the PDFs back.'**
  String get allPdfsMoveBackFailed;

  /// No description provided for @allPdfsDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Delete 1 PDF?} other{Delete {count} PDFs?}}'**
  String allPdfsDeleteTitle(int count);

  /// No description provided for @allPdfsDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'They go to the phone\'s trash, and Android deletes them for good after 30 days. They also leave Recent and Favourites.'**
  String get allPdfsDeleteBody;

  /// No description provided for @allPdfsNoneInFolder.
  ///
  /// In en, this message translates to:
  /// **'No PDFs in {folder}.'**
  String allPdfsNoneInFolder(String folder);

  /// No description provided for @allPdfsNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No PDFs match \"{query}\".'**
  String allPdfsNoMatch(String query);

  /// No description provided for @sortBySize.
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get sortBySize;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsReading.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get settingsReading;

  /// No description provided for @settingsLibrary.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get settingsLibrary;

  /// No description provided for @settingsBackup.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get settingsBackup;

  /// No description provided for @settingsUpdatesAndAbout.
  ///
  /// In en, this message translates to:
  /// **'Updates and about'**
  String get settingsUpdatesAndAbout;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About PageWick'**
  String get settingsAbout;

  /// No description provided for @settingsNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get settingsNone;

  /// No description provided for @pdfsOpenWith.
  ///
  /// In en, this message translates to:
  /// **'PDFs open with'**
  String get pdfsOpenWith;

  /// No description provided for @openWithScrollFitWidth.
  ///
  /// In en, this message translates to:
  /// **'Scroll, fit width'**
  String get openWithScrollFitWidth;

  /// No description provided for @openWithScrollFitPage.
  ///
  /// In en, this message translates to:
  /// **'Scroll, fit page'**
  String get openWithScrollFitPage;

  /// No description provided for @openWithNote.
  ///
  /// In en, this message translates to:
  /// **'A PDF you\'ve opened before keeps its own choice of Scroll or One page.'**
  String get openWithNote;

  /// No description provided for @clearRecentTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear the Recent list'**
  String get clearRecentTitle;

  /// No description provided for @clearRecentConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Clear the Recent list?'**
  String get clearRecentConfirmTitle;

  /// No description provided for @clearRecentConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Documents leave the list, but each one still opens where you left off.'**
  String get clearRecentConfirmBody;

  /// No description provided for @clearRecentConfirm.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get clearRecentConfirm;

  /// No description provided for @recentCleared.
  ///
  /// In en, this message translates to:
  /// **'Recent list cleared'**
  String get recentCleared;

  /// No description provided for @importedCopiesTitle.
  ///
  /// In en, this message translates to:
  /// **'Imported copies'**
  String get importedCopiesTitle;

  /// No description provided for @importedCopiesTotal.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 file, {size}} other{{count} files, {size}}}'**
  String importedCopiesTotal(int count, String size);

  /// No description provided for @importedCopiesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No imported copies.\n\nWhen another app shares a PDF that PageWick can\'t open where it is, a copy is kept here.'**
  String get importedCopiesEmpty;

  /// No description provided for @importedDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get importedDeleteTooltip;

  /// No description provided for @importedDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String importedDeleteTitle(String name);

  /// No description provided for @importedDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'This copy and its place in Recent are removed from this phone. The original in the other app isn\'t affected.'**
  String get importedDeleteBody;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @importedDeleted.
  ///
  /// In en, this message translates to:
  /// **'Copy deleted'**
  String get importedDeleted;

  /// No description provided for @aboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutTitle;

  /// No description provided for @aboutTagline.
  ///
  /// In en, this message translates to:
  /// **'A private PDF reader. No tracking, and online only to check for updates, if you turn that on.'**
  String get aboutTagline;

  /// No description provided for @aboutVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String aboutVersion(String version);

  /// No description provided for @aboutSourceCode.
  ///
  /// In en, this message translates to:
  /// **'Source code'**
  String get aboutSourceCode;

  /// No description provided for @aboutReportProblem.
  ///
  /// In en, this message translates to:
  /// **'Report a problem'**
  String get aboutReportProblem;

  /// No description provided for @aboutPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get aboutPrivacy;

  /// No description provided for @aboutLicenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licences'**
  String get aboutLicenses;

  /// No description provided for @aboutShareLogs.
  ///
  /// In en, this message translates to:
  /// **'Share logs'**
  String get aboutShareLogs;

  /// No description provided for @aboutShareLogsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'See what the log contains before you send it'**
  String get aboutShareLogsSubtitle;

  /// No description provided for @logsTitle.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get logsTitle;

  /// No description provided for @logsEmpty.
  ///
  /// In en, this message translates to:
  /// **'The log is empty.'**
  String get logsEmpty;

  /// No description provided for @logsNote.
  ///
  /// In en, this message translates to:
  /// **'File locations are shortened to the file name. Nothing is sent unless you share it.'**
  String get logsNote;

  /// No description provided for @logsShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get logsShare;

  /// No description provided for @backupTitle.
  ///
  /// In en, this message translates to:
  /// **'Back up library'**
  String get backupTitle;

  /// No description provided for @backupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Recent, reading positions, bookmarks and annotations, as a .zip in Downloads'**
  String get backupSubtitle;

  /// No description provided for @backupWorking.
  ///
  /// In en, this message translates to:
  /// **'Backing up…'**
  String get backupWorking;

  /// No description provided for @backupSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to Downloads as {name}'**
  String backupSaved(String name);

  /// No description provided for @backupFailed.
  ///
  /// In en, this message translates to:
  /// **'The backup couldn\'t be saved.'**
  String get backupFailed;

  /// No description provided for @restoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup'**
  String get restoreTitle;

  /// No description provided for @restoreSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Adds the documents, bookmarks and annotations from a PageWick backup'**
  String get restoreSubtitle;

  /// No description provided for @restoreConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore this backup?'**
  String get restoreConfirmTitle;

  /// No description provided for @restoreConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Made {date}, with {count, plural, =1{1 document} other{{count} documents}}.\n\nThey\'re added to your library. A document that\'s in both keeps whichever was read more recently. Bookmarks and annotations from both are kept.'**
  String restoreConfirmBody(String date, int count);

  /// No description provided for @restoreConfirm.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get restoreConfirm;

  /// No description provided for @restoreWorking.
  ///
  /// In en, this message translates to:
  /// **'Restoring…'**
  String get restoreWorking;

  /// No description provided for @restoreDone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing new in this backup} =1{Restored 1 document} other{Restored {count} documents}}'**
  String restoreDone(int count);

  /// No description provided for @restoreDoneWithAnnotations.
  ///
  /// In en, this message translates to:
  /// **'Restored {documents, plural, =1{1 document} other{{documents} documents}} and {annotations, plural, =1{1 annotation} other{{annotations} annotations}}'**
  String restoreDoneWithAnnotations(int documents, int annotations);

  /// No description provided for @restoreDoneAnnotations.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Restored 1 annotation} other{Restored {count} annotations}}'**
  String restoreDoneAnnotations(int count);

  /// No description provided for @backupNotBackup.
  ///
  /// In en, this message translates to:
  /// **'That file isn\'t a PageWick backup.'**
  String get backupNotBackup;

  /// No description provided for @backupTooNew.
  ///
  /// In en, this message translates to:
  /// **'This backup was made by a newer version of PageWick. Update the app, then try again.'**
  String get backupTooNew;

  /// No description provided for @backupDamaged.
  ///
  /// In en, this message translates to:
  /// **'This backup is damaged and couldn\'t be read.'**
  String get backupDamaged;

  /// No description provided for @styleLabel.
  ///
  /// In en, this message translates to:
  /// **'Style'**
  String get styleLabel;

  /// No description provided for @styleMaterial.
  ///
  /// In en, this message translates to:
  /// **'Material'**
  String get styleMaterial;

  /// No description provided for @styleExpressive.
  ///
  /// In en, this message translates to:
  /// **'Expressive'**
  String get styleExpressive;

  /// The chosen style and its colour in Settings: Expressive, green.
  ///
  /// In en, this message translates to:
  /// **'{style}, {colour}'**
  String styleWithColour(String style, String colour);

  /// No description provided for @expressiveGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get expressiveGreen;

  /// No description provided for @expressiveOxblood.
  ///
  /// In en, this message translates to:
  /// **'Oxblood'**
  String get expressiveOxblood;

  /// No description provided for @expressiveNavy.
  ///
  /// In en, this message translates to:
  /// **'Navy'**
  String get expressiveNavy;

  /// No description provided for @expressiveWalnut.
  ///
  /// In en, this message translates to:
  /// **'Walnut'**
  String get expressiveWalnut;

  /// No description provided for @expressiveTeal.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get expressiveTeal;

  /// No description provided for @expressiveDusk.
  ///
  /// In en, this message translates to:
  /// **'Dusk'**
  String get expressiveDusk;

  /// No description provided for @expressiveBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get expressiveBlack;

  /// No description provided for @materialColourLabel.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get materialColourLabel;

  /// No description provided for @materialColourBrown.
  ///
  /// In en, this message translates to:
  /// **'Candle-wood brown'**
  String get materialColourBrown;

  /// No description provided for @materialColourSlate.
  ///
  /// In en, this message translates to:
  /// **'Slate blue'**
  String get materialColourSlate;

  /// No description provided for @materialColourTeal.
  ///
  /// In en, this message translates to:
  /// **'Sea teal'**
  String get materialColourTeal;

  /// No description provided for @materialColourMist.
  ///
  /// In en, this message translates to:
  /// **'Mist blue'**
  String get materialColourMist;

  /// No description provided for @materialColourSage.
  ///
  /// In en, this message translates to:
  /// **'Sage'**
  String get materialColourSage;

  /// No description provided for @materialColourDusk.
  ///
  /// In en, this message translates to:
  /// **'Dusk lavender'**
  String get materialColourDusk;

  /// No description provided for @materialSchemeLabel.
  ///
  /// In en, this message translates to:
  /// **'Scheme'**
  String get materialSchemeLabel;

  /// No description provided for @materialSchemeTonalSpot.
  ///
  /// In en, this message translates to:
  /// **'Tonal spot'**
  String get materialSchemeTonalSpot;

  /// No description provided for @materialSchemeTonalSpotNote.
  ///
  /// In en, this message translates to:
  /// **'Calm, mostly the colour\'s own hue'**
  String get materialSchemeTonalSpotNote;

  /// No description provided for @materialSchemeNeutral.
  ///
  /// In en, this message translates to:
  /// **'Neutral'**
  String get materialSchemeNeutral;

  /// No description provided for @materialSchemeNeutralNote.
  ///
  /// In en, this message translates to:
  /// **'Nearly grey, with a hint of the colour'**
  String get materialSchemeNeutralNote;

  /// No description provided for @materialSchemeVibrant.
  ///
  /// In en, this message translates to:
  /// **'Vibrant'**
  String get materialSchemeVibrant;

  /// No description provided for @materialSchemeVibrantNote.
  ///
  /// In en, this message translates to:
  /// **'Fuller colour everywhere'**
  String get materialSchemeVibrantNote;

  /// No description provided for @materialSchemeExpressive.
  ///
  /// In en, this message translates to:
  /// **'Playful'**
  String get materialSchemeExpressive;

  /// No description provided for @materialSchemeExpressiveNote.
  ///
  /// In en, this message translates to:
  /// **'Shifts the hues for livelier contrasts'**
  String get materialSchemeExpressiveNote;

  /// No description provided for @materialSchemeFidelity.
  ///
  /// In en, this message translates to:
  /// **'Fidelity'**
  String get materialSchemeFidelity;

  /// No description provided for @materialSchemeFidelityNote.
  ///
  /// In en, this message translates to:
  /// **'Stays as close to the colour as it can'**
  String get materialSchemeFidelityNote;

  /// No description provided for @materialSchemeMonochrome.
  ///
  /// In en, this message translates to:
  /// **'Monochrome'**
  String get materialSchemeMonochrome;

  /// No description provided for @materialSchemeMonochromeNote.
  ///
  /// In en, this message translates to:
  /// **'Greys only, whatever the colour'**
  String get materialSchemeMonochromeNote;

  /// No description provided for @pageColourTitle.
  ///
  /// In en, this message translates to:
  /// **'Page colour'**
  String get pageColourTitle;

  /// No description provided for @pageColourNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get pageColourNormal;

  /// No description provided for @pageColourSepia.
  ///
  /// In en, this message translates to:
  /// **'Sepia'**
  String get pageColourSepia;

  /// No description provided for @pageColourNight.
  ///
  /// In en, this message translates to:
  /// **'Night'**
  String get pageColourNight;

  /// No description provided for @pageColourBlack.
  ///
  /// In en, this message translates to:
  /// **'Black'**
  String get pageColourBlack;

  /// No description provided for @railLabel.
  ///
  /// In en, this message translates to:
  /// **'Scroll to a page'**
  String get railLabel;

  /// No description provided for @pageOfCount.
  ///
  /// In en, this message translates to:
  /// **'Page {page} of {count}'**
  String pageOfCount(int page, int count);

  /// No description provided for @updatesAutoLabel.
  ///
  /// In en, this message translates to:
  /// **'Check automatically'**
  String get updatesAutoLabel;

  /// No description provided for @updatesAutoSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Asks GitHub once a day. Nothing else is sent.'**
  String get updatesAutoSubtitle;

  /// No description provided for @updatesCheckNow.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get updatesCheckNow;

  /// No description provided for @updatesInstalled.
  ///
  /// In en, this message translates to:
  /// **'You have version {version}'**
  String updatesInstalled(String version);

  /// No description provided for @updatesChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get updatesChecking;

  /// No description provided for @updatesLatest.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is the latest'**
  String updatesLatest(String version);

  /// No description provided for @updatesCheckedToday.
  ///
  /// In en, this message translates to:
  /// **'Last checked today at {time}'**
  String updatesCheckedToday(String time);

  /// No description provided for @updatesCheckedYesterday.
  ///
  /// In en, this message translates to:
  /// **'Last checked yesterday at {time}'**
  String updatesCheckedYesterday(String time);

  /// No description provided for @updatesCheckedOn.
  ///
  /// In en, this message translates to:
  /// **'Last checked on {date}'**
  String updatesCheckedOn(String date);

  /// No description provided for @updatesWhatsNewTitle.
  ///
  /// In en, this message translates to:
  /// **'What\'s new in {version}'**
  String updatesWhatsNewTitle(String version);

  /// No description provided for @updatesAvailableShort.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available'**
  String updatesAvailableShort(String version);

  /// No description provided for @updatesCheckFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach GitHub. Check your connection and try again.'**
  String get updatesCheckFailed;

  /// No description provided for @updatePromptTitle.
  ///
  /// In en, this message translates to:
  /// **'Check for updates?'**
  String get updatePromptTitle;

  /// No description provided for @updatePromptBody.
  ///
  /// In en, this message translates to:
  /// **'PageWick can ask GitHub once a day whether a newer version is out, and tell you when there is one. Only that question is sent: nothing about you or your documents.'**
  String get updatePromptBody;

  /// No description provided for @updatePromptLater.
  ///
  /// In en, this message translates to:
  /// **'You can change this later in Settings.'**
  String get updatePromptLater;

  /// No description provided for @updatePromptNo.
  ///
  /// In en, this message translates to:
  /// **'No thanks'**
  String get updatePromptNo;

  /// No description provided for @updatePromptYes.
  ///
  /// In en, this message translates to:
  /// **'Turn on'**
  String get updatePromptYes;

  /// No description provided for @updateBanner.
  ///
  /// In en, this message translates to:
  /// **'PageWick {version} is available.'**
  String updateBanner(String version);

  /// No description provided for @updateBannerLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get updateBannerLater;

  /// No description provided for @updateBannerShow.
  ///
  /// In en, this message translates to:
  /// **'See update'**
  String get updateBannerShow;

  /// No description provided for @updateSheetTitle.
  ///
  /// In en, this message translates to:
  /// **'PageWick {version}'**
  String updateSheetTitle(String version);

  /// No description provided for @updateWhatsNew.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get updateWhatsNew;

  /// No description provided for @updateDownloadInstall.
  ///
  /// In en, this message translates to:
  /// **'Download and install'**
  String get updateDownloadInstall;

  /// No description provided for @updateInstalling.
  ///
  /// In en, this message translates to:
  /// **'Waiting for Android…'**
  String get updateInstalling;

  /// No description provided for @updatePermissionBody.
  ///
  /// In en, this message translates to:
  /// **'To install updates, Android needs your permission for PageWick to install apps. You only need to allow it once.'**
  String get updatePermissionBody;

  /// No description provided for @updatePermissionAllow.
  ///
  /// In en, this message translates to:
  /// **'Allow'**
  String get updatePermissionAllow;

  /// No description provided for @updateOpenReleasePage.
  ///
  /// In en, this message translates to:
  /// **'Open the release page'**
  String get updateOpenReleasePage;

  /// No description provided for @updateFailedDownload.
  ///
  /// In en, this message translates to:
  /// **'The download stopped. Check your connection and try again.'**
  String get updateFailedDownload;

  /// No description provided for @updateFailedCorrupt.
  ///
  /// In en, this message translates to:
  /// **'The download didn\'t match the published file, so it wasn\'t installed. Try again.'**
  String get updateFailedCorrupt;

  /// No description provided for @updateFailedConflict.
  ///
  /// In en, this message translates to:
  /// **'This copy of PageWick wasn\'t installed from the official releases, so it can\'t be updated here. Download the new version from the release page instead.'**
  String get updateFailedConflict;

  /// No description provided for @updateFailedStorage.
  ///
  /// In en, this message translates to:
  /// **'There isn\'t enough free space to install the update.'**
  String get updateFailedStorage;

  /// No description provided for @updateFailedInstall.
  ///
  /// In en, this message translates to:
  /// **'The update couldn\'t be installed.'**
  String get updateFailedInstall;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading… {percent}%'**
  String updateDownloading(int percent);

  /// No description provided for @updateVerifying.
  ///
  /// In en, this message translates to:
  /// **'Checking the download…'**
  String get updateVerifying;

  /// No description provided for @updateSize.
  ///
  /// In en, this message translates to:
  /// **'Download size: {size}'**
  String updateSize(String size);

  /// No description provided for @newPdfTooltip.
  ///
  /// In en, this message translates to:
  /// **'New PDF'**
  String get newPdfTooltip;

  /// No description provided for @newPdfTitle.
  ///
  /// In en, this message translates to:
  /// **'New PDF'**
  String get newPdfTitle;

  /// No description provided for @newPdfPageSize.
  ///
  /// In en, this message translates to:
  /// **'Page size'**
  String get newPdfPageSize;

  /// No description provided for @newPdfQuality.
  ///
  /// In en, this message translates to:
  /// **'Picture quality'**
  String get newPdfQuality;

  /// No description provided for @pageSizeA4.
  ///
  /// In en, this message translates to:
  /// **'A4'**
  String get pageSizeA4;

  /// No description provided for @pageSizeLetter.
  ///
  /// In en, this message translates to:
  /// **'Letter'**
  String get pageSizeLetter;

  /// Page size: each page takes the shape of its photo.
  ///
  /// In en, this message translates to:
  /// **'Fit photo'**
  String get pageSizeFit;

  /// Picture quality: smaller file, less sharp.
  ///
  /// In en, this message translates to:
  /// **'Smaller'**
  String get qualitySmaller;

  /// No description provided for @qualityStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get qualityStandard;

  /// Picture quality: sharpest, largest file.
  ///
  /// In en, this message translates to:
  /// **'Best'**
  String get qualityBest;

  /// No description provided for @newPdfPageCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}'**
  String newPdfPageCount(int count);

  /// No description provided for @newPdfProgress.
  ///
  /// In en, this message translates to:
  /// **'Creating PDF, {done} of {total} pages'**
  String newPdfProgress(int done, int total);

  /// No description provided for @newPdfPhotoUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Photo {number} couldn\'t be read. Remove it and try again.'**
  String newPdfPhotoUnreadable(int number);

  /// No description provided for @newPdfFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t create the PDF.'**
  String get newPdfFailed;

  /// No description provided for @newPdfPickFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get the photos. Try choosing them again.'**
  String get newPdfPickFailed;

  /// No description provided for @newPdfAddPhotos.
  ///
  /// In en, this message translates to:
  /// **'Add photos'**
  String get newPdfAddPhotos;

  /// No description provided for @newPdfEmpty.
  ///
  /// In en, this message translates to:
  /// **'No photos left. Add some to make a PDF.'**
  String get newPdfEmpty;

  /// No description provided for @newPdfRotate.
  ///
  /// In en, this message translates to:
  /// **'Rotate'**
  String get newPdfRotate;

  /// No description provided for @newPdfRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get newPdfRemove;

  /// No description provided for @newPdfDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard these photos?'**
  String get newPdfDiscardTitle;

  /// No description provided for @newPdfDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'The PDF hasn\'t been created yet.'**
  String get newPdfDiscardBody;

  /// No description provided for @newPdfDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get newPdfDiscard;

  /// No description provided for @newPdfCrop.
  ///
  /// In en, this message translates to:
  /// **'Crop'**
  String get newPdfCrop;

  /// No description provided for @cropTitle.
  ///
  /// In en, this message translates to:
  /// **'Crop photo'**
  String get cropTitle;

  /// No description provided for @cropReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get cropReset;

  /// No description provided for @cropUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This photo couldn\'t be read.'**
  String get cropUnreadable;

  /// No description provided for @cropTopEdge.
  ///
  /// In en, this message translates to:
  /// **'Top edge'**
  String get cropTopEdge;

  /// No description provided for @cropRightEdge.
  ///
  /// In en, this message translates to:
  /// **'Right edge'**
  String get cropRightEdge;

  /// No description provided for @cropBottomEdge.
  ///
  /// In en, this message translates to:
  /// **'Bottom edge'**
  String get cropBottomEdge;

  /// No description provided for @cropLeftEdge.
  ///
  /// In en, this message translates to:
  /// **'Left edge'**
  String get cropLeftEdge;

  /// No description provided for @cropEdgeValue.
  ///
  /// In en, this message translates to:
  /// **'{percent}% cut off'**
  String cropEdgeValue(int percent);

  /// No description provided for @newPdfScan.
  ///
  /// In en, this message translates to:
  /// **'Scan with camera'**
  String get newPdfScan;

  /// No description provided for @newPdfChoosePhotos.
  ///
  /// In en, this message translates to:
  /// **'Choose photos'**
  String get newPdfChoosePhotos;

  /// No description provided for @newPdfScanFailed.
  ///
  /// In en, this message translates to:
  /// **'The scanner couldn\'t start. It needs Google Play services, and the first time, a moment to download.'**
  String get newPdfScanFailed;

  /// No description provided for @organiseMenu.
  ///
  /// In en, this message translates to:
  /// **'Organise pages'**
  String get organiseMenu;

  /// No description provided for @organiseTitle.
  ///
  /// In en, this message translates to:
  /// **'Organise pages'**
  String get organiseTitle;

  /// No description provided for @organiseHint.
  ///
  /// In en, this message translates to:
  /// **'Tap pages to select them. Hold one to drag it, with any others you selected.'**
  String get organiseHint;

  /// No description provided for @organiseDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate'**
  String get organiseDuplicate;

  /// No description provided for @organiseDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get organiseDelete;

  /// No description provided for @organiseSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get organiseSave;

  /// No description provided for @organiseSaveCopy.
  ///
  /// In en, this message translates to:
  /// **'Save as copy'**
  String get organiseSaveCopy;

  /// No description provided for @organiseSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving…'**
  String get organiseSaving;

  /// Added to the file name of a copy saved from Organise pages: "Book (edited).pdf".
  ///
  /// In en, this message translates to:
  /// **'edited'**
  String get organiseCopySuffix;

  /// No description provided for @organiseDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get organiseDiscardTitle;

  /// No description provided for @organiseDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'The pages haven\'t been saved.'**
  String get organiseDiscardBody;

  /// No description provided for @organiseCantOpen.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the pages to organise.'**
  String get organiseCantOpen;

  /// No description provided for @organiseSaved.
  ///
  /// In en, this message translates to:
  /// **'Pages saved'**
  String get organiseSaved;

  /// No description provided for @organiseCopySaved.
  ///
  /// In en, this message translates to:
  /// **'Saved as “{name}” in Documents/PageWick'**
  String organiseCopySaved(String name);

  /// No description provided for @organiseOpenCopy.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get organiseOpenCopy;

  /// No description provided for @saveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the changes. The file is as it was.'**
  String get saveFailed;

  /// No description provided for @saveFailedNoAccess.
  ///
  /// In en, this message translates to:
  /// **'PageWick can\'t change files in this folder. Use Save as copy instead.'**
  String get saveFailedNoAccess;

  /// No description provided for @saveFailedNoSpace.
  ///
  /// In en, this message translates to:
  /// **'There isn\'t enough free space to save. Free up some space and try again.'**
  String get saveFailedNoSpace;

  /// No description provided for @saveFailedChanged.
  ///
  /// In en, this message translates to:
  /// **'Not saved: this PDF was changed after you opened it. Close it and open it again.'**
  String get saveFailedChanged;

  /// No description provided for @extractTitle.
  ///
  /// In en, this message translates to:
  /// **'Extract or split'**
  String get extractTitle;

  /// No description provided for @extractModeExtract.
  ///
  /// In en, this message translates to:
  /// **'Extract pages'**
  String get extractModeExtract;

  /// No description provided for @extractPagesLabel.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get extractPagesLabel;

  /// No description provided for @pageRangesExample.
  ///
  /// In en, this message translates to:
  /// **'For example 1-3, 7, 10-12'**
  String get pageRangesExample;

  /// No description provided for @pageRangesNotUnderstood.
  ///
  /// In en, this message translates to:
  /// **'Type page numbers or ranges, separated by commas: 1-3, 7'**
  String get pageRangesNotUnderstood;

  /// No description provided for @pageRangesOutOfRange.
  ///
  /// In en, this message translates to:
  /// **'Pages go from 1 to {count}.'**
  String pageRangesOutOfRange(int count);

  /// No description provided for @splitEveryN.
  ///
  /// In en, this message translates to:
  /// **'Every few pages'**
  String get splitEveryN;

  /// No description provided for @splitByRanges.
  ///
  /// In en, this message translates to:
  /// **'By ranges'**
  String get splitByRanges;

  /// No description provided for @splitSizeLabel.
  ///
  /// In en, this message translates to:
  /// **'Pages in each PDF'**
  String get splitSizeLabel;

  /// No description provided for @splitSizeInvalid.
  ///
  /// In en, this message translates to:
  /// **'Type a whole number, 1 or more.'**
  String get splitSizeInvalid;

  /// No description provided for @splitRangesLabel.
  ///
  /// In en, this message translates to:
  /// **'Ranges, one PDF each'**
  String get splitRangesLabel;

  /// No description provided for @splitRangesExample.
  ///
  /// In en, this message translates to:
  /// **'For example 1-10, 11-30, 31-120'**
  String get splitRangesExample;

  /// No description provided for @extractProgress.
  ///
  /// In en, this message translates to:
  /// **'Saved {done} of {total}'**
  String extractProgress(int done, int total);

  /// No description provided for @extractFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the pages.'**
  String get extractFailed;

  /// No description provided for @extractSavedBefore.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 PDF was saved before that.} other{{count} PDFs were saved before that.}}'**
  String extractSavedBefore(int count);

  /// No description provided for @extractSavedMany.
  ///
  /// In en, this message translates to:
  /// **'Saved {count} PDFs in Documents/PageWick'**
  String extractSavedMany(int count);

  /// No description provided for @newPdfCombine.
  ///
  /// In en, this message translates to:
  /// **'Combine PDFs'**
  String get newPdfCombine;

  /// No description provided for @combineTitle.
  ///
  /// In en, this message translates to:
  /// **'Combine PDFs'**
  String get combineTitle;

  /// No description provided for @combineEmpty.
  ///
  /// In en, this message translates to:
  /// **'Add the PDFs to combine. Their pages go into one new PDF, in the order listed.'**
  String get combineEmpty;

  /// No description provided for @combineSummary.
  ///
  /// In en, this message translates to:
  /// **'{files, plural, =1{1 PDF} other{{files} PDFs}}, {pages, plural, =1{1 page} other{{pages} pages}}'**
  String combineSummary(int files, int pages);

  /// No description provided for @combineNoPassword.
  ///
  /// In en, this message translates to:
  /// **'The combined PDF won\'t have a password.'**
  String get combineNoPassword;

  /// No description provided for @combineDragHandle.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder'**
  String get combineDragHandle;

  /// No description provided for @combineRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}'**
  String combineRemove(String name);

  /// No description provided for @combineAction.
  ///
  /// In en, this message translates to:
  /// **'Combine'**
  String get combineAction;

  /// No description provided for @combineSaving.
  ///
  /// In en, this message translates to:
  /// **'Combining…'**
  String get combineSaving;

  /// No description provided for @combineAddFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open that PDF.'**
  String get combineAddFailed;

  /// No description provided for @combineFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t combine the PDFs.'**
  String get combineFailed;

  /// No description provided for @combineDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard this list?'**
  String get combineDiscardTitle;

  /// No description provided for @combineDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'The PDFs haven\'t been combined yet.'**
  String get combineDiscardBody;

  /// No description provided for @earlierVersionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Earlier versions'**
  String get earlierVersionsTitle;

  /// No description provided for @earlierVersionsMenu.
  ///
  /// In en, this message translates to:
  /// **'Earlier versions'**
  String get earlierVersionsMenu;

  /// No description provided for @earlierVersionsSettings.
  ///
  /// In en, this message translates to:
  /// **'Earlier versions of PDFs'**
  String get earlierVersionsSettings;

  /// No description provided for @earlierVersionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No earlier versions.\n\nWhen PageWick saves changes over a PDF, it keeps the version it replaced here, so you can put it back.'**
  String get earlierVersionsEmpty;

  /// No description provided for @earlierVersionsTotal.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 earlier version, {size}} other{{count} earlier versions, {size}}}'**
  String earlierVersionsTotal(int count, String size);

  /// No description provided for @earlierVersionsLimit.
  ///
  /// In en, this message translates to:
  /// **'PageWick keeps the 20 newest, up to 512 MB in all. The oldest go first.'**
  String get earlierVersionsLimit;

  /// No description provided for @earlierVersionReplaced.
  ///
  /// In en, this message translates to:
  /// **'Replaced {date}, {size}'**
  String earlierVersionReplaced(String date, String size);

  /// No description provided for @earlierVersionInternalStorage.
  ///
  /// In en, this message translates to:
  /// **'Internal storage'**
  String get earlierVersionInternalStorage;

  /// No description provided for @earlierVersionRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore this version'**
  String get earlierVersionRestore;

  /// No description provided for @earlierVersionSaveCopy.
  ///
  /// In en, this message translates to:
  /// **'Save as copy'**
  String get earlierVersionSaveCopy;

  /// No description provided for @earlierVersionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete this version'**
  String get earlierVersionDelete;

  /// No description provided for @earlierVersionRestoreTitle.
  ///
  /// In en, this message translates to:
  /// **'Restore this version?'**
  String get earlierVersionRestoreTitle;

  /// No description provided for @earlierVersionRestoreBody.
  ///
  /// In en, this message translates to:
  /// **'“{name}” goes back to how it was before {date}, with the bookmarks and annotations it had then. The version it has now is kept here, so you can switch back.'**
  String earlierVersionRestoreBody(String name, String date);

  /// No description provided for @earlierVersionRestoreAction.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get earlierVersionRestoreAction;

  /// No description provided for @earlierVersionRestored.
  ///
  /// In en, this message translates to:
  /// **'Restored the earlier version of “{name}”'**
  String earlierVersionRestored(String name);

  /// No description provided for @earlierVersionRestoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t restore this version. The file is as it was.'**
  String get earlierVersionRestoreFailed;

  /// No description provided for @earlierVersionCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the copy.'**
  String get earlierVersionCopyFailed;

  /// No description provided for @earlierVersionDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this version?'**
  String get earlierVersionDeleteTitle;

  /// No description provided for @earlierVersionDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'It can\'t be brought back.'**
  String get earlierVersionDeleteBody;

  /// No description provided for @earlierVersionDeleted.
  ///
  /// In en, this message translates to:
  /// **'Version deleted'**
  String get earlierVersionDeleted;

  /// No description provided for @earlierVersionDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete this version. It\'s still here.'**
  String get earlierVersionDeleteFailed;

  /// No description provided for @earlierVersionsDeleteAll.
  ///
  /// In en, this message translates to:
  /// **'Delete all'**
  String get earlierVersionsDeleteAll;

  /// No description provided for @earlierVersionsDeleteAllTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete all earlier versions?'**
  String get earlierVersionsDeleteAllTitle;

  /// No description provided for @earlierVersionsDeleteAllBody.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{This deletes 1 version and frees {size}. It can\'t be brought back.} other{This deletes {count} versions and frees {size}. They can\'t be brought back.}}'**
  String earlierVersionsDeleteAllBody(int count, String size);

  /// No description provided for @earlierVersionsDeletedAll.
  ///
  /// In en, this message translates to:
  /// **'Earlier versions deleted'**
  String get earlierVersionsDeletedAll;

  /// No description provided for @earlierVersionsDeleteAllFailed.
  ///
  /// In en, this message translates to:
  /// **'Some versions couldn\'t be deleted.'**
  String get earlierVersionsDeleteAllFailed;

  /// Reader ⋮ menu and the Annotations list's Export menu: saves a new PDF in Documents/PageWick with the highlights, notes and drawings written into it, so other apps show them.
  ///
  /// In en, this message translates to:
  /// **'Save a copy with annotations'**
  String get annotatedCopyMenu;

  /// No description provided for @annotatedCopySaving.
  ///
  /// In en, this message translates to:
  /// **'Saving a copy with annotations…'**
  String get annotatedCopySaving;

  /// No description provided for @annotatedCopyNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'The author of this PDF doesn\'t allow annotations to be added to it. You can still save them as Markdown from the Annotations list.'**
  String get annotatedCopyNotAllowed;

  /// No description provided for @annotatedCopyFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the copy with annotations.'**
  String get annotatedCopyFailed;

  /// No description provided for @ocrMenu.
  ///
  /// In en, this message translates to:
  /// **'Recognise text'**
  String get ocrMenu;

  /// No description provided for @ocrPreparing.
  ///
  /// In en, this message translates to:
  /// **'Getting ready to recognise text…'**
  String get ocrPreparing;

  /// No description provided for @ocrProgress.
  ///
  /// In en, this message translates to:
  /// **'Recognising text: page {done} of {total}'**
  String ocrProgress(int done, int total);

  /// No description provided for @ocrProgressLabel.
  ///
  /// In en, this message translates to:
  /// **'Recognising text'**
  String get ocrProgressLabel;

  /// No description provided for @ocrDoneAll.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Text recognised on 1 page.} other{Text recognised on {count} pages.}}'**
  String ocrDoneAll(int count);

  /// No description provided for @ocrDoneSome.
  ///
  /// In en, this message translates to:
  /// **'Text recognised on {withText} of {read} pages.'**
  String ocrDoneSome(int withText, int read);

  /// No description provided for @ocrDoneNone.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{No text found on this page.} other{No text found on these {count} pages.}}'**
  String ocrDoneNone(int count);

  /// No description provided for @ocrFailedPages.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page couldn\'t be read.} other{{count} pages couldn\'t be read.}}'**
  String ocrFailedPages(int count);

  /// No description provided for @ocrCancelled.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Stopped.} =1{Stopped after 1 page. Recognise text again to carry on.} other{Stopped after {count} pages. Recognise text again to carry on.}}'**
  String ocrCancelled(int count);

  /// No description provided for @ocrGaveUp.
  ///
  /// In en, this message translates to:
  /// **'Text recognition stopped: the pages couldn\'t be read.'**
  String get ocrGaveUp;

  /// No description provided for @ocrNothingToDo.
  ///
  /// In en, this message translates to:
  /// **'Every page has text already.'**
  String get ocrNothingToDo;

  /// No description provided for @ocrOthersBlank.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{The other looks blank.} other{The others look blank.}}'**
  String ocrOthersBlank(int count);

  /// Hint in the search box of a scanned PDF, next to a Recognise text button.
  ///
  /// In en, this message translates to:
  /// **'No text yet'**
  String get searchRecognise;

  /// Hint in the search box of a scanned PDF while its text is being recognised.
  ///
  /// In en, this message translates to:
  /// **'Search works once the first page is recognised.'**
  String get searchWaitForText;

  /// Shown while the searchable copy is being written.
  ///
  /// In en, this message translates to:
  /// **'Saving a searchable copy…'**
  String get searchableCopySaving;

  /// The PDF's permissions forbid changing it, so the recognised text can't be written into a copy.
  ///
  /// In en, this message translates to:
  /// **'The author of this PDF doesn\'t allow changes to it, so a searchable copy can\'t be made. You can still search the text here.'**
  String get searchableCopyNotAllowed;

  /// Writing the searchable copy failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the searchable copy.'**
  String get searchableCopyFailed;

  /// The first tab of the library: Recent, Favourites and Tools.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get tabHome;

  /// Text button at the end of a Home block's heading; opens the full list.
  ///
  /// In en, this message translates to:
  /// **'See all'**
  String get homeSeeAll;

  /// What TalkBack reads for See all beside Recent.
  ///
  /// In en, this message translates to:
  /// **'See all recent PDFs'**
  String get homeSeeAllRecent;

  /// What TalkBack reads for See all beside Favourites.
  ///
  /// In en, this message translates to:
  /// **'See all favourites'**
  String get homeSeeAllFavourites;

  /// Heading of the Tools block on Home.
  ///
  /// In en, this message translates to:
  /// **'Tools'**
  String get homeTools;

  /// Label on the first Recent card, for the last PDF read.
  ///
  /// In en, this message translates to:
  /// **'Continue reading'**
  String get homeContinueReading;

  /// What TalkBack reads for the Continue reading card.
  ///
  /// In en, this message translates to:
  /// **'Continue reading {name}, page {page} of {count}'**
  String homeContinueLabel(String name, int page, int count);

  /// Tool on Home: extract or split pages of a PDF.
  ///
  /// In en, this message translates to:
  /// **'Extract or split'**
  String get toolExtract;

  /// Shown above recent PDFs when a Home tool needs a PDF.
  ///
  /// In en, this message translates to:
  /// **'Choose a PDF.'**
  String get pickPdfTitle;

  /// Shown above the list when Recognise text needs a PDF.
  ///
  /// In en, this message translates to:
  /// **'Choose a scanned PDF. Only PDFs with pages that have no text of their own are listed.'**
  String get pickScannedTitle;

  /// Recognise text on Home when no recent PDF needs it.
  ///
  /// In en, this message translates to:
  /// **'No scanned PDFs yet. Recognise text reads PDFs made from photos or scans.'**
  String get pickNoScanned;

  /// Under a folder's name on Folders: how many PDFs it holds, counting its subfolders, and when the newest was last changed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 PDF, newest {date}} other{{count} PDFs, newest {date}}}'**
  String foldersPdfCount(int count, String date);

  /// No description provided for @foldersNoPdfs.
  ///
  /// In en, this message translates to:
  /// **'No PDFs'**
  String get foldersNoPdfs;

  /// Heading on Folders over the PDFs kept in the phone's storage itself, outside any folder.
  ///
  /// In en, this message translates to:
  /// **'PDFs'**
  String get foldersLoosePdfs;

  /// Under a pinned subfolder's name on Folders: as foldersPdfCount, then the folder it is in.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 PDF, newest {date}, in {parent}} other{{count} PDFs, newest {date}, in {parent}}}'**
  String foldersPdfCountIn(int count, String date, String parent);

  /// No description provided for @foldersPin.
  ///
  /// In en, this message translates to:
  /// **'Pin {name}'**
  String foldersPin(String name);

  /// No description provided for @foldersUnpin.
  ///
  /// In en, this message translates to:
  /// **'Unpin {name}'**
  String foldersUnpin(String name);

  /// No description provided for @foldersPinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get foldersPinned;

  /// No description provided for @foldersAll.
  ///
  /// In en, this message translates to:
  /// **'All folders'**
  String get foldersAll;

  /// Heading inside a folder, over its subfolders (the PDFs follow under how many there are).
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get folderSubfolders;

  /// TalkBack label for the row of folder names at the top of a folder, each a button going back to it.
  ///
  /// In en, this message translates to:
  /// **'Where you are'**
  String get folderPathLabel;

  /// No description provided for @folderChooseStorage.
  ///
  /// In en, this message translates to:
  /// **'Choose storage'**
  String get folderChooseStorage;

  /// No description provided for @nameTitle.
  ///
  /// In en, this message translates to:
  /// **'Name the new PDF'**
  String get nameTitle;

  /// No description provided for @nameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get nameLabel;

  /// No description provided for @nameChange.
  ///
  /// In en, this message translates to:
  /// **'Change the name'**
  String get nameChange;

  /// No description provided for @savedWhere.
  ///
  /// In en, this message translates to:
  /// **'Saved in Documents/PageWick'**
  String get savedWhere;

  /// No description provided for @pagesWhere.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}, in Documents/PageWick'**
  String pagesWhere(int count);

  /// No description provided for @movePagesTitle.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Move 1 page} other{Move {count} pages}}'**
  String movePagesTitle(int count);

  /// No description provided for @moveToStart.
  ///
  /// In en, this message translates to:
  /// **'To the start'**
  String get moveToStart;

  /// No description provided for @moveToEnd.
  ///
  /// In en, this message translates to:
  /// **'To the end'**
  String get moveToEnd;

  /// No description provided for @moveAfterPage.
  ///
  /// In en, this message translates to:
  /// **'After page'**
  String get moveAfterPage;

  /// No description provided for @toolsSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get toolsSelectAll;

  /// No description provided for @toolsNeedsPage.
  ///
  /// In en, this message translates to:
  /// **'A PDF needs at least one page.'**
  String get toolsNeedsPage;

  /// No description provided for @organiseNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No changes yet'**
  String get organiseNoChanges;

  /// No description provided for @organiseDeletedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} deleted'**
  String organiseDeletedCount(int count);

  /// No description provided for @organiseRotatedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} rotated'**
  String organiseRotatedCount(int count);

  /// No description provided for @organiseMovedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} moved'**
  String organiseMovedCount(int count);

  /// No description provided for @organiseDuplicatedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} duplicated'**
  String organiseDuplicatedCount(int count);

  /// No description provided for @organiseWas.
  ///
  /// In en, this message translates to:
  /// **'was {page}'**
  String organiseWas(int page);

  /// No description provided for @organiseWasLabel.
  ///
  /// In en, this message translates to:
  /// **'was page {page}'**
  String organiseWasLabel(int page);

  /// No description provided for @organiseCopy.
  ///
  /// In en, this message translates to:
  /// **'copy'**
  String get organiseCopy;

  /// No description provided for @extractSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{name}, {count, plural, =1{1 page} other{{count} pages}}'**
  String extractSubtitle(String name, int count);

  /// No description provided for @extractTapHint.
  ///
  /// In en, this message translates to:
  /// **'Tap pages, or type their numbers. Hold a page to take every page up to it.'**
  String get extractTapHint;

  /// No description provided for @splitRangesHint.
  ///
  /// In en, this message translates to:
  /// **'Each range becomes its own PDF.'**
  String get splitRangesHint;

  /// No description provided for @splitNewPdfs.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new PDF} other{{count} new PDFs}}'**
  String splitNewPdfs(int count);

  /// No description provided for @splitWhere.
  ///
  /// In en, this message translates to:
  /// **'In Documents/PageWick'**
  String get splitWhere;

  /// No description provided for @splitPart.
  ///
  /// In en, this message translates to:
  /// **'Pages {pages}'**
  String splitPart(String pages);

  /// No description provided for @splitPartOne.
  ///
  /// In en, this message translates to:
  /// **'Page {page}'**
  String splitPartOne(String page);

  /// No description provided for @splitFewer.
  ///
  /// In en, this message translates to:
  /// **'Fewer pages'**
  String get splitFewer;

  /// No description provided for @splitMore.
  ///
  /// In en, this message translates to:
  /// **'More pages'**
  String get splitMore;

  /// No description provided for @splitPartSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved'**
  String get splitPartSaved;

  /// No description provided for @combineSubtitleEmpty.
  ///
  /// In en, this message translates to:
  /// **'Several PDFs into one'**
  String get combineSubtitleEmpty;

  /// No description provided for @combineOrderHint.
  ///
  /// In en, this message translates to:
  /// **'Drag a PDF to change the order.'**
  String get combineOrderHint;

  /// No description provided for @combineBecomes.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Becomes page {first}} other{Become pages {first} to {last}}}'**
  String combineBecomes(int count, int first, int last);

  /// No description provided for @combineAddPdfs.
  ///
  /// In en, this message translates to:
  /// **'Add PDFs'**
  String get combineAddPdfs;

  /// No description provided for @combineLocked.
  ///
  /// In en, this message translates to:
  /// **'Has a password'**
  String get combineLocked;

  /// No description provided for @combineAddCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Add 1 PDF} other{Add {count} PDFs}}'**
  String combineAddCount(int count);

  /// No description provided for @combineAddNone.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get combineAddNone;

  /// No description provided for @combineBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse folders'**
  String get combineBrowse;

  /// No description provided for @newPdfPhotoCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 photo} other{{count} photos}}'**
  String newPdfPhotoCount(int count);

  /// No description provided for @newPdfTapHint.
  ///
  /// In en, this message translates to:
  /// **'Tap photos to select them. Hold one to drag it.'**
  String get newPdfTapHint;

  /// No description provided for @newPdfOptions.
  ///
  /// In en, this message translates to:
  /// **'Pages'**
  String get newPdfOptions;

  /// No description provided for @newPdfOptionsPaper.
  ///
  /// In en, this message translates to:
  /// **'{size} pages, {quality} quality'**
  String newPdfOptionsPaper(String size, String quality);

  /// No description provided for @newPdfOptionsFit.
  ///
  /// In en, this message translates to:
  /// **'Pages fit each photo, {quality} quality'**
  String newPdfOptionsFit(String quality);

  /// No description provided for @pageSizeA4Note.
  ///
  /// In en, this message translates to:
  /// **'210 x 297 mm'**
  String get pageSizeA4Note;

  /// No description provided for @pageSizeLetterNote.
  ///
  /// In en, this message translates to:
  /// **'8.5 x 11 inches'**
  String get pageSizeLetterNote;

  /// No description provided for @pageSizeFitNote.
  ///
  /// In en, this message translates to:
  /// **'Each page is the shape of its photo'**
  String get pageSizeFitNote;

  /// No description provided for @qualitySmallerNote.
  ///
  /// In en, this message translates to:
  /// **'A smaller file, for sending'**
  String get qualitySmallerNote;

  /// No description provided for @qualityStandardNote.
  ///
  /// In en, this message translates to:
  /// **'Clear on screen and in print'**
  String get qualityStandardNote;

  /// No description provided for @qualityBestNote.
  ///
  /// In en, this message translates to:
  /// **'Full detail, a larger file'**
  String get qualityBestNote;

  /// No description provided for @newPdfCropOne.
  ///
  /// In en, this message translates to:
  /// **'Crop works on one photo at a time.'**
  String get newPdfCropOne;

  /// No description provided for @newPdfPagesRemoved.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Page removed} other{{count} pages removed}}'**
  String newPdfPagesRemoved(int count);

  /// No description provided for @newPdfScanMoreShort.
  ///
  /// In en, this message translates to:
  /// **'Scan more'**
  String get newPdfScanMoreShort;

  /// Reader ⋮ menu: draw a signature with a finger and place it on a page, then save a signed copy.
  ///
  /// In en, this message translates to:
  /// **'Sign'**
  String get signMenu;

  /// No description provided for @signStop.
  ///
  /// In en, this message translates to:
  /// **'Stop signing'**
  String get signStop;

  /// No description provided for @signPickTitle.
  ///
  /// In en, this message translates to:
  /// **'What do you want to add?'**
  String get signPickTitle;

  /// No description provided for @signSignature.
  ///
  /// In en, this message translates to:
  /// **'Signature'**
  String get signSignature;

  /// No description provided for @signInitials.
  ///
  /// In en, this message translates to:
  /// **'Initials'**
  String get signInitials;

  /// No description provided for @signDate.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get signDate;

  /// No description provided for @signToday.
  ///
  /// In en, this message translates to:
  /// **'Today\'s date'**
  String get signToday;

  /// No description provided for @signDrawAnother.
  ///
  /// In en, this message translates to:
  /// **'Draw another'**
  String get signDrawAnother;

  /// No description provided for @signDrawNew.
  ///
  /// In en, this message translates to:
  /// **'Draw a signature'**
  String get signDrawNew;

  /// No description provided for @signPickNote.
  ///
  /// In en, this message translates to:
  /// **'Hold a signature to delete it. They stay in PageWick on this phone, and aren\'t in library backups.'**
  String get signPickNote;

  /// No description provided for @signDrawSignature.
  ///
  /// In en, this message translates to:
  /// **'Draw your signature'**
  String get signDrawSignature;

  /// No description provided for @signDrawInitials.
  ///
  /// In en, this message translates to:
  /// **'Draw your initials'**
  String get signDrawInitials;

  /// No description provided for @signPad.
  ///
  /// In en, this message translates to:
  /// **'Drawing area'**
  String get signPad;

  /// No description provided for @signPadSignature.
  ///
  /// In en, this message translates to:
  /// **'Sign here with your finger'**
  String get signPadSignature;

  /// No description provided for @signPadInitials.
  ///
  /// In en, this message translates to:
  /// **'Write your initials here'**
  String get signPadInitials;

  /// No description provided for @signInkBlack.
  ///
  /// In en, this message translates to:
  /// **'Black ink'**
  String get signInkBlack;

  /// No description provided for @signInkBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue ink'**
  String get signInkBlue;

  /// No description provided for @signPenFine.
  ///
  /// In en, this message translates to:
  /// **'Fine pen'**
  String get signPenFine;

  /// No description provided for @signPenMedium.
  ///
  /// In en, this message translates to:
  /// **'Medium pen'**
  String get signPenMedium;

  /// No description provided for @signPenBold.
  ///
  /// In en, this message translates to:
  /// **'Bold pen'**
  String get signPenBold;

  /// No description provided for @signClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get signClear;

  /// No description provided for @signTurnPhone.
  ///
  /// In en, this message translates to:
  /// **'Turn the phone sideways for more room.'**
  String get signTurnPhone;

  /// No description provided for @signKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep it for next time'**
  String get signKeep;

  /// No description provided for @signKeepDetail.
  ///
  /// In en, this message translates to:
  /// **'In PageWick, on this phone only.'**
  String get signKeepDetail;

  /// Short name for signKeep, on a floating bar.
  ///
  /// In en, this message translates to:
  /// **'Keep'**
  String get signKeepShort;

  /// No description provided for @signUse.
  ///
  /// In en, this message translates to:
  /// **'Use it'**
  String get signUse;

  /// No description provided for @signDiscardDrawing.
  ///
  /// In en, this message translates to:
  /// **'Discard this drawing?'**
  String get signDiscardDrawing;

  /// No description provided for @signTapTitle.
  ///
  /// In en, this message translates to:
  /// **'Tap where it goes'**
  String get signTapTitle;

  /// No description provided for @signAdded.
  ///
  /// In en, this message translates to:
  /// **'{count} added'**
  String signAdded(int count);

  /// No description provided for @signSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get signSave;

  /// No description provided for @signSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving the signed copy…'**
  String get signSaving;

  /// No description provided for @signSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Signed copy saved'**
  String get signSavedTitle;

  /// No description provided for @signSavedWhere.
  ///
  /// In en, this message translates to:
  /// **'In Documents/PageWick. The original is unchanged.'**
  String get signSavedWhere;

  /// No description provided for @signFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the signed copy.'**
  String get signFailed;

  /// No description provided for @signKeepFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t keep this signature for next time. You can still use it now.'**
  String get signKeepFailed;

  /// No description provided for @signRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get signRemove;

  /// For TalkBack. what: Signature, Initials or Date.
  ///
  /// In en, this message translates to:
  /// **'{what} on page {page}'**
  String signItemLabel(String what, int page);

  /// No description provided for @signMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get signMoveUp;

  /// No description provided for @signMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get signMoveDown;

  /// No description provided for @signMoveLeft.
  ///
  /// In en, this message translates to:
  /// **'Move left'**
  String get signMoveLeft;

  /// No description provided for @signMoveRight.
  ///
  /// In en, this message translates to:
  /// **'Move right'**
  String get signMoveRight;

  /// No description provided for @signLarger.
  ///
  /// In en, this message translates to:
  /// **'Larger'**
  String get signLarger;

  /// No description provided for @signSmaller.
  ///
  /// In en, this message translates to:
  /// **'Smaller'**
  String get signSmaller;

  /// No description provided for @signForbiddenTitle.
  ///
  /// In en, this message translates to:
  /// **'This PDF can\'t be signed'**
  String get signForbiddenTitle;

  /// No description provided for @signForbiddenBody.
  ///
  /// In en, this message translates to:
  /// **'Its author has turned off changes, so PageWick can\'t add a signature to it.'**
  String get signForbiddenBody;

  /// No description provided for @signCertificateTitle.
  ///
  /// In en, this message translates to:
  /// **'Already signed digitally'**
  String get signCertificateTitle;

  /// No description provided for @signCertificateBody.
  ///
  /// In en, this message translates to:
  /// **'This PDF has a certificate signature. Adding yours makes a copy where that one no longer counts. The original keeps it.'**
  String get signCertificateBody;

  /// No description provided for @signCertificateGo.
  ///
  /// In en, this message translates to:
  /// **'Sign a copy'**
  String get signCertificateGo;

  /// No description provided for @signLeaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop without saving?'**
  String get signLeaveTitle;

  /// No description provided for @signLeaveBody.
  ///
  /// In en, this message translates to:
  /// **'What you added to the pages isn\'t in a PDF yet.'**
  String get signLeaveBody;

  /// No description provided for @signLeaveStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get signLeaveStop;

  /// No description provided for @signDeleteTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete this signature?'**
  String get signDeleteTitle;

  /// No description provided for @signDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'PDFs you\'ve already signed with it keep it.'**
  String get signDeleteBody;

  /// No description provided for @dialogOk.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get dialogOk;

  /// No description provided for @formMenu.
  ///
  /// In en, this message translates to:
  /// **'Fill in form'**
  String get formMenu;

  /// No description provided for @formCardTitle.
  ///
  /// In en, this message translates to:
  /// **'This PDF is a form'**
  String get formCardTitle;

  /// No description provided for @formCardBody.
  ///
  /// In en, this message translates to:
  /// **'Fill it in here, then save a copy.'**
  String get formCardBody;

  /// No description provided for @formCardFillIn.
  ///
  /// In en, this message translates to:
  /// **'Fill in'**
  String get formCardFillIn;

  /// No description provided for @formCardNotNow.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get formCardNotNow;

  /// No description provided for @formStop.
  ///
  /// In en, this message translates to:
  /// **'Stop filling in'**
  String get formStop;

  /// No description provided for @formFilledCount.
  ///
  /// In en, this message translates to:
  /// **'{filled} of {total} filled'**
  String formFilledCount(int filled, int total);

  /// Instead of 'n of m filled' in a form with only tick boxes.
  ///
  /// In en, this message translates to:
  /// **'{count} ticked'**
  String formTickedCount(int count);

  /// Under a text field that takes only so many.
  ///
  /// In en, this message translates to:
  /// **'{length} of {most} characters'**
  String formFieldLength(int length, int most);

  /// No description provided for @formCertificateBody.
  ///
  /// In en, this message translates to:
  /// **'This PDF has a certificate signature. Filling it in makes a copy where that one no longer counts. The original keeps it.'**
  String get formCertificateBody;

  /// No description provided for @formCertificateGo.
  ///
  /// In en, this message translates to:
  /// **'Fill in a copy'**
  String get formCertificateGo;

  /// No description provided for @formTapField.
  ///
  /// In en, this message translates to:
  /// **'Tap a field to fill it in'**
  String get formTapField;

  /// No description provided for @formSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get formSave;

  /// No description provided for @formSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving the filled-in copy…'**
  String get formSaving;

  /// Which text field is being typed in, of how many.
  ///
  /// In en, this message translates to:
  /// **'{number} of {total}'**
  String formFieldPlace(int number, int total);

  /// No description provided for @formPreviousField.
  ///
  /// In en, this message translates to:
  /// **'Previous field'**
  String get formPreviousField;

  /// No description provided for @formNextField.
  ///
  /// In en, this message translates to:
  /// **'Next field'**
  String get formNextField;

  /// No description provided for @formDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get formDone;

  /// No description provided for @formSignTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign here'**
  String get formSignTitle;

  /// No description provided for @formSignNote.
  ///
  /// In en, this message translates to:
  /// **'Your saved signatures from Sign. It goes into the signature box, sized to fit.'**
  String get formSignNote;

  /// No description provided for @formSignRemove.
  ///
  /// In en, this message translates to:
  /// **'Take the signature out'**
  String get formSignRemove;

  /// No description provided for @formTapToSign.
  ///
  /// In en, this message translates to:
  /// **'Tap to sign'**
  String get formTapToSign;

  /// No description provided for @formSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Filled-in copy saved'**
  String get formSavedTitle;

  /// No description provided for @formSavedEditable.
  ///
  /// In en, this message translates to:
  /// **'Its fields can still be changed, here or in other apps.'**
  String get formSavedEditable;

  /// No description provided for @formFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the filled-in copy.'**
  String get formFailed;

  /// No description provided for @formReading.
  ///
  /// In en, this message translates to:
  /// **'Reading the form…'**
  String get formReading;

  /// No description provided for @formXfaTitle.
  ///
  /// In en, this message translates to:
  /// **'This form can\'t be filled in here'**
  String get formXfaTitle;

  /// No description provided for @formXfaBody.
  ///
  /// In en, this message translates to:
  /// **'It was made for Adobe\'s own form engine, which only Adobe\'s apps run. You can still type onto the page, as on paper.'**
  String get formXfaBody;

  /// No description provided for @formTypeOnPage.
  ///
  /// In en, this message translates to:
  /// **'Type on the page'**
  String get formTypeOnPage;

  /// No description provided for @formLockedTitle.
  ///
  /// In en, this message translates to:
  /// **'This form can\'t be filled in'**
  String get formLockedTitle;

  /// No description provided for @formLockedBody.
  ///
  /// In en, this message translates to:
  /// **'Its author has turned off filling in, so PageWick can\'t change it.'**
  String get formLockedBody;

  /// No description provided for @formChangesOffTitle.
  ///
  /// In en, this message translates to:
  /// **'This PDF can\'t be filled in'**
  String get formChangesOffTitle;

  /// No description provided for @formChangesOffBody.
  ///
  /// In en, this message translates to:
  /// **'Its author has turned off changes, so PageWick can\'t add anything to it.'**
  String get formChangesOffBody;

  /// No description provided for @formDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard what you filled in?'**
  String get formDiscardTitle;

  /// No description provided for @formDiscardBody.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been saved yet.'**
  String get formDiscardBody;

  /// No description provided for @formKeepFilling.
  ///
  /// In en, this message translates to:
  /// **'Keep filling in'**
  String get formKeepFilling;

  /// No description provided for @formDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get formDiscard;

  /// For TalkBack: a field to type in.
  ///
  /// In en, this message translates to:
  /// **'{label}, text field'**
  String formFieldText(String label);

  /// For TalkBack: a field to choose from.
  ///
  /// In en, this message translates to:
  /// **'{label}, list'**
  String formFieldList(String label);

  /// For TalkBack.
  ///
  /// In en, this message translates to:
  /// **'{label}, tick box'**
  String formFieldTick(String label);

  /// For TalkBack: one round button of a group, such as 'Employment: Student'.
  ///
  /// In en, this message translates to:
  /// **'{label}: {choice}'**
  String formFieldRound(String label, String choice);

  /// For TalkBack.
  ///
  /// In en, this message translates to:
  /// **'{label}, signature box'**
  String formFieldSignature(String label);

  /// No description provided for @formFieldRequired.
  ///
  /// In en, this message translates to:
  /// **'required'**
  String get formFieldRequired;

  /// No description provided for @formFieldEmpty.
  ///
  /// In en, this message translates to:
  /// **'empty'**
  String get formFieldEmpty;

  /// No description provided for @formFieldSigned.
  ///
  /// In en, this message translates to:
  /// **'signed'**
  String get formFieldSigned;

  /// No description provided for @formFlatTools.
  ///
  /// In en, this message translates to:
  /// **'What a tap adds'**
  String get formFlatTools;

  /// No description provided for @formFlatText.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get formFlatText;

  /// No description provided for @formFlatTick.
  ///
  /// In en, this message translates to:
  /// **'Tick'**
  String get formFlatTick;

  /// No description provided for @formFlatTapText.
  ///
  /// In en, this message translates to:
  /// **'Tap where the text goes'**
  String get formFlatTapText;

  /// No description provided for @formFlatTapTick.
  ///
  /// In en, this message translates to:
  /// **'Tap a box to tick it'**
  String get formFlatTapTick;

  /// No description provided for @formTextOnPage.
  ///
  /// In en, this message translates to:
  /// **'Text on the page'**
  String get formTextOnPage;

  /// No description provided for @formTypeHere.
  ///
  /// In en, this message translates to:
  /// **'Type here'**
  String get formTypeHere;

  /// No description provided for @formSmaller.
  ///
  /// In en, this message translates to:
  /// **'Smaller text'**
  String get formSmaller;

  /// No description provided for @formLarger.
  ///
  /// In en, this message translates to:
  /// **'Larger text'**
  String get formLarger;

  /// A text size in points.
  ///
  /// In en, this message translates to:
  /// **'{size} pt'**
  String formTextSize(int size);

  /// What TalkBack calls the floating bar with Home, All PDFs and Folders.
  ///
  /// In en, this message translates to:
  /// **'Library'**
  String get libraryTabsLabel;

  /// For TalkBack: the round button that closes the menu.
  ///
  /// In en, this message translates to:
  /// **'Close the New PDF menu'**
  String get newPdfClose;

  /// Under Scan with camera in the New PDF menu.
  ///
  /// In en, this message translates to:
  /// **'Finds the page edges for you'**
  String get newPdfScanDetail;

  /// Under Choose photos in the New PDF menu.
  ///
  /// In en, this message translates to:
  /// **'Each photo becomes a page'**
  String get newPdfPhotosDetail;

  /// Under Combine PDFs in the New PDF menu.
  ///
  /// In en, this message translates to:
  /// **'Several files into one'**
  String get newPdfCombineDetail;

  /// Inside the search field, once the PDFs are listed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Search 1 PDF by name} other{Search {count} PDFs by name}}'**
  String allPdfsSearchCount(int count);

  /// On Home under Recent, when the only PDF opened is already in Continue reading.
  ///
  /// In en, this message translates to:
  /// **'Other PDFs you open will appear here.'**
  String get homeNoOtherRecent;

  /// Under "3 selected": how big the selected PDFs are together, like 120 KB.
  ///
  /// In en, this message translates to:
  /// **'{size} in all'**
  String selectionSize(String size);

  /// What TalkBack calls the floating bar with Combine, Share, Move and Delete.
  ///
  /// In en, this message translates to:
  /// **'Selected PDFs'**
  String get selectionToolsLabel;

  /// Heading over the PDFs inside a folder.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 PDF} other{{count} PDFs}}'**
  String pdfCount(int count);

  /// What TalkBack calls the reader's floating bar.
  ///
  /// In en, this message translates to:
  /// **'Reading'**
  String get readerToolsLabel;

  /// What TalkBack calls the floating bar while drawing.
  ///
  /// In en, this message translates to:
  /// **'Drawing tools'**
  String get drawToolsLabel;

  /// What TalkBack calls the floating bar over selected text.
  ///
  /// In en, this message translates to:
  /// **'Selected text'**
  String get textToolsLabel;

  /// What TalkBack calls the floating bar while searching.
  ///
  /// In en, this message translates to:
  /// **'Matches'**
  String get matchesLabel;

  /// Short name on a floating bar: the pages' colour, or a highlight's.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get dockColour;

  /// Short name for Strikethrough on the floating bar over selected text.
  ///
  /// In en, this message translates to:
  /// **'Strike'**
  String get dockStrike;

  /// On the floating bar over selected text: opens Share and Select all.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get dockMore;

  /// On a floating bar: goes to the match before, or the form's field before.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get dockPrevious;

  /// On a floating bar: goes to the match after, or the form's field after.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get dockNext;

  /// Which match is shown, on the floating bar.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total}'**
  String searchPosition(int current, int total);

  /// Which match is shown, when there are more than were counted.
  ///
  /// In en, this message translates to:
  /// **'{current} of {total}+'**
  String searchPositionMore(int current, int total);

  /// Under "9 of 31": the page the match is on.
  ///
  /// In en, this message translates to:
  /// **'on page {page}'**
  String searchOnPage(int page);

  /// At the top while drawing.
  ///
  /// In en, this message translates to:
  /// **'Draw on page {page}'**
  String drawOnPage(int page);

  /// Under the section being read, in Contents, when its first page is on screen. How many more pages the section has.
  ///
  /// In en, this message translates to:
  /// **'{left, plural, =0{You\'re on this page} =1{You\'re on this page, 1 page left} other{You\'re on this page, {left} pages left}}'**
  String contentsHere(int left);

  /// Under the section being read, in Contents, when the page on screen is further into it. How many more pages the section has.
  ///
  /// In en, this message translates to:
  /// **'{left, plural, =0{You\'re on page {page}, the last one} =1{You\'re on page {page}, 1 page left} other{You\'re on page {page}, {left} pages left}}'**
  String contentsHereLater(int left, int page);

  /// Short name for Save page as image, under its picture.
  ///
  /// In en, this message translates to:
  /// **'Page as image'**
  String get menuPageImage;

  /// Short name for Save a copy with annotations, under its picture.
  ///
  /// In en, this message translates to:
  /// **'Copy with annotations'**
  String get menuAnnotatedCopy;

  /// Short name for Save a searchable copy, under its picture.
  ///
  /// In en, this message translates to:
  /// **'Searchable copy'**
  String get menuSearchableCopy;

  /// What TalkBack calls the floating bar with Rotate, Move and Delete.
  ///
  /// In en, this message translates to:
  /// **'Selected pages'**
  String get pageToolsLabel;

  /// Why Rotate, Move, Duplicate and Delete are off while no page is selected.
  ///
  /// In en, this message translates to:
  /// **'Select a page first.'**
  String get pageToolsSelectFirst;

  /// Under Save, beside Save as copy.
  ///
  /// In en, this message translates to:
  /// **'Over this PDF. The one before is kept in Earlier versions.'**
  String get organiseSaveDetail;

  /// On the round button that creates the PDF.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get newPdfCreateShort;

  /// The button that saves the chosen pages as a new PDF.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Extract} =1{Extract 1 page} other{Extract {count} pages}}'**
  String extractCount(int count);

  /// The button that splits the PDF: into how many new ones.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Split} other{Split into {count}}}'**
  String splitInto(int count);

  /// Under a large number, when splitting: 10 pages in each.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{page in each} other{pages in each}}'**
  String splitInEach(int count);

  /// Tool on Home and in the reader's ⋮ menu: save a copy with smaller images.
  ///
  /// In en, this message translates to:
  /// **'Compress PDF'**
  String get compressMenu;

  /// No description provided for @compressChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking how small it can get…'**
  String get compressChecking;

  /// For TalkBack: a line to drag over a piece of a page.
  ///
  /// In en, this message translates to:
  /// **'Compare the page now and smaller'**
  String get compressCompare;

  /// No description provided for @compressNow.
  ///
  /// In en, this message translates to:
  /// **'Now {size}'**
  String compressNow(String size);

  /// No description provided for @compressAbout.
  ///
  /// In en, this message translates to:
  /// **'About {size}'**
  String compressAbout(String size);

  /// No description provided for @compressSharp.
  ///
  /// In en, this message translates to:
  /// **'Sharp'**
  String get compressSharp;

  /// No description provided for @compressSharpNote.
  ///
  /// In en, this message translates to:
  /// **'Good for printing'**
  String get compressSharpNote;

  /// No description provided for @compressBalanced.
  ///
  /// In en, this message translates to:
  /// **'Balanced'**
  String get compressBalanced;

  /// No description provided for @compressBalancedNote.
  ///
  /// In en, this message translates to:
  /// **'Clear on any screen'**
  String get compressBalancedNote;

  /// No description provided for @compressSmall.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get compressSmall;

  /// No description provided for @compressSmallNote.
  ///
  /// In en, this message translates to:
  /// **'Smallest that reads well'**
  String get compressSmallNote;

  /// No description provided for @compressHardlySmaller.
  ///
  /// In en, this message translates to:
  /// **'Hardly smaller than now'**
  String get compressHardlySmaller;

  /// No description provided for @compressLimit.
  ///
  /// In en, this message translates to:
  /// **'Fit a size limit'**
  String get compressLimit;

  /// No description provided for @compressLimitNote.
  ///
  /// In en, this message translates to:
  /// **'When a website or email has one'**
  String get compressLimitNote;

  /// No description provided for @compressLimitUnder.
  ///
  /// In en, this message translates to:
  /// **'Under {limit}'**
  String compressLimitUnder(String limit);

  /// Heading over sizes to choose from: 500 KB, 1 MB…
  ///
  /// In en, this message translates to:
  /// **'Keep it under'**
  String get compressLimitTitle;

  /// A size limit to type in.
  ///
  /// In en, this message translates to:
  /// **'Other…'**
  String get compressLimitOther;

  /// No description provided for @compressLimitBlurred.
  ///
  /// In en, this message translates to:
  /// **'Under {limit}, the pages would be too blurred to read.'**
  String compressLimitBlurred(String limit);

  /// No description provided for @compressLimitChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose a size'**
  String get compressLimitChoose;

  /// No description provided for @compressLimitKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep it under {limit}'**
  String compressLimitKeep(String limit);

  /// No description provided for @compressLimitLabel.
  ///
  /// In en, this message translates to:
  /// **'Size in MB'**
  String get compressLimitLabel;

  /// No description provided for @compressLimitNotNumber.
  ///
  /// In en, this message translates to:
  /// **'Type a number, like 1.5.'**
  String get compressLimitNotNumber;

  /// No description provided for @compressLimitTooSmall.
  ///
  /// In en, this message translates to:
  /// **'The pages would be too blurred to read. The least is about {limit}.'**
  String compressLimitTooSmall(String limit);

  /// No description provided for @compressLimitTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The PDF is already smaller than that.'**
  String get compressLimitTooLarge;

  /// No description provided for @compressKeeps.
  ///
  /// In en, this message translates to:
  /// **'Saves a copy. The original stays as it is.'**
  String get compressKeeps;

  /// No description provided for @compressNoPassword.
  ///
  /// In en, this message translates to:
  /// **'The copy won\'t ask for a password.'**
  String get compressNoPassword;

  /// No description provided for @compressSave.
  ///
  /// In en, this message translates to:
  /// **'Save smaller copy'**
  String get compressSave;

  /// No description provided for @compressSaving.
  ///
  /// In en, this message translates to:
  /// **'Making it smaller…'**
  String get compressSaving;

  /// No description provided for @compressProgress.
  ///
  /// In en, this message translates to:
  /// **'Image {done} of {total}'**
  String compressProgress(int done, int total);

  /// No description provided for @compressStillTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t get it under {limit} and still easy to read. Try a larger size.'**
  String compressStillTooLarge(String limit);

  /// No description provided for @compressFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the smaller copy.'**
  String get compressFailed;

  /// No description provided for @compressSavedTitle.
  ///
  /// In en, this message translates to:
  /// **'Smaller copy saved'**
  String get compressSavedTitle;

  /// No description provided for @compressSavedSubtitle.
  ///
  /// In en, this message translates to:
  /// **'It was {before}. The copy is {percent}% smaller.'**
  String compressSavedSubtitle(String before, int percent);

  /// No description provided for @compressOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get compressOpen;

  /// No description provided for @compressShare.
  ///
  /// In en, this message translates to:
  /// **'Share copy'**
  String get compressShare;

  /// No description provided for @compressNoneTitle.
  ///
  /// In en, this message translates to:
  /// **'This PDF is already small'**
  String get compressNoneTitle;

  /// No description provided for @compressNoneBody.
  ///
  /// In en, this message translates to:
  /// **'It has no scans or photos that could be made much smaller.'**
  String get compressNoneBody;

  /// No description provided for @compressNoneExtract.
  ///
  /// In en, this message translates to:
  /// **'If you need to send less, take out just the pages you want.'**
  String get compressNoneExtract;

  /// No description provided for @compressExtract.
  ///
  /// In en, this message translates to:
  /// **'Extract pages'**
  String get compressExtract;

  /// No description provided for @compressForbiddenTitle.
  ///
  /// In en, this message translates to:
  /// **'This PDF can\'t be compressed'**
  String get compressForbiddenTitle;

  /// No description provided for @compressForbiddenBody.
  ///
  /// In en, this message translates to:
  /// **'Its author has limited what may be done with it, and a copy wouldn\'t keep those limits.'**
  String get compressForbiddenBody;

  /// No description provided for @compressFailedTitle.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read this PDF'**
  String get compressFailedTitle;

  /// No description provided for @compressFailedBody.
  ///
  /// In en, this message translates to:
  /// **'Something in it stopped PageWick from finding its images. The PDF hasn\'t been changed.'**
  String get compressFailedBody;

  /// No description provided for @compressCertificateBody.
  ///
  /// In en, this message translates to:
  /// **'This PDF has a certificate signature, which won\'t count in the smaller copy. The original keeps it.'**
  String get compressCertificateBody;

  /// No description provided for @compressCertificateGo.
  ///
  /// In en, this message translates to:
  /// **'Compress anyway'**
  String get compressCertificateGo;

  /// No description provided for @chooseFolder.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder'**
  String get chooseFolder;

  /// No description provided for @openPdf.
  ///
  /// In en, this message translates to:
  /// **'Open a PDF'**
  String get openPdf;

  /// Windows: title of the dialog that asks for a PDF when a Home tool needs one.
  ///
  /// In en, this message translates to:
  /// **'{tool, select, sign{Choose a PDF to sign} fillIn{Choose a form to fill in} organise{Choose a PDF to organise} extract{Choose a PDF to extract from or split} compress{Choose a PDF to compress} share{Choose a PDF to share} other{Choose a PDF}}'**
  String pickPdfFor(String tool);

  /// No description provided for @pickOtherPdfs.
  ///
  /// In en, this message translates to:
  /// **'Other PDFs'**
  String get pickOtherPdfs;

  /// No description provided for @pickChoose.
  ///
  /// In en, this message translates to:
  /// **'Choose'**
  String get pickChoose;

  /// No description provided for @tabsOpen.
  ///
  /// In en, this message translates to:
  /// **'Open a PDF (Ctrl+O)'**
  String get tabsOpen;

  /// No description provided for @tabsClose.
  ///
  /// In en, this message translates to:
  /// **'Close (Ctrl+W)'**
  String get tabsClose;

  /// No description provided for @tabsCloseThis.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get tabsCloseThis;

  /// No description provided for @tabsCloseOthers.
  ///
  /// In en, this message translates to:
  /// **'Close other tabs'**
  String get tabsCloseOthers;

  /// No description provided for @windowMinimise.
  ///
  /// In en, this message translates to:
  /// **'Minimise'**
  String get windowMinimise;

  /// No description provided for @windowMaximise.
  ///
  /// In en, this message translates to:
  /// **'Maximise'**
  String get windowMaximise;

  /// No description provided for @windowRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get windowRestore;

  /// No description provided for @windowClose.
  ///
  /// In en, this message translates to:
  /// **'Close the window'**
  String get windowClose;

  /// No description provided for @onboardingBodyWindows.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder with your PDFs, such as Documents or Downloads, and PageWick lists them all. You can add more folders later. Your files stay where they are.'**
  String get onboardingBodyWindows;

  /// No description provided for @onboardingWithoutWindows.
  ///
  /// In en, this message translates to:
  /// **'You can skip this and open PDFs one at a time.'**
  String get onboardingWithoutWindows;

  /// No description provided for @noFoldersTitle.
  ///
  /// In en, this message translates to:
  /// **'No folders yet'**
  String get noFoldersTitle;

  /// No description provided for @noFoldersBody.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder with your PDFs, such as Documents or Downloads, to see them here.'**
  String get noFoldersBody;

  /// No description provided for @foldersAdd.
  ///
  /// In en, this message translates to:
  /// **'Add a folder'**
  String get foldersAdd;

  /// No description provided for @foldersRemove.
  ///
  /// In en, this message translates to:
  /// **'Take {name} off the list'**
  String foldersRemove(String name);

  /// No description provided for @foldersRemoved.
  ///
  /// In en, this message translates to:
  /// **'{name} is off the list. Its files are still on this PC.'**
  String foldersRemoved(String name);

  /// No description provided for @allPdfsEmptyWindows.
  ///
  /// In en, this message translates to:
  /// **'No PDFs in your folders. You can add another folder in the library.'**
  String get allPdfsEmptyWindows;

  /// No description provided for @allPdfsAllOpenedWindows.
  ///
  /// In en, this message translates to:
  /// **'You\'ve opened every PDF in your folders.'**
  String get allPdfsAllOpenedWindows;

  /// No description provided for @allPdfsDeleteBodyWindows.
  ///
  /// In en, this message translates to:
  /// **'They go to the Recycle Bin. They also leave Recent and Favourites.'**
  String get allPdfsDeleteBodyWindows;

  /// No description provided for @allPdfsRecycled.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 PDF moved to the Recycle Bin} other{{count} PDFs moved to the Recycle Bin}}'**
  String allPdfsRecycled(int count);

  /// No description provided for @allPdfsRecycledSome.
  ///
  /// In en, this message translates to:
  /// **'Moved {moved} of {total} PDFs to the Recycle Bin. The others may be open in another app.'**
  String allPdfsRecycledSome(int moved, int total);

  /// No description provided for @allPdfsRecycleFailed.
  ///
  /// In en, this message translates to:
  /// **'Nothing was deleted. Another app may have the PDFs open.'**
  String get allPdfsRecycleFailed;

  /// No description provided for @errorPermissionWindows.
  ///
  /// In en, this message translates to:
  /// **'PageWick can\'t read this file. Another app may have it open, or you may not have access to its folder.'**
  String get errorPermissionWindows;

  /// No description provided for @saveFailedNoAccessWindows.
  ///
  /// In en, this message translates to:
  /// **'Not saved. Another app may have this PDF open, or its folder can\'t be changed. Close it there and try again, or use Save as copy.'**
  String get saveFailedNoAccessWindows;

  /// No description provided for @signPickNoteWindows.
  ///
  /// In en, this message translates to:
  /// **'Hold a signature to delete it. They stay in PageWick on this PC, and aren\'t in library backups.'**
  String get signPickNoteWindows;

  /// No description provided for @signKeepDetailWindows.
  ///
  /// In en, this message translates to:
  /// **'In PageWick, on this PC only.'**
  String get signKeepDetailWindows;

  /// No description provided for @linkCannotOpenWindows.
  ///
  /// In en, this message translates to:
  /// **'No app on this PC can open this link.'**
  String get linkCannotOpenWindows;

  /// No description provided for @windowSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search by name'**
  String get windowSearchHint;

  /// No description provided for @windowNoFavourites.
  ///
  /// In en, this message translates to:
  /// **'No favourites yet. Choose a PDF and click its star to add it.'**
  String get windowNoFavourites;

  /// No description provided for @windowUpTo.
  ///
  /// In en, this message translates to:
  /// **'Up to {name}'**
  String windowUpTo(String name);

  /// No description provided for @windowShowDetails.
  ///
  /// In en, this message translates to:
  /// **'Show details'**
  String get windowShowDetails;

  /// What screen readers call the panel beside the list of PDFs.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get windowDetails;

  /// No description provided for @windowDetailsEmpty.
  ///
  /// In en, this message translates to:
  /// **'Choose a PDF to see it here. Double-click one to open it.'**
  String get windowDetailsEmpty;

  /// No description provided for @windowPagesAndSize.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}, {size}'**
  String windowPagesAndSize(int count, String size);

  /// No description provided for @windowOrganise.
  ///
  /// In en, this message translates to:
  /// **'Organise'**
  String get windowOrganise;

  /// No description provided for @windowCompress.
  ///
  /// In en, this message translates to:
  /// **'Compress'**
  String get windowCompress;

  /// No description provided for @columnFolder.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get columnFolder;

  /// No description provided for @columnChanged.
  ///
  /// In en, this message translates to:
  /// **'Changed'**
  String get columnChanged;

  /// No description provided for @columnPage.
  ///
  /// In en, this message translates to:
  /// **'Page'**
  String get columnPage;

  /// No description provided for @columnPageOf.
  ///
  /// In en, this message translates to:
  /// **'{page} of {count}'**
  String columnPageOf(int page, int count);

  /// No description provided for @windowThemeNote.
  ///
  /// In en, this message translates to:
  /// **'Light, dark, or the same as Windows'**
  String get windowThemeNote;

  /// No description provided for @windowThemeSystem.
  ///
  /// In en, this message translates to:
  /// **'Same as Windows'**
  String get windowThemeSystem;

  /// No description provided for @windowAccent.
  ///
  /// In en, this message translates to:
  /// **'Accent colour'**
  String get windowAccent;

  /// No description provided for @windowAccentNote.
  ///
  /// In en, this message translates to:
  /// **'Buttons, links and what\'s chosen'**
  String get windowAccentNote;

  /// No description provided for @windowAccentSystem.
  ///
  /// In en, this message translates to:
  /// **'Windows colour'**
  String get windowAccentSystem;

  /// No description provided for @windowTwoPagesNote.
  ///
  /// In en, this message translates to:
  /// **'In a window wider than it is tall'**
  String get windowTwoPagesNote;

  /// No description provided for @windowPageColourNote.
  ///
  /// In en, this message translates to:
  /// **'The paper behind the words'**
  String get windowPageColourNote;

  /// No description provided for @windowContinue.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get windowContinue;

  /// No description provided for @windowToolSign.
  ///
  /// In en, this message translates to:
  /// **'Draw a signature and place it'**
  String get windowToolSign;

  /// No description provided for @windowToolForm.
  ///
  /// In en, this message translates to:
  /// **'Type into a PDF form'**
  String get windowToolForm;

  /// No description provided for @windowToolPhotos.
  ///
  /// In en, this message translates to:
  /// **'Photos to PDF'**
  String get windowToolPhotos;

  /// No description provided for @windowToolPhotosNote.
  ///
  /// In en, this message translates to:
  /// **'Each photo becomes a page'**
  String get windowToolPhotosNote;

  /// No description provided for @windowToolOrganise.
  ///
  /// In en, this message translates to:
  /// **'Reorder, turn or delete pages'**
  String get windowToolOrganise;

  /// No description provided for @windowToolExtract.
  ///
  /// In en, this message translates to:
  /// **'Take pages out into a new PDF'**
  String get windowToolExtract;

  /// No description provided for @windowToolCombine.
  ///
  /// In en, this message translates to:
  /// **'Join several into one'**
  String get windowToolCombine;

  /// No description provided for @windowToolCompress.
  ///
  /// In en, this message translates to:
  /// **'Make a file smaller'**
  String get windowToolCompress;

  /// No description provided for @windowToolShare.
  ///
  /// In en, this message translates to:
  /// **'Send it with another app'**
  String get windowToolShare;

  /// No description provided for @readerSidePanel.
  ///
  /// In en, this message translates to:
  /// **'Contents, bookmarks and pages'**
  String get readerSidePanel;

  /// No description provided for @readerPageField.
  ///
  /// In en, this message translates to:
  /// **'Page number'**
  String get readerPageField;

  /// After the box with the page number.
  ///
  /// In en, this message translates to:
  /// **'of {count}'**
  String readerPagesOf(int count);

  /// No description provided for @readerZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom in'**
  String get readerZoomIn;

  /// No description provided for @readerZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom out'**
  String get readerZoomOut;

  /// No description provided for @readerZoom.
  ///
  /// In en, this message translates to:
  /// **'{percent}%'**
  String readerZoom(int percent);

  /// No description provided for @readerFind.
  ///
  /// In en, this message translates to:
  /// **'Find (Ctrl+F)'**
  String get readerFind;

  /// No description provided for @readerFindTitle.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get readerFindTitle;

  /// No description provided for @readerPreviousMatch.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get readerPreviousMatch;

  /// No description provided for @readerNextMatch.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get readerNextMatch;

  /// No description provided for @readerOnePage.
  ///
  /// In en, this message translates to:
  /// **'One page at a time'**
  String get readerOnePage;

  /// No description provided for @readerMarkHint.
  ///
  /// In en, this message translates to:
  /// **'Drag across text to highlight it'**
  String get readerMarkHint;

  /// No description provided for @readerNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Click where the note goes'**
  String get readerNoteHint;

  /// No description provided for @readerDrawHint.
  ///
  /// In en, this message translates to:
  /// **'Draw with the mouse or a pen. The wheel still scrolls.'**
  String get readerDrawHint;

  /// No description provided for @readerSignHint.
  ///
  /// In en, this message translates to:
  /// **'Click where it goes'**
  String get readerSignHint;

  /// No description provided for @readerFormHint.
  ///
  /// In en, this message translates to:
  /// **'Click a field to fill it in'**
  String get readerFormHint;

  /// No description provided for @readerFormSign.
  ///
  /// In en, this message translates to:
  /// **'Click to sign'**
  String get readerFormSign;

  /// No description provided for @readerTypeHint.
  ///
  /// In en, this message translates to:
  /// **'Click where the text goes'**
  String get readerTypeHint;

  /// No description provided for @readerTickHint.
  ///
  /// In en, this message translates to:
  /// **'Click a box to tick it'**
  String get readerTickHint;

  /// No description provided for @readerNoBookmarks.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks yet. The bookmark button at the top right adds the page you\'re reading.'**
  String get readerNoBookmarks;

  /// No description provided for @readerNoAnnotations.
  ///
  /// In en, this message translates to:
  /// **'No highlights or notes yet. Select some text, or use Highlight, Note and Draw at the top.'**
  String get readerNoAnnotations;

  /// No description provided for @readerFilter.
  ///
  /// In en, this message translates to:
  /// **'Show only some'**
  String get readerFilter;

  /// No description provided for @readerAnnotationWhere.
  ///
  /// In en, this message translates to:
  /// **'{kind}, page {page}'**
  String readerAnnotationWhere(String kind, int page);

  /// No description provided for @toolSelectedOf.
  ///
  /// In en, this message translates to:
  /// **'{count} of {total} selected'**
  String toolSelectedOf(int count, int total);

  /// On Windows, over the button that saves the new PDF.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 page} other{{count} pages}}, in Documents\\PageWick'**
  String toolWherePages(int count);

  /// No description provided for @toolWhereKept.
  ///
  /// In en, this message translates to:
  /// **'In Documents\\PageWick. This PDF stays as it is.'**
  String get toolWhereKept;

  /// No description provided for @toolLess.
  ///
  /// In en, this message translates to:
  /// **'{name}, less'**
  String toolLess(String name);

  /// No description provided for @toolMore.
  ///
  /// In en, this message translates to:
  /// **'{name}, more'**
  String toolMore(String name);

  /// No description provided for @organiseChanges.
  ///
  /// In en, this message translates to:
  /// **'Changes'**
  String get organiseChanges;

  /// No description provided for @organiseHintWindows.
  ///
  /// In en, this message translates to:
  /// **'Click a page to select it. Shift+click selects every page between. Drag to change the order.'**
  String get organiseHintWindows;

  /// No description provided for @extractNote.
  ///
  /// In en, this message translates to:
  /// **'The pages you pick, in one new PDF'**
  String get extractNote;

  /// No description provided for @splitEveryNote.
  ///
  /// In en, this message translates to:
  /// **'Cut into equal parts'**
  String get splitEveryNote;

  /// No description provided for @splitRangesNote.
  ///
  /// In en, this message translates to:
  /// **'You say where each part ends'**
  String get splitRangesNote;

  /// No description provided for @extractHintWindows.
  ///
  /// In en, this message translates to:
  /// **'Click pages, or type their numbers. Shift+click selects every page between.'**
  String get extractHintWindows;

  /// No description provided for @combineMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move {name} up'**
  String combineMoveUp(String name);

  /// No description provided for @combineMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move {name} down'**
  String combineMoveDown(String name);

  /// No description provided for @cropPhotoOf.
  ///
  /// In en, this message translates to:
  /// **'Photo {number} of {total}'**
  String cropPhotoOf(int number, int total);

  /// No description provided for @cropCutOff.
  ///
  /// In en, this message translates to:
  /// **'Cut off'**
  String get cropCutOff;

  /// No description provided for @cropHintWindows.
  ///
  /// In en, this message translates to:
  /// **'Drag the corners or the edges, or drag the middle to move it.'**
  String get cropHintWindows;

  /// No description provided for @compressHowSmall.
  ///
  /// In en, this message translates to:
  /// **'How small'**
  String get compressHowSmall;

  /// No description provided for @compressCopySize.
  ///
  /// In en, this message translates to:
  /// **'Copy {size}'**
  String compressCopySize(String size);

  /// No description provided for @compressCopyWhere.
  ///
  /// In en, this message translates to:
  /// **'{size}, in Documents\\PageWick'**
  String compressCopyWhere(String size);

  /// No description provided for @signPadWindows.
  ///
  /// In en, this message translates to:
  /// **'Draw with the mouse, a pen or your finger'**
  String get signPadWindows;

  /// No description provided for @earlierVersionReplacedWhen.
  ///
  /// In en, this message translates to:
  /// **'Replaced {date}'**
  String earlierVersionReplacedWhen(String date);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
