import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/theme/page_colour.dart';
import '../../app/theme/tokens.dart';
import '../../features/new_pdf/page_setup.dart';
import '../platform/on_windows.dart';
import 'tables.dart';

/// Small user preferences, stored with shared_preferences.
/// Library data (documents, reading positions) lives in the database instead.
class SettingsStore {
  SettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static const _themeModeKey = 'themeMode';

  ThemeMode get themeMode =>
      ThemeMode.values.asNameMap()[_prefs.getString(_themeModeKey)] ??
      ThemeMode.system;

  Future<void> setThemeMode(ThemeMode mode) =>
      _prefs.setString(_themeModeKey, mode.name);

  static const _appStyleKey = 'appStyle';

  /// Expressive (the default) or Material. Before 1.8 there was a third,
  /// Desk blotter, the default then; it opens as Expressive now.
  AppStyle get appStyle =>
      AppStyle.values.asNameMap()[_prefs.getString(_appStyleKey)] ??
      AppStyle.expressive;

  Future<void> setAppStyle(AppStyle style) =>
      _prefs.setString(_appStyleKey, style.name);

  static const _blackBackgroundsKey = 'blackBackgrounds';

  /// True black instead of dark grey while the theme is dark. Off by
  /// default.
  bool get blackBackgrounds => _prefs.getBool(_blackBackgroundsKey) ?? false;

  Future<void> setBlackBackgrounds(bool value) =>
      _prefs.setBool(_blackBackgroundsKey, value);

  static const _materialColourKey = 'materialColour';

  /// The colour the Material style is built from. Brown by default.
  MaterialColour get materialColour =>
      MaterialColour.values.asNameMap()[_prefs.getString(_materialColourKey)] ??
      MaterialColour.brown;

  Future<void> setMaterialColour(MaterialColour colour) =>
      _prefs.setString(_materialColourKey, colour.name);

  static const _expressiveColourKey = 'expressiveColour';

  /// Desk blotter's leather, saved before 1.8. Each has a colour of the same
  /// name here.
  static const _oldLeatherKey = 'leather';

  /// The Expressive style's colours. Green by default, or the one closest to
  /// the leather chosen before.
  ExpressiveColour get expressiveColour =>
      ExpressiveColour.values.asNameMap()[_prefs.getString(
            _expressiveColourKey,
          ) ??
          _prefs.getString(_oldLeatherKey)] ??
      ExpressiveColour.green;

  Future<void> setExpressiveColour(ExpressiveColour colour) =>
      _prefs.setString(_expressiveColourKey, colour.name);

  static const _accentKey = 'accent';

  /// The Windows app's accent colour; null for the one set in Windows, the
  /// default.
  ExpressiveColour? get accent =>
      ExpressiveColour.values.asNameMap()[_prefs.getString(_accentKey)];

  Future<void> setAccent(ExpressiveColour? colour) => colour == null
      ? _prefs.remove(_accentKey)
      : _prefs.setString(_accentKey, colour.name);

  static const _materialSchemeKey = 'materialScheme';

  /// How that colour becomes a palette. Tonal spot by default.
  MaterialScheme get materialScheme =>
      MaterialScheme.values.asNameMap()[_prefs.getString(_materialSchemeKey)] ??
      MaterialScheme.tonalSpot;

  Future<void> setMaterialScheme(MaterialScheme scheme) =>
      _prefs.setString(_materialSchemeKey, scheme.name);

  static const _onboardingDoneKey = 'onboardingDone';

  /// True once the user has answered the All files access screen,
  /// whether they allowed it or chose "Not now".
  bool get onboardingDone => _prefs.getBool(_onboardingDoneKey) ?? false;

  Future<void> setOnboardingDone() => _prefs.setBool(_onboardingDoneKey, true);

  static const _keepScreenOnKey = 'keepScreenOn';

  /// Keep the screen awake while a document is open. On by default.
  bool get keepScreenOn => _prefs.getBool(_keepScreenOnKey) ?? true;

  Future<void> setKeepScreenOn(bool value) =>
      _prefs.setBool(_keepScreenOnKey, value);

