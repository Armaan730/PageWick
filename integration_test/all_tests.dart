// Runs the unit and widget tests from test/ inside the Android app on a
// device or emulator. Needed while this PC can't run `flutter test` (pdfrx's
// native build needs Visual Studio; see docs/gotchas.md). CI still runs
// `flutter test` normally.
//
//   flutter test integration_test/all_tests.dart -d emulator-5554
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/app/page_colour_test.dart' as page_colour;
import '../test/app/theme_test.dart' as theme;
import '../test/core/annotation_writer_test.dart' as annotation_writer;
import '../test/core/app_installer_test.dart' as app_installer;
import '../test/core/database_test.dart' as database;
import '../test/core/file_hash_test.dart' as file_hash;
import '../test/core/logger_test.dart' as logger;
import '../test/core/pdf_service_test.dart' as pdf_service;
import '../test/core/saving_test.dart' as saving;
import '../test/core/text_layer_writer_test.dart' as text_layer_writer;
import '../test/features/accessibility_test.dart' as accessibility;
import '../test/features/all_pdfs_test.dart' as all_pdfs;
import '../test/features/all_pdfs_rows_test.dart' as all_pdfs_rows;
import '../test/features/annotated_copy_test.dart' as annotated_copy;
import '../test/features/annotation_editing_test.dart' as annotation_editing;
import '../test/features/annotations_panel_test.dart' as annotations_panel;
import '../test/features/annotations_test.dart' as annotations;
import '../test/features/bookmarks_test.dart' as bookmarks;
import '../test/features/combine_test.dart' as combine;
import '../test/features/document_info_test.dart' as document_info;
import '../test/features/document_printer_test.dart' as document_printer;
import '../test/features/earlier_versions_test.dart' as earlier_versions;
import '../test/features/extract_pages_test.dart' as extract_pages;
import '../test/features/folder_listing_test.dart' as folder_listing;
import '../test/features/home_test.dart' as home;
import '../test/features/ink_test.dart' as ink;
import '../test/features/library_backup_test.dart' as library_backup;
import '../test/features/library_repository_test.dart' as library_repository;
import '../test/features/notes_test.dart' as notes;
import '../test/features/obtain_path_test.dart' as obtain_path;
import '../test/features/ocr_job_test.dart' as ocr_job;
import '../test/features/ocr_search_test.dart' as ocr_search;
import '../test/features/ocr_test.dart' as ocr;
import '../test/features/open_document_test.dart' as open_document;
import '../test/features/organise_pages_test.dart' as organise_pages;
import '../test/features/page_ranges_test.dart' as page_ranges;
import '../test/features/outline_sheet_test.dart' as outline_sheet;
import '../test/features/page_export_test.dart' as page_export;
import '../test/features/page_layouts_test.dart' as page_layouts;
import '../test/features/photos_to_pdf_test.dart' as photos_to_pdf;
import '../test/features/page_rail_test.dart' as page_rail;
import '../test/features/reader_controller_test.dart' as reader_controller;
import '../test/features/reading_progress_line_test.dart'
    as reading_progress_line;
import '../test/features/recent_helpers_test.dart' as recent_helpers;
import '../test/features/search_status_test.dart' as search_status;
import '../test/features/searchable_copy_test.dart' as searchable_copy;
import '../test/features/settings_test.dart' as settings;
import '../test/features/thumbnails_test.dart' as thumbnails;
import '../test/features/update_controller_test.dart' as update_controller;
import '../test/features/update_source_test.dart' as update_source;
import '../test/features/update_ui_test.dart' as update_ui;
import '../test/widget_test.dart' as widgets;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  group('page_colour', page_colour.main);
  group('theme', theme.main);
  group('annotation_writer', annotation_writer.main);
  group('app_installer', app_installer.main);
  group('database', database.main);
  group('file_hash', file_hash.main);
  group('logger', logger.main);
  group('pdf_service', pdf_service.main);
  group('saving', saving.main);
  group('text_layer_writer', text_layer_writer.main);
  group('accessibility', accessibility.main);
  group('all_pdfs', all_pdfs.main);
  group('all_pdfs_rows', all_pdfs_rows.main);
  group('annotated_copy', annotated_copy.main);
  group('annotations', annotations.main);
  group('annotation_editing', annotation_editing.main);
  group('annotations_panel', annotations_panel.main);
  group('bookmarks', bookmarks.main);
  group('combine', combine.main);
  group('document_info', document_info.main);
  group('document_printer', document_printer.main);
  group('earlier_versions', earlier_versions.main);
  group('extract_pages', extract_pages.main);
  group('folder_listing', folder_listing.main);
  group('home', home.main);
  group('ink', ink.main);
  group('library_backup', library_backup.main);
  group('library_repository', library_repository.main);
  group('notes', notes.main);
  group('obtain_path', obtain_path.main);
  group('ocr', ocr.main);
  group('ocr_job', ocr_job.main);
  group('ocr_search', ocr_search.main);
  group('open_document', open_document.main);
  group('organise_pages', organise_pages.main);
  group('page_ranges', page_ranges.main);
  group('outline_sheet', outline_sheet.main);
  group('page_export', page_export.main);
  group('page_layouts', page_layouts.main);
  group('photos_to_pdf', photos_to_pdf.main);
  group('page_rail', page_rail.main);
  group('reader_controller', reader_controller.main);
  group('reading_progress_line', reading_progress_line.main);
  group('recent_helpers', recent_helpers.main);
  group('search_status', search_status.main);
  group('searchable_copy', searchable_copy.main);
  group('settings', settings.main);
  group('thumbnails', thumbnails.main);
  group('update_controller', update_controller.main);
  group('update_source', update_source.main);
  group('update_ui', update_ui.main);
  group('widgets', widgets.main);
}
