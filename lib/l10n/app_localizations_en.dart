// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'PageWick';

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
  String get themeSystemBlack => 'System, black';

  @override
  String get themeDarkBlack => 'Dark, black';

  @override
  String get blackBackgrounds => 'Black backgrounds';

  @override
  String get blackBackgroundsNote => 'When the theme is dark';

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
  String get onboardingTitle => 'Let PageWick find your PDFs';

  @override
  String get onboardingBody =>
      'To show every PDF on your phone and open them where they are, PageWick needs \"All files access\". Your files stay on your phone.';

  @override
  String get onboardingWithout =>
      'You can skip this. PDFs you open from other apps, like Files, Gmail or WhatsApp, still work.';

  @override
  String get onboardingAllow => 'Allow access';

  @override
  String get onboardingNotNow => 'Not now';

  @override
  String get noAccessTitle => 'PageWick can\'t see your folders';

  @override
  String get noAccessBody =>
      'To browse folders, allow \"All files access\" in Android settings. You can still open PDFs from other apps.';

  @override
  String get noAccessGrant => 'Allow access';

  @override
  String get sdCard => 'SD card';

  @override
  String get phoneStorage => 'Storage';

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
  String get errorNoSpace =>
      'There isn\'t enough free space to copy this file. Free up some space and try again.';

  @override
  String get errorNotFound =>
      'This file isn\'t there any more. It may have been moved or deleted.';

  @override
  String get errorPermission =>
      'PageWick isn\'t allowed to read this file. Try sharing it again from the other app.';

  @override
  String get errorIo => 'This file couldn\'t be read.';

  @override
  String openingCopying(int percent) {
    return 'Copying into PageWick… $percent%';
  }

  @override
  String get openingCopyingUnknown => 'Copying into PageWick…';

  @override
  String get openingInProgress => 'Opening…';

  @override
  String get errorCantOpenTitle => 'Can\'t open this file';

  @override
  String get errorNotPdf => 'This file isn\'t a PDF.';

  @override
  String get errorDamaged => 'This PDF is damaged, so it can\'t be opened.';

  @override
  String get passwordTitle => 'Password needed';

  @override
  String passwordBody(String name) {
    return '\"$name\" is protected with a password.';
  }

  @override
  String get passwordLabel => 'Password';

  @override
  String get passwordWrong => 'That password isn\'t right. Try again.';

  @override
  String get passwordOpen => 'Open';

  @override
  String get cancel => 'Cancel';

  @override
  String pageIndicator(int page, int count) {
    return '$page / $count';
  }

  @override
  String get goToPageTitle => 'Go to page';

  @override
  String goToPageHint(int count) {
    return '1 to $count';
  }

  @override
  String goToPageInvalid(int count) {
    return 'Enter a page from 1 to $count.';
  }

  @override
  String get goToPageGo => 'Go';

  @override
  String get menuView => 'View';

  @override
  String get menuScroll => 'Scroll';

  @override
  String get menuOnePage => 'One page';

  @override
  String get menuFitWidth => 'Fit width';

  @override
  String get menuFitPage => 'Fit page';

  @override
  String get menuPages => 'Pages';

  @override
  String get menuShareAndSave => 'Share and save';

  @override
  String get keepScreenOnLabel => 'Keep the screen on';

  @override
  String get contentsTitle => 'Contents';

  @override
  String get contentsEmpty => 'This PDF has no table of contents';

  @override
  String contentsEmptyPages(int count) {
    return 'Look through its $count pages instead.';
  }

  @override
  String get contentsShowPages => 'Show pages';

  @override
  String get contentsFind => 'Find a section';

  @override
  String get contentsFindStop => 'Stop finding';

  @override
  String contentsFound(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sections',
      one: '1 section',
      zero: 'No sections found',
    );
    return '$_temp0';
  }

  @override
  String contentsFoundIn(String section) {
    return 'In $section';
  }

  @override
  String get contentsExpand => 'Show sections';

  @override
  String get contentsCollapse => 'Hide sections';

  @override
  String get bookmarksTitle => 'Bookmarks';

  @override
  String get bookmarksEmpty =>
      'No bookmarks yet. To bookmark a page, tap the bookmark button at the top while you read it.';

  @override
  String get bookmarkAdd => 'Bookmark this page';

  @override
  String get bookmarkRemove => 'Remove bookmark';

  @override
  String get bookmarkRemoved => 'Removed. Tap the bookmark to keep it.';

  @override
  String bookmarkPage(int page) {
    return 'Page $page';
  }

  @override
  String get openLinkTitle => 'Open in browser?';

  @override
  String openLinkBody(String url) {
    return 'This link leaves PageWick:\n$url';
  }

  @override
  String get openLinkOpen => 'Open';

  @override
  String get linkCannotOpen => 'No app on this phone can open this link.';

  @override
  String get rotateView => 'Rotate view';

  @override
  String get tabRecent => 'Recent';

  @override
  String get tabFolders => 'Folders';

  @override
  String get recentEmpty => 'PDFs you open will appear here.';

  @override
  String get recentBrowse => 'Browse folders';

  @override
  String recentProgress(int page, int count) {
    return 'Page $page of $count';
  }

  @override
  String get pagesTitle => 'Pages';

  @override
  String get moreTooltip => 'More options';

  @override
  String get documentInfo => 'Document info';

  @override
  String get sharePdf => 'Share PDF';

  @override
  String get shareFailed => 'Couldn\'t share this file.';

  @override
  String pageImageSaved(String name) {
    return 'Saved to Downloads as $name';
  }

  @override
  String get pageImageFailed => 'Couldn\'t save this page as an image.';

  @override
  String get printDocument => 'Print';

  @override
  String get twoPagesLabel => 'Two pages side by side';

  @override
  String get twoPagesSubtitle => 'While the screen is sideways';

  @override
  String get twoPagesMenu => 'Two pages side by side';

  @override
  String get printNotAllowed => 'This PDF\'s author has turned off printing.';

  @override
  String get printFailed => 'Couldn\'t start printing this file.';

  @override
  String get printStopped => 'Printing stopped: the printer didn\'t take it.';

  @override
  String get printingTitle => 'Printing';

  @override
  String printingPage(int page, int count) {
    return 'Page $page of $count';
  }

  @override
  String get infoName => 'Name';

  @override
  String get infoPages => 'Pages';

  @override
  String get infoSize => 'File size';

  @override
  String get infoModified => 'Modified';

  @override
  String get infoLocation => 'Location';

  @override
  String get infoSource => 'Opened';

  @override
  String get infoSourcePath => 'In place, from its folder';

  @override
  String get infoSourceImported => 'As a copy inside PageWick';

  @override
  String get infoPassword => 'Password protected';

  @override
  String get infoText => 'Searchable text';

  @override
  String get infoTextScanned => 'No. This looks like a scanned PDF.';

  @override
  String get yes => 'Yes';

  @override
  String get no => 'No';

  @override
  String get searchTooltip => 'Search';

  @override
  String get searchHint => 'Search in document';

  @override
  String get searchClose => 'Close search';

  @override
  String searchFound(int total) {
    return '$total found';
  }

  @override
  String searchFoundMore(int total) {
    return '$total+ found';
  }

  @override
  String get searchRunning => 'Searching…';

  @override
  String get searchNoMatches => 'No matches';

  @override
  String get searchScanned =>
      'This looks like a scanned PDF, so it has no text to search.';

  @override
  String get shareText => 'Share';

  @override
  String get markHighlight => 'Highlight';

  @override
  String get markUnderline => 'Underline';

  @override
  String get markStrikeout => 'Strikethrough';

  @override
  String get markFailed => 'Couldn\'t save that. Try again.';

  @override
  String get notePlaceHint => 'Tap where the note goes';

  @override
  String get notePlaceCancel => 'Cancel adding a note';

  @override
  String get noteTitle => 'Note';

  @override
  String get noteHint => 'Write a note';

  @override
  String get noteSave => 'Save';

  @override
  String get noteDelete => 'Delete';

  @override
  String noteLabel(String text) {
    return 'Note: $text';
  }

  @override
  String get drawStart => 'Draw';

  @override
  String get drawCancel => 'Cancel drawing';

  @override
  String get drawKeepDrawing => 'Keep drawing';

  @override
  String get drawDiscardBody =>
      'Everything you drew or erased since you picked up the pen will be undone.';

  @override
  String get drawHint => 'Draw with one finger. Scroll and zoom with two.';

  @override
  String get penTool => 'Pen';

  @override
  String get eraserTool => 'Eraser';

  @override
  String penColourLabel(String colour) {
    return 'Pen colour: $colour';
  }

  @override
  String penWidthLabel(String width) {
    return 'Line width: $width';
  }

  @override
  String get penBlack => 'Black';

  @override
  String get penBlue => 'Blue';

  @override
  String get penRed => 'Red';

  @override
  String get penGreen => 'Green';

  @override
  String get penOrange => 'Orange';

  @override
  String get penFine => 'Fine';

  @override
  String get penMedium => 'Medium';

  @override
  String get penBold => 'Bold';

  @override
  String get colourYellow => 'Yellow';

  @override
  String get colourPink => 'Pink';

  @override
  String get colourOther => 'Other colour';

  @override
  String get undo => 'Undo';

  @override
  String get redo => 'Redo';

  @override
  String get selectionDone => 'Done';

  @override
  String get annotationEdit => 'Edit annotation';

  @override
  String get annotationCancelEdit => 'Cancel changes';

  @override
  String get annotationKeepEditing => 'Keep editing';

  @override
  String get annotationDiscardBody =>
      'The colour and comment go back to how they were before you tapped it.';

  @override
  String annotationColour(String colour) {
    return 'Colour: $colour';
  }

  @override
  String get commentTitle => 'Comment';

  @override
  String get commentHint => 'Write a comment';

  @override
  String annotationDeleted(String kind) {
    return '$kind deleted';
  }

  @override
  String get annotationsTitle => 'Annotations';

  @override
  String get annotationsEmpty =>
      'No highlights or notes yet. To highlight, press and hold on text and choose Highlight. To add a note, tap the note button at the bottom.';

  @override
  String get annotationsFilterAll => 'All';

  @override
  String get annotationsFilterHighlights => 'Highlights';

  @override
  String get annotationsFilterUnderlines => 'Underlines';

  @override
  String get annotationsFilterStrikeouts => 'Strikethroughs';

  @override
  String get annotationsFilterNotes => 'Notes';

  @override
  String get annotationsFilterDrawings => 'Drawings';

  @override
  String get annotationDrawing => 'Drawing';

  @override
  String annotationQuote(String text) {
    return '“$text”';
  }

  @override
  String get annotationsExport => 'Export';

  @override
  String get annotationsSaveMarkdown => 'Save as Markdown';

  @override
  String get annotationsShareText => 'Share as text';

  @override
  String annotationsSaved(String name) {
    return 'Saved to Downloads as $name';
  }

  @override
  String get annotationsSaveFailed => 'Couldn\'t save the annotations.';

  @override
  String get annotationsShareFailed => 'Couldn\'t share the annotations.';

  @override
  String exportHeading(String name) {
    return 'Annotations: $name';
  }

  @override
  String exportedOn(String date) {
    return 'Exported from PageWick on $date.';
  }

  @override
  String exportItem(String kind, String text) {
    return '$kind: $text';
  }

  @override
  String exportFileName(String name) {
    return '$name - annotations';
  }

  @override
  String get openedJustNow => 'Just now';

  @override
  String openedMinutesAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String openedHoursAgo(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String get openedYesterday => 'Yesterday';

  @override
  String get recentRemoved => 'Removed from Recent';

  @override
  String get favouritesTitle => 'Favourites';

  @override
  String get recentlyOpenedTitle => 'Recently opened';

  @override
  String get favouriteAdd => 'Add to favourites';

  @override
  String get favouriteRemove => 'Remove from favourites';

  @override
  String get recentMissing => 'File not found';

  @override
  String get missingTitle => 'File not found';

  @override
  String missingBody(String name, String path) {
    return '\"$name\" is no longer at:\n$path\n\nIt may have been moved, renamed or deleted.';
  }

  @override
  String get missingRemove => 'Remove from Recent';

  @override
  String get missingRemoveFavourite => 'Remove from Favourites';

  @override
  String get missingRemoveBoth => 'Remove from Recent and Favourites';

  @override
  String get missingLocate => 'Locate…';

  @override
  String locateTitle(String name) {
    return 'Find \"$name\"';
  }

  @override
  String get locateWrongFile =>
      'That\'s a different file. Pick the same PDF, wherever it is now.';

  @override
  String get tabAllPdfs => 'All PDFs';

  @override
  String get allPdfsSearchHint => 'Search PDFs by name';

  @override
  String get allPdfsClearSearch => 'Clear search';

  @override
  String get allPdfsEmpty => 'No PDFs found on this phone.';

  @override
  String get allPdfsShowAll => 'All';

  @override
  String get allPdfsShowNotOpened => 'Not opened yet';

  @override
  String get allPdfsShowLabel => 'Show';

  @override
  String get allPdfsNoFavourites =>
      'No favourites yet. Tap the star next to a PDF to add it.';

  @override
  String get allPdfsAllOpened => 'You\'ve opened every PDF on this phone.';

  @override
  String get allPdfsGroupToday => 'Today';

  @override
  String get allPdfsGroupThisWeek => 'This week';

  @override
  String get allPdfsGroupThisMonth => 'This month';

  @override
  String get allPdfsGroupThisYear => 'Earlier this year';

  @override
  String get allPdfsGroupOver10Mb => 'Over 10 MB';

  @override
  String get allPdfsGroup1To10Mb => '1 to 10 MB';

  @override
  String get allPdfsGroupUnder1Mb => 'Under 1 MB';

  @override
  String get allPdfsSortByDateModified => 'Date modified';

  @override
  String get allPdfsShowAsGrid => 'Show as grid';

  @override
  String get allPdfsShowAsList => 'Show as list';

  @override
  String get allPdfsFavourite => 'Favourite';

  @override
  String get allPdfsSelectHint => 'Select';

  @override
  String get allPdfsUnselectHint => 'Unselect';

  @override
  String get allPdfsStopSelecting => 'Stop selecting';

  @override
  String allPdfsSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get allPdfsCombine => 'Combine';

  @override
  String get allPdfsShare => 'Share';

  @override
  String get allPdfsDelete => 'Delete';

  @override
  String get allPdfsCombineNeedsTwo => 'Select at least 2 PDFs to combine';

  @override
  String allPdfsTrashed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PDFs moved to the trash',
      one: '1 PDF moved to the trash',
    );
    return '$_temp0';
  }

  @override
  String allPdfsTrashedSome(int moved, int total) {
    return 'Moved $moved of $total PDFs to the trash. The others couldn\'t be moved.';
  }

  @override
  String get allPdfsTrashFailed => 'Couldn\'t move the PDFs to the trash.';

  @override
  String get allPdfsMove => 'Move';

  @override
  String moveTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Move $count PDFs to',
      one: 'Move 1 PDF to',
    );
    return '$_temp0';
  }

  @override
  String get moveAlreadyHere => 'Already here';

  @override
  String moveShowFolders(String name) {
    return 'Show folders in $name';
  }

  @override
  String moveHideFolders(String name) {
    return 'Hide folders in $name';
  }

  @override
  String allPdfsMoved(int count, String folder) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Moved $count PDFs to $folder',
      one: 'Moved 1 PDF to $folder',
    );
    return '$_temp0';
  }

  @override
  String allPdfsMovedSome(int moved, int total, String folder) {
    return 'Moved $moved of $total PDFs to $folder. The others couldn\'t be moved.';
  }

  @override
  String allPdfsMoving(int number, int count) {
    return 'Moving $number of $count…';
  }

  @override
  String get allPdfsMoveFailed => 'Couldn\'t move the PDFs.';

  @override
  String get allPdfsMoveBackFailed => 'Couldn\'t put the PDFs back.';

  @override
  String allPdfsDeleteTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Delete $count PDFs?',
      one: 'Delete 1 PDF?',
    );
    return '$_temp0';
  }

  @override
  String get allPdfsDeleteBody =>
      'They go to the phone\'s trash, and Android deletes them for good after 30 days. They also leave Recent and Favourites.';

  @override
  String allPdfsNoneInFolder(String folder) {
    return 'No PDFs in $folder.';
  }

  @override
  String allPdfsNoMatch(String query) {
    return 'No PDFs match \"$query\".';
  }

  @override
  String get sortBySize => 'Size';

  @override
  String get settingsAppearance => 'Appearance';

  @override
  String get settingsReading => 'Reading';

  @override
  String get settingsLibrary => 'Library';

  @override
  String get settingsBackup => 'Backup';

  @override
  String get settingsUpdatesAndAbout => 'Updates and about';

  @override
  String get settingsAbout => 'About PageWick';

  @override
  String get settingsNone => 'None';

  @override
  String get pdfsOpenWith => 'PDFs open with';

  @override
  String get openWithScrollFitWidth => 'Scroll, fit width';

  @override
  String get openWithScrollFitPage => 'Scroll, fit page';

  @override
  String get openWithNote =>
      'A PDF you\'ve opened before keeps its own choice of Scroll or One page.';

  @override
  String get clearRecentTitle => 'Clear the Recent list';

  @override
  String get clearRecentConfirmTitle => 'Clear the Recent list?';

  @override
  String get clearRecentConfirmBody =>
      'Documents leave the list, but each one still opens where you left off.';

  @override
  String get clearRecentConfirm => 'Clear';

  @override
  String get recentCleared => 'Recent list cleared';

  @override
  String get importedCopiesTitle => 'Imported copies';

  @override
  String importedCopiesTotal(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count files, $size',
      one: '1 file, $size',
    );
    return '$_temp0';
  }

  @override
  String get importedCopiesEmpty =>
      'No imported copies.\n\nWhen another app shares a PDF that PageWick can\'t open where it is, a copy is kept here.';

  @override
  String get importedDeleteTooltip => 'Delete';

  @override
  String importedDeleteTitle(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get importedDeleteBody =>
      'This copy and its place in Recent are removed from this phone. The original in the other app isn\'t affected.';

  @override
  String get delete => 'Delete';

  @override
  String get importedDeleted => 'Copy deleted';

  @override
  String get aboutTitle => 'About';

  @override
  String get aboutTagline =>
      'A private PDF reader. No tracking, and online only to check for updates, if you turn that on.';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get aboutSourceCode => 'Source code';

  @override
  String get aboutReportProblem => 'Report a problem';

  @override
  String get aboutPrivacy => 'Privacy';

  @override
  String get aboutLicenses => 'Open-source licences';

  @override
  String get aboutShareLogs => 'Share logs';

  @override
  String get aboutShareLogsSubtitle =>
      'See what the log contains before you send it';

  @override
  String get logsTitle => 'Logs';

  @override
  String get logsEmpty => 'The log is empty.';

  @override
  String get logsNote =>
      'File locations are shortened to the file name. Nothing is sent unless you share it.';

  @override
  String get logsShare => 'Share';

  @override
  String get backupTitle => 'Back up library';

  @override
  String get backupSubtitle =>
      'Recent, reading positions, bookmarks and annotations, as a .zip in Downloads';

  @override
  String get backupWorking => 'Backing up…';

  @override
  String backupSaved(String name) {
    return 'Saved to Downloads as $name';
  }

  @override
  String get backupFailed => 'The backup couldn\'t be saved.';

  @override
  String get restoreTitle => 'Restore from backup';

  @override
  String get restoreSubtitle =>
      'Adds the documents, bookmarks and annotations from a PageWick backup';

  @override
  String get restoreConfirmTitle => 'Restore this backup?';

  @override
  String restoreConfirmBody(String date, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count documents',
      one: '1 document',
    );
    return 'Made $date, with $_temp0.\n\nThey\'re added to your library. A document that\'s in both keeps whichever was read more recently. Bookmarks and annotations from both are kept.';
  }

  @override
  String get restoreConfirm => 'Restore';

  @override
  String get restoreWorking => 'Restoring…';

  @override
  String restoreDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Restored $count documents',
      one: 'Restored 1 document',
      zero: 'Nothing new in this backup',
    );
    return '$_temp0';
  }

  @override
  String restoreDoneWithAnnotations(int documents, int annotations) {
    String _temp0 = intl.Intl.pluralLogic(
      documents,
      locale: localeName,
      other: '$documents documents',
      one: '1 document',
    );
    String _temp1 = intl.Intl.pluralLogic(
      annotations,
      locale: localeName,
      other: '$annotations annotations',
      one: '1 annotation',
    );
    return 'Restored $_temp0 and $_temp1';
  }

  @override
  String restoreDoneAnnotations(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Restored $count annotations',
      one: 'Restored 1 annotation',
    );
    return '$_temp0';
  }

  @override
  String get backupNotBackup => 'That file isn\'t a PageWick backup.';

  @override
  String get backupTooNew =>
      'This backup was made by a newer version of PageWick. Update the app, then try again.';

  @override
  String get backupDamaged => 'This backup is damaged and couldn\'t be read.';

  @override
  String get styleLabel => 'Style';

  @override
  String get styleMaterial => 'Material';

  @override
  String get styleExpressive => 'Expressive';

  @override
  String styleWithColour(String style, String colour) {
    return '$style, $colour';
  }

  @override
  String get expressiveGreen => 'Green';

  @override
  String get expressiveOxblood => 'Oxblood';

  @override
  String get expressiveNavy => 'Navy';

  @override
  String get expressiveWalnut => 'Walnut';

  @override
  String get expressiveTeal => 'Teal';

  @override
  String get expressiveDusk => 'Dusk';

  @override
  String get expressiveBlack => 'Black';

  @override
  String get materialColourLabel => 'Colour';

  @override
  String get materialColourBrown => 'Candle-wood brown';

  @override
  String get materialColourSlate => 'Slate blue';

  @override
  String get materialColourTeal => 'Sea teal';

  @override
  String get materialColourMist => 'Mist blue';

  @override
  String get materialColourSage => 'Sage';

  @override
  String get materialColourDusk => 'Dusk lavender';

  @override
  String get materialSchemeLabel => 'Scheme';

  @override
  String get materialSchemeTonalSpot => 'Tonal spot';

  @override
  String get materialSchemeTonalSpotNote =>
      'Calm, mostly the colour\'s own hue';

  @override
  String get materialSchemeNeutral => 'Neutral';

  @override
  String get materialSchemeNeutralNote =>
      'Nearly grey, with a hint of the colour';

  @override
  String get materialSchemeVibrant => 'Vibrant';

  @override
  String get materialSchemeVibrantNote => 'Fuller colour everywhere';

  @override
  String get materialSchemeExpressive => 'Playful';

  @override
  String get materialSchemeExpressiveNote =>
      'Shifts the hues for livelier contrasts';

  @override
  String get materialSchemeFidelity => 'Fidelity';

  @override
  String get materialSchemeFidelityNote =>
      'Stays as close to the colour as it can';

  @override
  String get materialSchemeMonochrome => 'Monochrome';

  @override
  String get materialSchemeMonochromeNote => 'Greys only, whatever the colour';

  @override
  String get pageColourTitle => 'Page colour';

  @override
  String get pageColourNormal => 'Normal';

  @override
  String get pageColourSepia => 'Sepia';

  @override
  String get pageColourNight => 'Night';

  @override
  String get pageColourBlack => 'Black';

  @override
  String get railLabel => 'Scroll to a page';

  @override
  String pageOfCount(int page, int count) {
    return 'Page $page of $count';
  }

  @override
  String get updatesAutoLabel => 'Check automatically';

  @override
  String get updatesAutoSubtitle =>
      'Asks GitHub once a day. Nothing else is sent.';

  @override
  String get updatesCheckNow => 'Check for updates';

  @override
  String updatesInstalled(String version) {
    return 'You have version $version';
  }

  @override
  String get updatesChecking => 'Checking…';

  @override
  String updatesLatest(String version) {
    return 'Version $version is the latest';
  }

  @override
  String updatesCheckedToday(String time) {
    return 'Last checked today at $time';
  }

  @override
  String updatesCheckedYesterday(String time) {
    return 'Last checked yesterday at $time';
  }

  @override
  String updatesCheckedOn(String date) {
    return 'Last checked on $date';
  }

  @override
  String updatesWhatsNewTitle(String version) {
    return 'What\'s new in $version';
  }

  @override
  String updatesAvailableShort(String version) {
    return 'Version $version is available';
  }

  @override
  String get updatesCheckFailed =>
      'Couldn\'t reach GitHub. Check your connection and try again.';

  @override
  String get updatePromptTitle => 'Check for updates?';

  @override
  String get updatePromptBody =>
      'PageWick can ask GitHub once a day whether a newer version is out, and tell you when there is one. Only that question is sent: nothing about you or your documents.';

  @override
  String get updatePromptLater => 'You can change this later in Settings.';

  @override
  String get updatePromptNo => 'No thanks';

  @override
  String get updatePromptYes => 'Turn on';

  @override
  String updateBanner(String version) {
    return 'PageWick $version is available.';
  }

  @override
  String get updateBannerLater => 'Later';

  @override
  String get updateBannerShow => 'See update';

  @override
  String updateSheetTitle(String version) {
    return 'PageWick $version';
  }

  @override
  String get updateWhatsNew => 'What\'s new';

  @override
  String get updateDownloadInstall => 'Download and install';

  @override
  String get updateInstalling => 'Waiting for Android…';

  @override
  String get updatePermissionBody =>
      'To install updates, Android needs your permission for PageWick to install apps. You only need to allow it once.';

  @override
  String get updatePermissionAllow => 'Allow';

  @override
  String get updateOpenReleasePage => 'Open the release page';

  @override
  String get updateFailedDownload =>
      'The download stopped. Check your connection and try again.';

  @override
  String get updateFailedCorrupt =>
      'The download didn\'t match the published file, so it wasn\'t installed. Try again.';

  @override
  String get updateFailedConflict =>
      'This copy of PageWick wasn\'t installed from the official releases, so it can\'t be updated here. Download the new version from the release page instead.';

  @override
  String get updateFailedStorage =>
      'There isn\'t enough free space to install the update.';

  @override
  String get updateFailedInstall => 'The update couldn\'t be installed.';

  @override
  String updateDownloading(int percent) {
    return 'Downloading… $percent%';
  }

  @override
  String get updateVerifying => 'Checking the download…';

  @override
  String updateSize(String size) {
    return 'Download size: $size';
  }

  @override
  String get newPdfTooltip => 'New PDF';

  @override
  String get newPdfTitle => 'New PDF';

  @override
  String get newPdfPageSize => 'Page size';

  @override
  String get newPdfQuality => 'Picture quality';

  @override
  String get pageSizeA4 => 'A4';

  @override
  String get pageSizeLetter => 'Letter';

  @override
  String get pageSizeFit => 'Fit photo';

  @override
  String get qualitySmaller => 'Smaller';

  @override
  String get qualityStandard => 'Standard';

  @override
  String get qualityBest => 'Best';

  @override
  String newPdfPageCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0';
  }

  @override
  String newPdfProgress(int done, int total) {
    return 'Creating PDF, $done of $total pages';
  }

  @override
  String newPdfPhotoUnreadable(int number) {
    return 'Photo $number couldn\'t be read. Remove it and try again.';
  }

  @override
  String get newPdfFailed => 'Couldn\'t create the PDF.';

  @override
  String get newPdfPickFailed =>
      'Couldn\'t get the photos. Try choosing them again.';

  @override
  String get newPdfAddPhotos => 'Add photos';

  @override
  String get newPdfEmpty => 'No photos left. Add some to make a PDF.';

  @override
  String get newPdfRotate => 'Rotate';

  @override
  String get newPdfRemove => 'Remove';

  @override
  String get newPdfDiscardTitle => 'Discard these photos?';

  @override
  String get newPdfDiscardBody => 'The PDF hasn\'t been created yet.';

  @override
  String get newPdfDiscard => 'Discard';

  @override
  String get newPdfCrop => 'Crop';

  @override
  String get cropTitle => 'Crop photo';

  @override
  String get cropReset => 'Reset';

  @override
  String get cropUnreadable => 'This photo couldn\'t be read.';

  @override
  String get cropTopEdge => 'Top edge';

  @override
  String get cropRightEdge => 'Right edge';

  @override
  String get cropBottomEdge => 'Bottom edge';

  @override
  String get cropLeftEdge => 'Left edge';

  @override
  String cropEdgeValue(int percent) {
    return '$percent% cut off';
  }

  @override
  String get newPdfScan => 'Scan with camera';

  @override
  String get newPdfChoosePhotos => 'Choose photos';

  @override
  String get newPdfScanFailed =>
      'The scanner couldn\'t start. It needs Google Play services, and the first time, a moment to download.';

  @override
  String get organiseMenu => 'Organise pages';

  @override
  String get organiseTitle => 'Organise pages';

  @override
  String get organiseHint =>
      'Tap pages to select them. Hold one to drag it, with any others you selected.';

  @override
  String get organiseDuplicate => 'Duplicate';

  @override
  String get organiseDelete => 'Delete';

  @override
  String get organiseSave => 'Save';

  @override
  String get organiseSaveCopy => 'Save as copy';

  @override
  String get organiseSaving => 'Saving…';

  @override
  String get organiseCopySuffix => 'edited';

  @override
  String get organiseDiscardTitle => 'Discard changes?';

  @override
  String get organiseDiscardBody => 'The pages haven\'t been saved.';

  @override
  String get organiseCantOpen => 'Couldn\'t open the pages to organise.';

  @override
  String get organiseSaved => 'Pages saved';

  @override
  String organiseCopySaved(String name) {
    return 'Saved as “$name” in Documents/PageWick';
  }

  @override
  String get organiseOpenCopy => 'Open';

  @override
  String get saveFailed => 'Couldn\'t save the changes. The file is as it was.';

  @override
  String get saveFailedNoAccess =>
      'PageWick can\'t change files in this folder. Use Save as copy instead.';

  @override
  String get saveFailedNoSpace =>
      'There isn\'t enough free space to save. Free up some space and try again.';

  @override
  String get saveFailedChanged =>
      'Not saved: this PDF was changed after you opened it. Close it and open it again.';

  @override
  String get extractTitle => 'Extract or split';

  @override
  String get extractModeExtract => 'Extract pages';

  @override
  String get extractPagesLabel => 'Pages';

  @override
  String get pageRangesExample => 'For example 1-3, 7, 10-12';

  @override
  String get pageRangesNotUnderstood =>
      'Type page numbers or ranges, separated by commas: 1-3, 7';

  @override
  String pageRangesOutOfRange(int count) {
    return 'Pages go from 1 to $count.';
  }

  @override
  String get splitEveryN => 'Every few pages';

  @override
  String get splitByRanges => 'By ranges';

  @override
  String get splitSizeLabel => 'Pages in each PDF';

  @override
  String get splitSizeInvalid => 'Type a whole number, 1 or more.';

  @override
  String get splitRangesLabel => 'Ranges, one PDF each';

  @override
  String get splitRangesExample => 'For example 1-10, 11-30, 31-120';

  @override
  String extractProgress(int done, int total) {
    return 'Saved $done of $total';
  }

  @override
  String get extractFailed => 'Couldn\'t save the pages.';

  @override
  String extractSavedBefore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PDFs were saved before that.',
      one: '1 PDF was saved before that.',
    );
    return '$_temp0';
  }

  @override
  String extractSavedMany(int count) {
    return 'Saved $count PDFs in Documents/PageWick';
  }

  @override
  String get newPdfCombine => 'Combine PDFs';

  @override
  String get combineTitle => 'Combine PDFs';

  @override
  String get combineEmpty =>
      'Add the PDFs to combine. Their pages go into one new PDF, in the order listed.';

  @override
  String combineSummary(int files, int pages) {
    String _temp0 = intl.Intl.pluralLogic(
      files,
      locale: localeName,
      other: '$files PDFs',
      one: '1 PDF',
    );
    String _temp1 = intl.Intl.pluralLogic(
      pages,
      locale: localeName,
      other: '$pages pages',
      one: '1 page',
    );
    return '$_temp0, $_temp1';
  }

  @override
  String get combineNoPassword => 'The combined PDF won\'t have a password.';

  @override
  String get combineDragHandle => 'Drag to reorder';

  @override
  String combineRemove(String name) {
    return 'Remove $name';
  }

  @override
  String get combineAction => 'Combine';

  @override
  String get combineSaving => 'Combining…';

  @override
  String get combineAddFailed => 'Couldn\'t open that PDF.';

  @override
  String get combineFailed => 'Couldn\'t combine the PDFs.';

  @override
  String get combineDiscardTitle => 'Discard this list?';

  @override
  String get combineDiscardBody => 'The PDFs haven\'t been combined yet.';

  @override
  String get earlierVersionsTitle => 'Earlier versions';

  @override
  String get earlierVersionsMenu => 'Earlier versions';

  @override
  String get earlierVersionsSettings => 'Earlier versions of PDFs';

  @override
  String get earlierVersionsEmpty =>
      'No earlier versions.\n\nWhen PageWick saves changes over a PDF, it keeps the version it replaced here, so you can put it back.';

  @override
  String earlierVersionsTotal(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count earlier versions, $size',
      one: '1 earlier version, $size',
    );
    return '$_temp0';
  }

  @override
  String get earlierVersionsLimit =>
      'PageWick keeps the 20 newest, up to 512 MB in all. The oldest go first.';

  @override
  String earlierVersionReplaced(String date, String size) {
    return 'Replaced $date, $size';
  }

  @override
  String get earlierVersionInternalStorage => 'Internal storage';

  @override
  String get earlierVersionRestore => 'Restore this version';

  @override
  String get earlierVersionSaveCopy => 'Save as copy';

  @override
  String get earlierVersionDelete => 'Delete this version';

  @override
  String get earlierVersionRestoreTitle => 'Restore this version?';

  @override
  String earlierVersionRestoreBody(String name, String date) {
    return '“$name” goes back to how it was before $date, with the bookmarks and annotations it had then. The version it has now is kept here, so you can switch back.';
  }

  @override
  String get earlierVersionRestoreAction => 'Restore';

  @override
  String earlierVersionRestored(String name) {
    return 'Restored the earlier version of “$name”';
  }

  @override
  String get earlierVersionRestoreFailed =>
      'Couldn\'t restore this version. The file is as it was.';

  @override
  String get earlierVersionCopyFailed => 'Couldn\'t save the copy.';

  @override
  String get earlierVersionDeleteTitle => 'Delete this version?';

  @override
  String get earlierVersionDeleteBody => 'It can\'t be brought back.';

  @override
  String get earlierVersionDeleted => 'Version deleted';

  @override
  String get earlierVersionDeleteFailed =>
      'Couldn\'t delete this version. It\'s still here.';

  @override
  String get earlierVersionsDeleteAll => 'Delete all';

  @override
  String get earlierVersionsDeleteAllTitle => 'Delete all earlier versions?';

  @override
  String earlierVersionsDeleteAllBody(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'This deletes $count versions and frees $size. They can\'t be brought back.',
      one: 'This deletes 1 version and frees $size. It can\'t be brought back.',
    );
    return '$_temp0';
  }

  @override
  String get earlierVersionsDeletedAll => 'Earlier versions deleted';

  @override
  String get earlierVersionsDeleteAllFailed =>
      'Some versions couldn\'t be deleted.';

  @override
  String get annotatedCopyMenu => 'Save a copy with annotations';

  @override
  String get annotatedCopySaving => 'Saving a copy with annotations…';

  @override
  String get annotatedCopyNotAllowed =>
      'The author of this PDF doesn\'t allow annotations to be added to it. You can still save them as Markdown from the Annotations list.';

  @override
  String get annotatedCopyFailed => 'Couldn\'t save the copy with annotations.';

  @override
  String get ocrMenu => 'Recognise text';

  @override
  String get ocrPreparing => 'Getting ready to recognise text…';

  @override
  String ocrProgress(int done, int total) {
    return 'Recognising text: page $done of $total';
  }

  @override
  String get ocrProgressLabel => 'Recognising text';

  @override
  String ocrDoneAll(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Text recognised on $count pages.',
      one: 'Text recognised on 1 page.',
    );
    return '$_temp0';
  }

  @override
  String ocrDoneSome(int withText, int read) {
    return 'Text recognised on $withText of $read pages.';
  }

  @override
  String ocrDoneNone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No text found on these $count pages.',
      one: 'No text found on this page.',
    );
    return '$_temp0';
  }

  @override
  String ocrFailedPages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages couldn\'t be read.',
      one: '1 page couldn\'t be read.',
    );
    return '$_temp0';
  }

  @override
  String ocrCancelled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Stopped after $count pages. Recognise text again to carry on.',
      one: 'Stopped after 1 page. Recognise text again to carry on.',
      zero: 'Stopped.',
    );
    return '$_temp0';
  }

  @override
  String get ocrGaveUp =>
      'Text recognition stopped: the pages couldn\'t be read.';

  @override
  String get ocrNothingToDo => 'Every page has text already.';

  @override
  String ocrOthersBlank(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The others look blank.',
      one: 'The other looks blank.',
    );
    return '$_temp0';
  }

  @override
  String get searchRecognise => 'No text yet';

  @override
  String get searchWaitForText =>
      'Search works once the first page is recognised.';

  @override
  String get searchableCopySaving => 'Saving a searchable copy…';

  @override
  String get searchableCopyNotAllowed =>
      'The author of this PDF doesn\'t allow changes to it, so a searchable copy can\'t be made. You can still search the text here.';

  @override
  String get searchableCopyFailed => 'Couldn\'t save the searchable copy.';

  @override
  String get tabHome => 'Home';

  @override
  String get homeSeeAll => 'See all';

  @override
  String get homeSeeAllRecent => 'See all recent PDFs';

  @override
  String get homeSeeAllFavourites => 'See all favourites';

  @override
  String get homeTools => 'Tools';

  @override
  String get homeContinueReading => 'Continue reading';

  @override
  String homeContinueLabel(String name, int page, int count) {
    return 'Continue reading $name, page $page of $count';
  }

  @override
  String get toolExtract => 'Extract or split';

  @override
  String get pickPdfTitle => 'Choose a PDF.';

  @override
  String get pickScannedTitle =>
      'Choose a scanned PDF. Only PDFs with pages that have no text of their own are listed.';

  @override
  String get pickNoScanned =>
      'No scanned PDFs yet. Recognise text reads PDFs made from photos or scans.';

  @override
  String foldersPdfCount(int count, String date) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PDFs, newest $date',
      one: '1 PDF, newest $date',
    );
    return '$_temp0';
  }

  @override
  String get foldersNoPdfs => 'No PDFs';

  @override
  String get foldersLoosePdfs => 'PDFs';

  @override
  String foldersPdfCountIn(int count, String date, String parent) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PDFs, newest $date, in $parent',
      one: '1 PDF, newest $date, in $parent',
    );
    return '$_temp0';
  }

  @override
  String foldersPin(String name) {
    return 'Pin $name';
  }

  @override
  String foldersUnpin(String name) {
    return 'Unpin $name';
  }

  @override
  String get foldersPinned => 'Pinned';

  @override
  String get foldersAll => 'All folders';

  @override
  String get folderSubfolders => 'Folders';

  @override
  String get folderPathLabel => 'Where you are';

  @override
  String get folderChooseStorage => 'Choose storage';

  @override
  String get nameTitle => 'Name the new PDF';

  @override
  String get nameLabel => 'Name';

  @override
  String get nameChange => 'Change the name';

  @override
  String get savedWhere => 'Saved in Documents/PageWick';

  @override
  String pagesWhere(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0, in Documents/PageWick';
  }

  @override
  String movePagesTitle(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Move $count pages',
      one: 'Move 1 page',
    );
    return '$_temp0';
  }

  @override
  String get moveToStart => 'To the start';

  @override
  String get moveToEnd => 'To the end';

  @override
  String get moveAfterPage => 'After page';

  @override
  String get toolsSelectAll => 'Select all';

  @override
  String get toolsNeedsPage => 'A PDF needs at least one page.';

  @override
  String get organiseNoChanges => 'No changes yet';

  @override
  String organiseDeletedCount(int count) {
    return '$count deleted';
  }

  @override
  String organiseRotatedCount(int count) {
    return '$count rotated';
  }

  @override
  String organiseMovedCount(int count) {
    return '$count moved';
  }

  @override
  String organiseDuplicatedCount(int count) {
    return '$count duplicated';
  }

  @override
  String organiseWas(int page) {
    return 'was $page';
  }

  @override
  String organiseWasLabel(int page) {
    return 'was page $page';
  }

  @override
  String get organiseCopy => 'copy';

  @override
  String extractSubtitle(String name, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$name, $_temp0';
  }

  @override
  String get extractTapHint =>
      'Tap pages, or type their numbers. Hold a page to take every page up to it.';

  @override
  String get splitRangesHint => 'Each range becomes its own PDF.';

  @override
  String splitNewPdfs(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new PDFs',
      one: '1 new PDF',
    );
    return '$_temp0';
  }

  @override
  String get splitWhere => 'In Documents/PageWick';

  @override
  String splitPart(String pages) {
    return 'Pages $pages';
  }

  @override
  String splitPartOne(String page) {
    return 'Page $page';
  }

  @override
  String get splitFewer => 'Fewer pages';

  @override
  String get splitMore => 'More pages';

  @override
  String get splitPartSaved => 'Saved';

  @override
  String get combineSubtitleEmpty => 'Several PDFs into one';

  @override
  String get combineOrderHint => 'Drag a PDF to change the order.';

  @override
  String combineBecomes(int count, int first, int last) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Become pages $first to $last',
      one: 'Becomes page $first',
    );
    return '$_temp0';
  }

  @override
  String get combineAddPdfs => 'Add PDFs';

  @override
  String get combineLocked => 'Has a password';

  @override
  String combineAddCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Add $count PDFs',
      one: 'Add 1 PDF',
    );
    return '$_temp0';
  }

  @override
  String get combineAddNone => 'Add';

  @override
  String get combineBrowse => 'Browse folders';

  @override
  String newPdfPhotoCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
    );
    return '$_temp0';
  }

  @override
  String get newPdfTapHint => 'Tap photos to select them. Hold one to drag it.';

  @override
  String get newPdfOptions => 'Pages';

  @override
  String newPdfOptionsPaper(String size, String quality) {
    return '$size pages, $quality quality';
  }

  @override
  String newPdfOptionsFit(String quality) {
    return 'Pages fit each photo, $quality quality';
  }

  @override
  String get pageSizeA4Note => '210 x 297 mm';

  @override
  String get pageSizeLetterNote => '8.5 x 11 inches';

  @override
  String get pageSizeFitNote => 'Each page is the shape of its photo';

  @override
  String get qualitySmallerNote => 'A smaller file, for sending';

  @override
  String get qualityStandardNote => 'Clear on screen and in print';

  @override
  String get qualityBestNote => 'Full detail, a larger file';

  @override
  String get newPdfCropOne => 'Crop works on one photo at a time.';

  @override
  String newPdfPagesRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages removed',
      one: 'Page removed',
    );
    return '$_temp0';
  }

  @override
  String get newPdfScanMoreShort => 'Scan more';

  @override
  String get signMenu => 'Sign';

  @override
  String get signStop => 'Stop signing';

  @override
  String get signPickTitle => 'What do you want to add?';

  @override
  String get signSignature => 'Signature';

  @override
  String get signInitials => 'Initials';

  @override
  String get signDate => 'Date';

  @override
  String get signToday => 'Today\'s date';

  @override
  String get signDrawAnother => 'Draw another';

  @override
  String get signDrawNew => 'Draw a signature';

  @override
  String get signPickNote =>
      'Hold a signature to delete it. They stay in PageWick on this phone, and aren\'t in library backups.';

  @override
  String get signDrawSignature => 'Draw your signature';

  @override
  String get signDrawInitials => 'Draw your initials';

  @override
  String get signPad => 'Drawing area';

  @override
  String get signPadSignature => 'Sign here with your finger';

  @override
  String get signPadInitials => 'Write your initials here';

  @override
  String get signInkBlack => 'Black ink';

  @override
  String get signInkBlue => 'Blue ink';

  @override
  String get signPenFine => 'Fine pen';

  @override
  String get signPenMedium => 'Medium pen';

  @override
  String get signPenBold => 'Bold pen';

  @override
  String get signClear => 'Clear';

  @override
  String get signTurnPhone => 'Turn the phone sideways for more room.';

  @override
  String get signKeep => 'Keep it for next time';

  @override
  String get signKeepDetail => 'In PageWick, on this phone only.';

  @override
  String get signKeepShort => 'Keep';

  @override
  String get signUse => 'Use it';

  @override
  String get signDiscardDrawing => 'Discard this drawing?';

  @override
  String get signTapTitle => 'Tap where it goes';

  @override
  String signAdded(int count) {
    return '$count added';
  }

  @override
  String get signSave => 'Save';

  @override
  String get signSaving => 'Saving the signed copy…';

  @override
  String get signSavedTitle => 'Signed copy saved';

  @override
  String get signSavedWhere =>
      'In Documents/PageWick. The original is unchanged.';

  @override
  String get signFailed => 'Couldn\'t save the signed copy.';

  @override
  String get signKeepFailed =>
      'Couldn\'t keep this signature for next time. You can still use it now.';

  @override
  String get signRemove => 'Remove';

  @override
  String signItemLabel(String what, int page) {
    return '$what on page $page';
  }

  @override
  String get signMoveUp => 'Move up';

  @override
  String get signMoveDown => 'Move down';

  @override
  String get signMoveLeft => 'Move left';

  @override
  String get signMoveRight => 'Move right';

  @override
  String get signLarger => 'Larger';

  @override
  String get signSmaller => 'Smaller';

  @override
  String get signForbiddenTitle => 'This PDF can\'t be signed';

  @override
  String get signForbiddenBody =>
      'Its author has turned off changes, so PageWick can\'t add a signature to it.';

  @override
  String get signCertificateTitle => 'Already signed digitally';

  @override
  String get signCertificateBody =>
      'This PDF has a certificate signature. Adding yours makes a copy where that one no longer counts. The original keeps it.';

  @override
  String get signCertificateGo => 'Sign a copy';

  @override
  String get signLeaveTitle => 'Stop without saving?';

  @override
  String get signLeaveBody =>
      'What you added to the pages isn\'t in a PDF yet.';

  @override
  String get signLeaveStop => 'Stop';

  @override
  String get signDeleteTitle => 'Delete this signature?';

  @override
  String get signDeleteBody => 'PDFs you\'ve already signed with it keep it.';

  @override
  String get dialogOk => 'OK';

  @override
  String get formMenu => 'Fill in form';

  @override
  String get formCardTitle => 'This PDF is a form';

  @override
  String get formCardBody => 'Fill it in here, then save a copy.';

  @override
  String get formCardFillIn => 'Fill in';

  @override
  String get formCardNotNow => 'Not now';

  @override
  String get formStop => 'Stop filling in';

  @override
  String formFilledCount(int filled, int total) {
    return '$filled of $total filled';
  }

  @override
  String formTickedCount(int count) {
    return '$count ticked';
  }

  @override
  String formFieldLength(int length, int most) {
    return '$length of $most characters';
  }

  @override
  String get formCertificateBody =>
      'This PDF has a certificate signature. Filling it in makes a copy where that one no longer counts. The original keeps it.';

  @override
  String get formCertificateGo => 'Fill in a copy';

  @override
  String get formTapField => 'Tap a field to fill it in';

  @override
  String get formSave => 'Save';

  @override
  String get formSaving => 'Saving the filled-in copy…';

  @override
  String formFieldPlace(int number, int total) {
    return '$number of $total';
  }

  @override
  String get formPreviousField => 'Previous field';

  @override
  String get formNextField => 'Next field';

  @override
  String get formDone => 'Done';

  @override
  String get formSignTitle => 'Sign here';

  @override
  String get formSignNote =>
      'Your saved signatures from Sign. It goes into the signature box, sized to fit.';

  @override
  String get formSignRemove => 'Take the signature out';

  @override
  String get formTapToSign => 'Tap to sign';

  @override
  String get formSavedTitle => 'Filled-in copy saved';

  @override
  String get formSavedEditable =>
      'Its fields can still be changed, here or in other apps.';

  @override
  String get formFailed => 'Couldn\'t save the filled-in copy.';

  @override
  String get formReading => 'Reading the form…';

  @override
  String get formXfaTitle => 'This form can\'t be filled in here';

  @override
  String get formXfaBody =>
      'It was made for Adobe\'s own form engine, which only Adobe\'s apps run. You can still type onto the page, as on paper.';

  @override
  String get formTypeOnPage => 'Type on the page';

  @override
  String get formLockedTitle => 'This form can\'t be filled in';

  @override
  String get formLockedBody =>
      'Its author has turned off filling in, so PageWick can\'t change it.';

  @override
  String get formChangesOffTitle => 'This PDF can\'t be filled in';

  @override
  String get formChangesOffBody =>
      'Its author has turned off changes, so PageWick can\'t add anything to it.';

  @override
  String get formDiscardTitle => 'Discard what you filled in?';

  @override
  String get formDiscardBody => 'Nothing has been saved yet.';

  @override
  String get formKeepFilling => 'Keep filling in';

  @override
  String get formDiscard => 'Discard';

  @override
  String formFieldText(String label) {
    return '$label, text field';
  }

  @override
  String formFieldList(String label) {
    return '$label, list';
  }

  @override
  String formFieldTick(String label) {
    return '$label, tick box';
  }

  @override
  String formFieldRound(String label, String choice) {
    return '$label: $choice';
  }

  @override
  String formFieldSignature(String label) {
    return '$label, signature box';
  }

  @override
  String get formFieldRequired => 'required';

  @override
  String get formFieldEmpty => 'empty';

  @override
  String get formFieldSigned => 'signed';

  @override
  String get formFlatTools => 'What a tap adds';

  @override
  String get formFlatText => 'Text';

  @override
  String get formFlatTick => 'Tick';

  @override
  String get formFlatTapText => 'Tap where the text goes';

  @override
  String get formFlatTapTick => 'Tap a box to tick it';

  @override
  String get formTextOnPage => 'Text on the page';

  @override
  String get formTypeHere => 'Type here';

  @override
  String get formSmaller => 'Smaller text';

  @override
  String get formLarger => 'Larger text';

  @override
  String formTextSize(int size) {
    return '$size pt';
  }

  @override
  String get libraryTabsLabel => 'Library';

  @override
  String get newPdfClose => 'Close the New PDF menu';

  @override
  String get newPdfScanDetail => 'Finds the page edges for you';

  @override
  String get newPdfPhotosDetail => 'Each photo becomes a page';

  @override
  String get newPdfCombineDetail => 'Several files into one';

  @override
  String allPdfsSearchCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Search $count PDFs by name',
      one: 'Search 1 PDF by name',
    );
    return '$_temp0';
  }

  @override
  String get homeNoOtherRecent => 'Other PDFs you open will appear here.';

  @override
  String selectionSize(String size) {
    return '$size in all';
  }

  @override
  String get selectionToolsLabel => 'Selected PDFs';

  @override
  String pdfCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PDFs',
      one: '1 PDF',
    );
    return '$_temp0';
  }

  @override
  String get readerToolsLabel => 'Reading';

  @override
  String get drawToolsLabel => 'Drawing tools';

  @override
  String get textToolsLabel => 'Selected text';

  @override
  String get matchesLabel => 'Matches';

  @override
  String get dockColour => 'Colour';

  @override
  String get dockStrike => 'Strike';

  @override
  String get dockMore => 'More';

  @override
  String get dockPrevious => 'Previous';

  @override
  String get dockNext => 'Next';

  @override
  String searchPosition(int current, int total) {
    return '$current of $total';
  }

  @override
  String searchPositionMore(int current, int total) {
    return '$current of $total+';
  }

  @override
  String searchOnPage(int page) {
    return 'on page $page';
  }

  @override
  String drawOnPage(int page) {
    return 'Draw on page $page';
  }

  @override
  String contentsHere(int left) {
    String _temp0 = intl.Intl.pluralLogic(
      left,
      locale: localeName,
      other: 'You\'re on this page, $left pages left',
      one: 'You\'re on this page, 1 page left',
      zero: 'You\'re on this page',
    );
    return '$_temp0';
  }

  @override
  String contentsHereLater(int left, int page) {
    String _temp0 = intl.Intl.pluralLogic(
      left,
      locale: localeName,
      other: 'You\'re on page $page, $left pages left',
      one: 'You\'re on page $page, 1 page left',
      zero: 'You\'re on page $page, the last one',
    );
    return '$_temp0';
  }

  @override
  String get menuPageImage => 'Page as image';

  @override
  String get menuAnnotatedCopy => 'Copy with annotations';

  @override
  String get menuSearchableCopy => 'Searchable copy';

  @override
  String get pageToolsLabel => 'Selected pages';

  @override
  String get pageToolsSelectFirst => 'Select a page first.';

  @override
  String get organiseSaveDetail =>
      'Over this PDF. The one before is kept in Earlier versions.';

  @override
  String get newPdfCreateShort => 'Create';

  @override
  String extractCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Extract $count pages',
      one: 'Extract 1 page',
      zero: 'Extract',
    );
    return '$_temp0';
  }

  @override
  String splitInto(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Split into $count',
      zero: 'Split',
    );
    return '$_temp0';
  }

  @override
  String splitInEach(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'pages in each',
      one: 'page in each',
    );
    return '$_temp0';
  }

  @override
  String get compressMenu => 'Compress PDF';

  @override
  String get compressChecking => 'Checking how small it can get…';

  @override
  String get compressCompare => 'Compare the page now and smaller';

  @override
  String compressNow(String size) {
    return 'Now $size';
  }

  @override
  String compressAbout(String size) {
    return 'About $size';
  }

  @override
  String get compressSharp => 'Sharp';

  @override
  String get compressSharpNote => 'Good for printing';

  @override
  String get compressBalanced => 'Balanced';

  @override
  String get compressBalancedNote => 'Clear on any screen';

  @override
  String get compressSmall => 'Small';

  @override
  String get compressSmallNote => 'Smallest that reads well';

  @override
  String get compressHardlySmaller => 'Hardly smaller than now';

  @override
  String get compressLimit => 'Fit a size limit';

  @override
  String get compressLimitNote => 'When a website or email has one';

  @override
  String compressLimitUnder(String limit) {
    return 'Under $limit';
  }

  @override
  String get compressLimitTitle => 'Keep it under';

  @override
  String get compressLimitOther => 'Other…';

  @override
  String compressLimitBlurred(String limit) {
    return 'Under $limit, the pages would be too blurred to read.';
  }

  @override
  String get compressLimitChoose => 'Choose a size';

  @override
  String compressLimitKeep(String limit) {
    return 'Keep it under $limit';
  }

  @override
  String get compressLimitLabel => 'Size in MB';

  @override
  String get compressLimitNotNumber => 'Type a number, like 1.5.';

  @override
  String compressLimitTooSmall(String limit) {
    return 'The pages would be too blurred to read. The least is about $limit.';
  }

  @override
  String get compressLimitTooLarge => 'The PDF is already smaller than that.';

  @override
  String get compressKeeps => 'Saves a copy. The original stays as it is.';

  @override
  String get compressNoPassword => 'The copy won\'t ask for a password.';

  @override
  String get compressSave => 'Save smaller copy';

  @override
  String get compressSaving => 'Making it smaller…';

  @override
  String compressProgress(int done, int total) {
    return 'Image $done of $total';
  }

  @override
  String compressStillTooLarge(String limit) {
    return 'Couldn\'t get it under $limit and still easy to read. Try a larger size.';
  }

  @override
  String get compressFailed => 'Couldn\'t save the smaller copy.';

  @override
  String get compressSavedTitle => 'Smaller copy saved';

  @override
  String compressSavedSubtitle(String before, int percent) {
    return 'It was $before. The copy is $percent% smaller.';
  }

  @override
  String get compressOpen => 'Open';

  @override
  String get compressShare => 'Share copy';

  @override
  String get compressNoneTitle => 'This PDF is already small';

  @override
  String get compressNoneBody =>
      'It has no scans or photos that could be made much smaller.';

  @override
  String get compressNoneExtract =>
      'If you need to send less, take out just the pages you want.';

  @override
  String get compressExtract => 'Extract pages';

  @override
  String get compressForbiddenTitle => 'This PDF can\'t be compressed';

  @override
  String get compressForbiddenBody =>
      'Its author has limited what may be done with it, and a copy wouldn\'t keep those limits.';

  @override
  String get compressFailedTitle => 'Couldn\'t read this PDF';

  @override
  String get compressFailedBody =>
      'Something in it stopped PageWick from finding its images. The PDF hasn\'t been changed.';

  @override
  String get compressCertificateBody =>
      'This PDF has a certificate signature, which won\'t count in the smaller copy. The original keeps it.';

  @override
  String get compressCertificateGo => 'Compress anyway';

  @override
  String get chooseFolder => 'Choose a folder';

  @override
  String get openPdf => 'Open a PDF';

  @override
  String pickPdfFor(String tool) {
    String _temp0 = intl.Intl.selectLogic(tool, {
      'sign': 'Choose a PDF to sign',
      'fillIn': 'Choose a form to fill in',
      'organise': 'Choose a PDF to organise',
      'extract': 'Choose a PDF to extract from or split',
      'compress': 'Choose a PDF to compress',
      'share': 'Choose a PDF to share',
      'other': 'Choose a PDF',
    });
    return '$_temp0';
  }

  @override
  String get pickOtherPdfs => 'Other PDFs';

  @override
  String get pickChoose => 'Choose';

  @override
  String get tabsOpen => 'Open a PDF (Ctrl+O)';

  @override
  String get tabsClose => 'Close (Ctrl+W)';

  @override
  String get tabsCloseThis => 'Close';

  @override
  String get tabsCloseOthers => 'Close other tabs';

  @override
  String get windowMinimise => 'Minimise';

  @override
  String get windowMaximise => 'Maximise';

  @override
  String get windowRestore => 'Restore';

  @override
  String get windowClose => 'Close the window';

  @override
  String get onboardingBodyWindows =>
      'Choose a folder with your PDFs, such as Documents or Downloads, and PageWick lists them all. You can add more folders later. Your files stay where they are.';

  @override
  String get onboardingWithoutWindows =>
      'You can skip this and open PDFs one at a time.';

  @override
  String get noFoldersTitle => 'No folders yet';

  @override
  String get noFoldersBody =>
      'Choose a folder with your PDFs, such as Documents or Downloads, to see them here.';

  @override
  String get foldersAdd => 'Add a folder';

  @override
  String foldersRemove(String name) {
    return 'Take $name off the list';
  }

  @override
  String foldersRemoved(String name) {
    return '$name is off the list. Its files are still on this PC.';
  }

  @override
  String get allPdfsEmptyWindows =>
      'No PDFs in your folders. You can add another folder in the library.';

  @override
  String get allPdfsAllOpenedWindows =>
      'You\'ve opened every PDF in your folders.';

  @override
  String get allPdfsDeleteBodyWindows =>
      'They go to the Recycle Bin. They also leave Recent and Favourites.';

  @override
  String allPdfsRecycled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count PDFs moved to the Recycle Bin',
      one: '1 PDF moved to the Recycle Bin',
    );
    return '$_temp0';
  }

  @override
  String allPdfsRecycledSome(int moved, int total) {
    return 'Moved $moved of $total PDFs to the Recycle Bin. The others may be open in another app.';
  }

  @override
  String get allPdfsRecycleFailed =>
      'Nothing was deleted. Another app may have the PDFs open.';

  @override
  String get errorPermissionWindows =>
      'PageWick can\'t read this file. Another app may have it open, or you may not have access to its folder.';

  @override
  String get saveFailedNoAccessWindows =>
      'Not saved. Another app may have this PDF open, or its folder can\'t be changed. Close it there and try again, or use Save as copy.';

  @override
  String get signPickNoteWindows =>
      'Hold a signature to delete it. They stay in PageWick on this PC, and aren\'t in library backups.';

  @override
  String get signKeepDetailWindows => 'In PageWick, on this PC only.';

  @override
  String get linkCannotOpenWindows => 'No app on this PC can open this link.';

  @override
  String get windowSearchHint => 'Search by name';

  @override
  String get windowNoFavourites =>
      'No favourites yet. Choose a PDF and click its star to add it.';

  @override
  String windowUpTo(String name) {
    return 'Up to $name';
  }

  @override
  String get windowShowDetails => 'Show details';

  @override
  String get windowDetails => 'Details';

  @override
  String get windowDetailsEmpty =>
      'Choose a PDF to see it here. Double-click one to open it.';

  @override
  String windowPagesAndSize(int count, String size) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0, $size';
  }

  @override
  String get windowOrganise => 'Organise';

  @override
  String get windowCompress => 'Compress';

  @override
  String get columnFolder => 'Folder';

  @override
  String get columnChanged => 'Changed';

  @override
  String get columnPage => 'Page';

  @override
  String columnPageOf(int page, int count) {
    return '$page of $count';
  }

  @override
  String get windowThemeNote => 'Light, dark, or the same as Windows';

  @override
  String get windowThemeSystem => 'Same as Windows';

  @override
  String get windowAccent => 'Accent colour';

  @override
  String get windowAccentNote => 'Buttons, links and what\'s chosen';

  @override
  String get windowAccentSystem => 'Windows colour';

  @override
  String get windowTwoPagesNote => 'In a window wider than it is tall';

  @override
  String get windowPageColourNote => 'The paper behind the words';

  @override
  String get windowContinue => 'Continue';

  @override
  String get windowToolSign => 'Draw a signature and place it';

  @override
  String get windowToolForm => 'Type into a PDF form';

  @override
  String get windowToolPhotos => 'Photos to PDF';

  @override
  String get windowToolPhotosNote => 'Each photo becomes a page';

  @override
  String get windowToolOrganise => 'Reorder, turn or delete pages';

  @override
  String get windowToolExtract => 'Take pages out into a new PDF';

  @override
  String get windowToolCombine => 'Join several into one';

  @override
  String get windowToolCompress => 'Make a file smaller';

  @override
  String get windowToolShare => 'Send it with another app';

  @override
  String get readerSidePanel => 'Contents, bookmarks and pages';

  @override
  String get readerPageField => 'Page number';

  @override
  String readerPagesOf(int count) {
    return 'of $count';
  }

  @override
  String get readerZoomIn => 'Zoom in';

  @override
  String get readerZoomOut => 'Zoom out';

  @override
  String readerZoom(int percent) {
    return '$percent%';
  }

  @override
  String get readerFind => 'Find (Ctrl+F)';

  @override
  String get readerFindTitle => 'Find';

  @override
  String get readerPreviousMatch => 'Previous match';

  @override
  String get readerNextMatch => 'Next match';

  @override
  String get readerOnePage => 'One page at a time';

  @override
  String get readerMarkHint => 'Drag across text to highlight it';

  @override
  String get readerNoteHint => 'Click where the note goes';

  @override
  String get readerDrawHint =>
      'Draw with the mouse or a pen. The wheel still scrolls.';

  @override
  String get readerSignHint => 'Click where it goes';

  @override
  String get readerFormHint => 'Click a field to fill it in';

  @override
  String get readerFormSign => 'Click to sign';

  @override
  String get readerTypeHint => 'Click where the text goes';

  @override
  String get readerTickHint => 'Click a box to tick it';

  @override
  String get readerNoBookmarks =>
      'No bookmarks yet. The bookmark button at the top right adds the page you\'re reading.';

  @override
  String get readerNoAnnotations =>
      'No highlights or notes yet. Select some text, or use Highlight, Note and Draw at the top.';

  @override
  String get readerFilter => 'Show only some';

  @override
  String readerAnnotationWhere(String kind, int page) {
    return '$kind, page $page';
  }

  @override
  String toolSelectedOf(int count, int total) {
    return '$count of $total selected';
  }

  @override
  String toolWherePages(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pages',
      one: '1 page',
    );
    return '$_temp0, in Documents\\PageWick';
  }

  @override
  String get toolWhereKept =>
      'In Documents\\PageWick. This PDF stays as it is.';

  @override
  String toolLess(String name) {
    return '$name, less';
  }

  @override
  String toolMore(String name) {
    return '$name, more';
  }

  @override
  String get organiseChanges => 'Changes';

  @override
  String get organiseHintWindows =>
      'Click a page to select it. Shift+click selects every page between. Drag to change the order.';

  @override
  String get extractNote => 'The pages you pick, in one new PDF';

  @override
  String get splitEveryNote => 'Cut into equal parts';

  @override
  String get splitRangesNote => 'You say where each part ends';

  @override
  String get extractHintWindows =>
      'Click pages, or type their numbers. Shift+click selects every page between.';

  @override
  String combineMoveUp(String name) {
    return 'Move $name up';
  }

  @override
  String combineMoveDown(String name) {
    return 'Move $name down';
  }

  @override
  String cropPhotoOf(int number, int total) {
    return 'Photo $number of $total';
  }

  @override
  String get cropCutOff => 'Cut off';

  @override
  String get cropHintWindows =>
      'Drag the corners or the edges, or drag the middle to move it.';

  @override
  String get compressHowSmall => 'How small';

  @override
  String compressCopySize(String size) {
    return 'Copy $size';
  }

  @override
  String compressCopyWhere(String size) {
    return '$size, in Documents\\PageWick';
  }

  @override
  String get signPadWindows => 'Draw with the mouse, a pen or your finger';

  @override
  String earlierVersionReplacedWhen(String date) {
    return 'Replaced $date';
  }
}
