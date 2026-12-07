import 'dart:typed_data';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import '../../app/app_localizations.dart';
import '../../core/models/scanned_document.dart';
import '../../core/services/native_scanner_service.dart';
import '../transfer/wifi_transfer_sheet.dart';

class PdfViewerScreen extends StatefulWidget {
  const PdfViewerScreen({
    super.key,
    required this.document,
    required this.nativeScanner,
  });

  final ScannedDocument document;
  final NativeScannerService nativeScanner;

  @override
  State<PdfViewerScreen> createState() => _PdfViewerScreenState();
}

class _PdfViewerScreenState extends State<PdfViewerScreen> {
  int _pageCount = 0;
  int _currentPage = 0;
  bool _loading = true;
  final Map<int, Future<Uint8List?>> _pageCache = {};

  @override
  void initState() {
    super.initState();
    _loadPageCount();
  }

  Future<void> _loadPageCount() async {
    try {
      final count = await widget.nativeScanner.getPdfPageCount(widget.document.pdfPath);
      if (!mounted) return;
      setState(() {
        _pageCount = count > 0 ? count : widget.document.pageCount;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pageCount = widget.document.pageCount;
        _loading = false;
      });
    }
  }

  Future<Uint8List?> _renderPage(int index) {
    return _pageCache.putIfAbsent(
      index,
      () => widget.nativeScanner.renderPdfPage(
        pdfPath: widget.document.pdfPath,
        pageIndex: index,
        targetWidth: 1400,
      ),
    );
  }

  Future<void> _sharePdf() async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(widget.document.pdfPath, mimeType: 'application/pdf')],
        subject: widget.document.title,
      ),
    );
  }

  Future<void> _saveToDevice() async {
    final l10n = AppLocalizations.of(context);
    try {
      final savedPath = await widget.nativeScanner.saveToDownloads(
        pdfPath: widget.document.pdfPath,
        displayName: widget.document.title,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.t('savedToDeviceMsg')}: $savedPath')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.document.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
            Text(
              '${l10n.pagesCount(_pageCount)} • ${widget.document.formattedSize}',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.t('wifiShare'),
            icon: const Icon(Icons.wifi_tethering_rounded),
            onPressed: () => WifiTransferSheet.show(
              context,
              documents: [widget.document],
            ),
          ),
          IconButton(
            tooltip: l10n.t('saveToDevice'),
            icon: const Icon(Icons.download_rounded),
            onPressed: _saveToDevice,
          ),
          IconButton(
            tooltip: l10n.t('share'),
            icon: const Icon(Icons.share_rounded),
            onPressed: _sharePdf,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Stack(
              children: [
                PageView.builder(
                  itemCount: _pageCount,
                  onPageChanged: (i) => setState(() => _currentPage = i),
                  itemBuilder: (context, index) {
                    return FutureBuilder<Uint8List?>(
                      future: _renderPage(index),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState == ConnectionState.waiting) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        final bytes = snapshot.data;
                        if (bytes == null) {
                          return const Center(child: Icon(Icons.broken_image_outlined, size: 48));
                        }
                        return InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.12),
                                      blurRadius: 12,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                ),
                                child: Image.memory(bytes, fit: BoxFit.contain),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
                if (_pageCount > 1)
                  Positioned(
                    bottom: 20,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.inverseSurface.withValues(alpha: 0.82),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '${_currentPage + 1} / $_pageCount',
                          style: TextStyle(
                            color: theme.colorScheme.onInverseSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
