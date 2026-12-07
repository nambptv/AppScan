import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import '../../app/app_localizations.dart';
import '../../app/app_settings.dart';
import '../../core/models/export_options.dart';
import '../../core/models/scan_page_draft.dart';
import '../../core/models/scanned_document.dart';
import '../../core/services/monetization_service.dart';
import '../../core/services/native_scanner_service.dart';
import '../../core/services/pdf_export_service.dart';

class ScanReviewScreen extends StatefulWidget {
  const ScanReviewScreen({
    super.key,
    required this.initialImagePaths,
    required this.nativeScanner,
    required this.pdfExportService,
    required this.settings,
    required this.monetization,
  });

  final List<String> initialImagePaths;
  final NativeScannerService nativeScanner;
  final PdfExportService pdfExportService;
  final AppSettings settings;
  final MonetizationService monetization;

  @override
  State<ScanReviewScreen> createState() => _ScanReviewScreenState();
}

class _ScanReviewScreenState extends State<ScanReviewScreen> {
  late final PageController _pageController;
  final List<ScanPageDraft> _pages = [];
  int _currentIndex = 0;
  bool _processingPreview = false;
  bool _exporting = false;
  String _exportProgressText = '';
  int _previewCounter = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    for (var i = 0; i < widget.initialImagePaths.length; i++) {
      _pages.add(
        ScanPageDraft(
          id: 'p_${DateTime.now().millisecondsSinceEpoch}_$i',
          originalPath: widget.initialImagePaths[i],
          filter: DocumentFilter.contrast,
        ),
      );
    }
    if (_pages.isNotEmpty) {
      _renderPreviewForIndex(0);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _renderPreviewForIndex(int index) async {
    if (index < 0 || index >= _pages.length) return;
    final draft = _pages[index];
    setState(() => _processingPreview = true);
    try {
      final cacheDir = await getTemporaryDirectory();
      final outPath = p.join(
        cacheDir.path,
        'preview_${draft.id}_${++_previewCounter}.jpg',
      );
      final res = await widget.nativeScanner.processImage(
        inputPath: draft.originalPath,
        outputPath: outPath,
        filter: draft.filter,
        rotationQuarterTurns: draft.rotationQuarterTurns,
        maxDimension: 1200,
        jpegQuality: 80,
      );
      final oldPreview = draft.previewPath;
      draft.previewPath = res.path;
      if (oldPreview != null && oldPreview != res.path) {
        try {
          await File(oldPreview).delete();
        } catch (_) {}
      }
    } catch (_) {
      // Fallback gracefully to original image if preview processing fails
    } finally {
      if (mounted) setState(() => _processingPreview = false);
    }
  }

  Future<void> _setFilter(DocumentFilter filter) async {
    if (_pages.isEmpty) return;
    _pages[_currentIndex].filter = filter;
    await _renderPreviewForIndex(_currentIndex);
  }

  Future<void> _applyFilterToAll() async {
    if (_pages.isEmpty) return;
    final activeFilter = _pages[_currentIndex].filter;
    for (final page in _pages) {
      page.filter = activeFilter;
      page.previewPath = null;
    }
    await _renderPreviewForIndex(_currentIndex);
  }

  Future<void> _rotateCurrent() async {
    if (_pages.isEmpty) return;
    _pages[_currentIndex].rotationQuarterTurns =
        (_pages[_currentIndex].rotationQuarterTurns + 1) % 4;
    await _renderPreviewForIndex(_currentIndex);
  }

  Future<void> _addPagesFromCamera() async {
    try {
      final newPaths = await widget.nativeScanner.scanDocument();
      if (newPaths.isEmpty || !mounted) return;
      final startIdx = _pages.length;
      setState(() {
        for (var i = 0; i < newPaths.length; i++) {
          _pages.add(
            ScanPageDraft(
              id: 'p_${DateTime.now().millisecondsSinceEpoch}_$i',
              originalPath: newPaths[i],
              filter: DocumentFilter.contrast,
            ),
          );
        }
        _currentIndex = startIdx;
      });
      _pageController.jumpToPage(startIdx);
      await _renderPreviewForIndex(startIdx);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _addPagesFromGallery() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(imageQuality: 95);
    if (picked.isEmpty || !mounted) return;

    setState(() => _processingPreview = true);
    final startIdx = _pages.length;
    for (var i = 0; i < picked.length; i++) {
      final croppedPath = await widget.nativeScanner.detectAndCropGalleryImage(picked[i].path);
      _pages.add(
        ScanPageDraft(
          id: 'g_${DateTime.now().millisecondsSinceEpoch}_$i',
          originalPath: croppedPath,
          filter: DocumentFilter.contrast,
        ),
      );
    }
    if (!mounted) return;
    setState(() {
      _currentIndex = startIdx;
      _processingPreview = false;
    });
    _pageController.jumpToPage(startIdx);
    await _renderPreviewForIndex(startIdx);
  }

  void _deleteCurrentPage() {
    if (_pages.length <= 1) return;
    setState(() {
      _pages.removeAt(_currentIndex);
      if (_currentIndex >= _pages.length) {
        _currentIndex = _pages.length - 1;
      }
    });
    _pageController.jumpToPage(_currentIndex);
    if (_pages[_currentIndex].previewPath == null) {
      _renderPreviewForIndex(_currentIndex);
    }
  }

  Future<void> _showReorderSheet() async {
    final l10n = AppLocalizations.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.6,
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    child: Text(
                      l10n.t('reorderPages'),
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    child: ReorderableListView.builder(
                      itemCount: _pages.length,
                      onReorderItem: (oldIdx, newIdx) {
                        setSheetState(() {
                          final item = _pages.removeAt(oldIdx);
                          _pages.insert(newIdx, item);
                        });
                        setState(() => _currentIndex = 0);
                      },
                      itemBuilder: (ctx, index) {
                        final page = _pages[index];
                        return ListTile(
                          key: ValueKey(page.id),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: Image.file(
                              File(page.displayPath),
                              width: 44,
                              height: 56,
                              fit: BoxFit.cover,
                            ),
                          ),
                          title: Text('${l10n.isVi ? 'Trang' : 'Page'} ${index + 1}'),
                          trailing: const Icon(Icons.drag_handle_rounded),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (mounted) {
      _pageController.jumpToPage(_currentIndex);
    }
  }

  Future<void> _showExportDialog() async {
    final l10n = AppLocalizations.of(context);
    final defaultTitle = 'Scan_${DateFormat('yyyyMMdd_HHmm').format(DateTime.now())}';
    final titleController = TextEditingController(text: defaultTitle);
    var quality = widget.settings.defaultQuality;
    var paperSize = widget.settings.defaultPaperSize;

    final confirmed = await showModalBottomSheet<ExportOptions>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                4,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.t('exportPdf'),
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: titleController,
                    decoration: InputDecoration(
                      labelText: l10n.t('documentName'),
                      suffixText: '.pdf',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.t('pdfQuality'), style: Theme.of(ctx).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<PdfQuality>(
                    segments: [
                      ButtonSegment(value: PdfQuality.low, label: Text(l10n.t('qualityLow'))),
                      ButtonSegment(value: PdfQuality.medium, label: Text(l10n.t('qualityMedium'))),
                      ButtonSegment(value: PdfQuality.high, label: Text(l10n.t('qualityHigh'))),
                    ],
                    selected: {quality},
                    onSelectionChanged: (s) => setSheetState(() => quality = s.first),
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.t('paperSize'), style: Theme.of(ctx).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  SegmentedButton<PaperSizeOption>(
                    segments: [
                      ButtonSegment(value: PaperSizeOption.a4, label: Text(l10n.t('paperA4'))),
                      ButtonSegment(value: PaperSizeOption.auto, label: Text(l10n.t('paperAuto'))),
                    ],
                    selected: {paperSize},
                    onSelectionChanged: (s) => setSheetState(() => paperSize = s.first),
                  ),
                  const SizedBox(height: 22),
                  FilledButton.icon(
                    onPressed: () {
                      Navigator.of(ctx).pop(
                        ExportOptions(
                          title: titleController.text,
                          quality: quality,
                          paperSize: paperSize,
                        ),
                      );
                    },
                    icon: const Icon(Icons.picture_as_pdf_rounded),
                    label: Text('${l10n.t('exportPdf')} (${l10n.pagesCount(_pages.length)})'),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (confirmed == null || !mounted) return;
    await _runExport(confirmed);
  }

  Future<void> _runExport(ExportOptions options) async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _exporting = true;
      _exportProgressText = l10n.t('exportingPdf');
    });

    try {
      final ScannedDocument doc = await widget.pdfExportService.exportDocument(
        pages: _pages,
        options: options,
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() => _exportProgressText = '${l10n.t('exportingPdf')} ($done/$total)');
        },
      );
      await widget.monetization.onPdfExportCompleted();
      if (!mounted) return;
      Navigator.of(context).pop(doc);
    } catch (e) {
      if (!mounted) return;
      setState(() => _exporting = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<bool> _confirmDiscard() async {
    final l10n = AppLocalizations.of(context);
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('discardTitle')),
        content: Text(l10n.t('discardMsg')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.t('discard')),
          ),
        ],
      ),
    );
    if (discard == true) {
      await widget.pdfExportService.cleanupDraftFiles(_pages);
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final current = _pages.isNotEmpty ? _pages[_currentIndex] : null;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _exporting) return;
        if (await _confirmDiscard() && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            '${l10n.t('reviewTitle')} (${_currentIndex + 1}/${_pages.length})',
          ),
          actions: [
            if (_pages.length > 1)
              IconButton(
                tooltip: l10n.t('reorderPages'),
                icon: const Icon(Icons.swap_vert_rounded),
                onPressed: _exporting ? null : _showReorderSheet,
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton(
                onPressed: _exporting || _pages.isEmpty ? null : _showExportDialog,
                child: Text(l10n.t('exportPdf')),
              ),
            ),
          ],
        ),
        body: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _pages.length,
                    onPageChanged: (idx) {
                      setState(() => _currentIndex = idx);
                      if (_pages[idx].previewPath == null) {
                        _renderPreviewForIndex(idx);
                      }
                    },
                    itemBuilder: (context, index) {
                      final page = _pages[index];
                      return Padding(
                        padding: const EdgeInsets.all(16),
                        child: Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.file(
                              File(page.displayPath),
                              key: ValueKey(page.displayPath),
                              fit: BoxFit.contain,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (current != null)
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerLow,
                      border: Border(
                        top: BorderSide(color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5)),
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: [
                                      _FilterChipButton(
                                        label: l10n.t('filterOriginal'),
                                        selected: current.filter == DocumentFilter.original,
                                        onTap: () => _setFilter(DocumentFilter.original),
                                      ),
                                      const SizedBox(width: 8),
                                      _FilterChipButton(
                                        label: l10n.t('filterContrast'),
                                        selected: current.filter == DocumentFilter.contrast,
                                        onTap: () => _setFilter(DocumentFilter.contrast),
                                      ),
                                      const SizedBox(width: 8),
                                      _FilterChipButton(
                                        label: l10n.t('filterBw'),
                                        selected: current.filter == DocumentFilter.bw,
                                        onTap: () => _setFilter(DocumentFilter.bw),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (_pages.length > 1)
                                TextButton(
                                  onPressed: _applyFilterToAll,
                                  child: Text(l10n.t('applyAllPages')),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _ToolAction(
                                icon: Icons.rotate_right_rounded,
                                label: l10n.t('rotate'),
                                onTap: _rotateCurrent,
                              ),
                              _ToolAction(
                                icon: Icons.add_a_photo_outlined,
                                label: l10n.t('addPage'),
                                onTap: _addPagesFromCamera,
                              ),
                              _ToolAction(
                                icon: Icons.add_photo_alternate_outlined,
                                label: l10n.t('importGallery'),
                                onTap: _addPagesFromGallery,
                              ),
                              if (_pages.length > 1)
                                _ToolAction(
                                  icon: Icons.delete_outline_rounded,
                                  label: l10n.t('deletePage'),
                                  onTap: _deleteCurrentPage,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (_processingPreview || _exporting)
              Container(
                color: Colors.black.withValues(alpha: 0.45),
                child: Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text(_exporting ? _exportProgressText : l10n.t('processing')),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}

class _ToolAction extends StatelessWidget {
  const _ToolAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22),
            const SizedBox(height: 4),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}
