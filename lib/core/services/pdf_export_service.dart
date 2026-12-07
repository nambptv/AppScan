import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../models/export_options.dart';
import '../models/scan_page_draft.dart';
import '../models/scanned_document.dart';
import 'document_database.dart';
import 'native_scanner_service.dart';

class PdfExportService {
  PdfExportService({
    required this.nativeScanner,
    required this.database,
  });

  final NativeScannerService nativeScanner;
  final DocumentDatabase database;

  /// Processes each draft page with its chosen native filter + quality,
  /// compiles a multi-page PDF, saves only the final PDF + 1st page thumbnail,
  /// writes SQLite metadata, and deletes temporary session images.
  Future<ScannedDocument> exportDocument({
    required List<ScanPageDraft> pages,
    required ExportOptions options,
    void Function(int completed, int total)? onProgress,
  }) async {
    if (pages.isEmpty) {
      throw ArgumentError('Cannot export an empty page list.');
    }

    final appDir = await getApplicationDocumentsDirectory();
    final cacheDir = await getTemporaryDirectory();
    final pdfsDir = Directory(p.join(appDir.path, 'pdfs'));
    final thumbsDir = Directory(p.join(appDir.path, 'thumbs'));
    final exportTempDir = Directory(
      p.join(cacheDir.path, 'export_${DateTime.now().millisecondsSinceEpoch}'),
    );

    await pdfsDir.create(recursive: true);
    await thumbsDir.create(recursive: true);
    await exportTempDir.create(recursive: true);

    final id = 'doc_${DateTime.now().millisecondsSinceEpoch}';
    final safeTitle = _sanitizeTitle(options.title);
    final pdfPath = p.join(pdfsDir.path, '$id.pdf');
    final thumbPath = p.join(thumbsDir.path, '$id.jpg');

    try {
      final pdfDoc = pw.Document(
        title: safeTitle,
        creator: 'DocSnap Offline Scanner',
        compress: true,
      );

      String? firstRenderedPagePath;

      for (var i = 0; i < pages.length; i++) {
        final page = pages[i];
        final processedPath = p.join(exportTempDir.path, 'final_$i.jpg');
        final processed = await nativeScanner.processImage(
          inputPath: page.originalPath,
          outputPath: processedPath,
          filter: page.filter,
          rotationQuarterTurns: page.rotationQuarterTurns,
          maxDimension: options.quality.maxDimension,
          jpegQuality: options.quality.jpegQuality,
        );

        firstRenderedPagePath ??= processed.path;
        final bytes = await File(processed.path).readAsBytes();
        final memoryImage = pw.MemoryImage(bytes);

        final pageFormat = _resolvePageFormat(
          paperSize: options.paperSize,
          widthPx: processed.width,
          heightPx: processed.height,
        );

        pdfDoc.addPage(
          pw.Page(
            pageFormat: pageFormat,
            margin: pw.EdgeInsets.zero,
            build: (ctx) => pw.Center(
              child: pw.Image(memoryImage, fit: pw.BoxFit.contain),
            ),
          ),
        );

        onProgress?.call(i + 1, pages.length);
      }

      final pdfBytes = await pdfDoc.save();
      final pdfFile = File(pdfPath);
      await pdfFile.writeAsBytes(pdfBytes, flush: true);

      if (firstRenderedPagePath != null) {
        await nativeScanner.createThumbnail(
          inputPath: firstRenderedPagePath,
          outputPath: thumbPath,
          maxDimension: 360,
        );
      }

      final now = DateTime.now();
      final doc = ScannedDocument(
        id: id,
        title: safeTitle,
        pdfPath: pdfPath,
        thumbnailPath: thumbPath,
        pageCount: pages.length,
        sizeBytes: await pdfFile.length(),
        createdAt: now,
        updatedAt: now,
      );

      await database.insert(doc);
      return doc;
    } finally {
      await _cleanupTempDir(exportTempDir);
      await cleanupDraftFiles(pages);
    }
  }

  /// Cleans up temporary scan & preview files to keep local storage minimal.
  Future<void> cleanupDraftFiles(List<ScanPageDraft> pages) async {
    final parentDirs = <String>{};
    for (final page in pages) {
      for (final filePath in [page.originalPath, page.previewPath]) {
        if (filePath == null) continue;
        try {
          final f = File(filePath);
          if (f.path.contains('scan_sessions') || f.path.contains('preview_')) {
            if (await f.exists()) {
              await f.delete();
            }
            parentDirs.add(f.parent.path);
          }
        } catch (_) {}
      }
    }
    for (final dirPath in parentDirs) {
      try {
        final d = Directory(dirPath);
        if (d.path.contains('scan_sessions') && await d.exists()) {
          final entries = await d.list().toList();
          if (entries.isEmpty) {
            await d.delete();
          }
        }
      } catch (_) {}
    }
  }

  PdfPageFormat _resolvePageFormat({
    required PaperSizeOption paperSize,
    required int widthPx,
    required int heightPx,
  }) {
    if (paperSize == PaperSizeOption.a4) {
      return widthPx > heightPx ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
    }
    // Fit-to-image: scale to 72pt per ~150px so PDF viewers render at natural scale
    const scale = 72.0 / 150.0;
    final w = (widthPx * scale).clamp(180.0, 1440.0);
    final h = (heightPx * scale).clamp(180.0, 2000.0);
    return PdfPageFormat(w, h);
  }

  String _sanitizeTitle(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return cleaned.isEmpty ? 'Scan_${DateTime.now().millisecondsSinceEpoch}' : cleaned;
  }

  Future<void> _cleanupTempDir(Directory dir) async {
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}