  static const _defaultModeKey = 'defaultScrollMode';
  static const _pageColourKey = 'pageColour';

  /// The colour of the pages in the reader. Normal by default.
  PageColour get pageColour =>
      PageColour.values.asNameMap()[_prefs.getString(_pageColourKey)] ??
      PageColour.normal;

  Future<void> setPageColour(PageColour colour) =>
      _prefs.setString(_pageColourKey, colour.name);

  static const _defaultFitWidthKey = 'defaultFitWidth';

  /// How a document opens the first time (later, its saved mode wins).
  ScrollMode get defaultScrollMode =>
      ScrollMode.values.asNameMap()[_prefs.getString(_defaultModeKey)] ??
      ScrollMode.continuous;

  Future<void> setDefaultScrollMode(ScrollMode mode) =>
      _prefs.setString(_defaultModeKey, mode.name);

  /// Fit to width (true, the default) or fit the whole page.
  bool get defaultFitWidth => _prefs.getBool(_defaultFitWidthKey) ?? true;

  Future<void> setDefaultFitWidth(bool value) =>
      _prefs.setBool(_defaultFitWidthKey, value);

  static const _twoPagesKey = 'twoPagesWhenWide';

  /// Two pages side by side when the screen is wider than tall (landscape,
  /// or a tablet held sideways). On by default, except on Windows, where
  /// nearly every window is wide.
  bool get twoPagesWhenWide => _prefs.getBool(_twoPagesKey) ?? !onWindows;

  Future<void> setTwoPagesWhenWide(bool value) =>
      _prefs.setBool(_twoPagesKey, value);

  static const _updateChecksKey = 'updateChecks';

  /// Automatic update checks: null until the user has been asked, then
  /// their answer. Off unless they said yes.
  bool? get updateChecks => _prefs.getBool(_updateChecksKey);

  Future<void> setUpdateChecks(bool value) =>
      _prefs.setBool(_updateChecksKey, value);

  static const _lastUpdateCheckKey = 'lastUpdateCheck';

