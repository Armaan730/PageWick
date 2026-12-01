import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../opening/open_document.dart';

/// A basic reader: continuous vertical scrolling, pages fitted to the width,
/// pinch to zoom. Phase 3 builds the real viewer on top of this.
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({super.key, required this.document});

  final OpenedDocument document;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen> {
  // The document was opened by the pipeline; this screen owns it from now on
  // and disposes it, so the ref must not dispose it too.
  late final _documentRef = PdfDocumentRefDirect(
    widget.document.pdf.document,
    autoDispose: false,
  );

  @override
  void dispose() {
    widget.document.pdf.document.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.document.displayName)),
      // Nothing above changes after the first build, so PdfViewer isn't
      // rebuilt (each rebuild forces a relayout; see docs/pdfrx-notes.md).
      body: PdfViewer(
        _documentRef,
        params: const PdfViewerParams(
          layoutStrategy: SequentialPagesLayout(fitMode: PdfFitMode.fill),
        ),
      ),
    );
  }
}