  /// When GitHub was last asked successfully, so it's asked once a day.
  DateTime? get lastUpdateCheck {
    final ms = _prefs.getInt(_lastUpdateCheckKey);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> setLastUpdateCheck(DateTime time) =>
      _prefs.setInt(_lastUpdateCheckKey, time.millisecondsSinceEpoch);

  static const _dismissedUpdateKey = 'dismissedUpdate';

  /// The version whose "Update available" bar the user closed with Later.
  /// The bar comes back for the next version.
  String? get dismissedUpdate => _prefs.getString(_dismissedUpdateKey);

  Future<void> setDismissedUpdate(String version) =>
      _prefs.setString(_dismissedUpdateKey, version);

  static const _availableUpdateKey = 'availableUpdate';

  /// The newer release last found, as JSON, or null.
  String? get availableUpdate => _prefs.getString(_availableUpdateKey);

  Future<void> setAvailableUpdate(String? json) => json == null
      ? _prefs.remove(_availableUpdateKey)
      : _prefs.setString(_availableUpdateKey, json);

  static const _allPdfsSortKey = 'allPdfsSort';

  /// How All PDFs is sorted, by the sort's name; null until one is chosen.
  String? get allPdfsSort => _prefs.getString(_allPdfsSortKey);

  Future<void> setAllPdfsSort(String sort) =>
      _prefs.setString(_allPdfsSortKey, sort);

  static const _allPdfsShowKey = 'allPdfsShow';

  /// Which chip is on in All PDFs: "all", "favourites", "notOpened" or
  /// "folder:" and the folder's path.
  String get allPdfsShow => _prefs.getString(_allPdfsShowKey) ?? 'all';

  Future<void> setAllPdfsShow(String show) =>
      _prefs.setString(_allPdfsShowKey, show);

  static const _allPdfsSearchKey = 'allPdfsSearch';

  /// What was last typed in All PDFs' search field, kept so the list looks
  /// the same when PageWick is opened again.
  String get allPdfsSearch => _prefs.getString(_allPdfsSearchKey) ?? '';

  Future<void> setAllPdfsSearch(String text) => text.isEmpty
      ? _prefs.remove(_allPdfsSearchKey)
      : _prefs.setString(_allPdfsSearchKey, text);

  static const _allPdfsGridKey = 'allPdfsGrid';

  /// Whether All PDFs shows first pages in a grid rather than a list.
  bool get allPdfsGrid => _prefs.getBool(_allPdfsGridKey) ?? false;

  Future<void> setAllPdfsGrid(bool grid) =>
      _prefs.setBool(_allPdfsGridKey, grid);

  static const _readerSideKey = 'readerSide';

  /// The list open beside the pages in the Windows reader, by its name;
  /// empty when none is, null until one has been opened or closed.
  String? get readerSide => _prefs.getString(_readerSideKey);

  Future<void> setReaderSide(String side) =>
      _prefs.setString(_readerSideKey, side);

  static const _readerAnnotationsKey = 'readerAnnotations';

  /// Whether the Windows reader's list of annotations is open.
  bool get readerAnnotations => _prefs.getBool(_readerAnnotationsKey) ?? false;

  Future<void> setReaderAnnotations(bool open) =>
      _prefs.setBool(_readerAnnotationsKey, open);

  static const _folderSortKey = 'folderSort';

  /// How Folders is sorted, by the sort's name; null until one is chosen.
  String? get folderSort => _prefs.getString(_folderSortKey);

  Future<void> setFolderSort(String sort) =>
      _prefs.setString(_folderSortKey, sort);

  static const _pinnedFoldersKey = 'pinnedFolders';

  /// The folders pinned at the top of Folders, by path, in the order pinned.
  List<String> get pinnedFolders =>
      _prefs.getStringList(_pinnedFoldersKey) ?? const [];

  Future<void> setPinnedFolders(List<String> paths) =>
      _prefs.setStringList(_pinnedFoldersKey, paths);

  static const _libraryFoldersKey = 'libraryFolders';

  /// Windows: the folders PageWick looks for PDFs in, in the order chosen.
  List<String> get libraryFolders =>
      _prefs.getStringList(_libraryFoldersKey) ?? const [];

  Future<void> setLibraryFolders(List<String> paths) =>
      _prefs.setStringList(_libraryFoldersKey, paths);

  static const _openTabsKey = 'openTabs';
  static const _frontTabKey = 'frontTab';

  /// Windows: the PDFs open in tabs, from the left.
  List<String> get openTabs => _prefs.getStringList(_openTabsKey) ?? const [];

  /// Which of [openTabs] is in front; -1 for the library.
  int get frontTab => _prefs.getInt(_frontTabKey) ?? -1;

  Future<void> setOpenTabs(List<String> paths, {required int front}) =>
      Future.wait([
        _prefs.setStringList(_openTabsKey, paths),
        _prefs.setInt(_frontTabKey, front),
      ]);

  static const _newPdfPageSizeKey = 'newPdfPageSize';

  /// The page size last chosen for a PDF made from photos; null until one
  /// is chosen (the phone's region decides between A4 and Letter).
  PageSize? get newPdfPageSize =>
      PageSize.values.asNameMap()[_prefs.getString(_newPdfPageSizeKey)];

  Future<void> setNewPdfPageSize(PageSize size) =>
      _prefs.setString(_newPdfPageSizeKey, size.name);

  static const _newPdfQualityKey = 'newPdfQuality';

  /// The picture quality last chosen for a PDF made from photos.
  PhotoQuality get newPdfQuality =>
      PhotoQuality.values.asNameMap()[_prefs.getString(_newPdfQualityKey)] ??
      PhotoQuality.standard;

  Future<void> setNewPdfQuality(PhotoQuality quality) =>
      _prefs.setString(_newPdfQualityKey, quality.name);
}

/// Created in `main()` and handed to Riverpod with `overrideWithValue`.
final settingsStoreProvider = Provider<SettingsStore>(
  (ref) => throw UnimplementedError('Overridden in main()'),
);
