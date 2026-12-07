import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../app/app_localizations.dart';
import '../../app/app_settings.dart';
import '../../core/models/scanned_document.dart';
import '../../core/services/document_database.dart';
import '../../core/services/monetization_service.dart';
import '../../core/services/native_scanner_service.dart';
import '../../core/services/pdf_export_service.dart';
import '../editor/scan_review_screen.dart';
import '../settings/settings_screen.dart';
import '../transfer/wifi_transfer_sheet.dart';
import '../viewer/pdf_viewer_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.settings,
    required this.nativeScanner,
    required this.database,
    required this.pdfExportService,
    required this.monetization,
  });

  final AppSettings settings;
  final NativeScannerService nativeScanner;
  final DocumentDatabase database;
  final PdfExportService pdfExportService;
  final MonetizationService monetization;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchController = TextEditingController();
  List<ScannedDocument> _documents = [];
  bool _loading = true;
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void initState() {
    super.initState();
    _loadDocuments();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDocuments() async {
    final docs = await widget.database.getAll(query: _searchController.text);
    if (!mounted) return;
    setState(() {
      _documents = docs;
      _loading = false;
    });
  }

  Future<void> _startCameraScan() async {
    final l10n = AppLocalizations.of(context);
    try {
      final pages = await widget.nativeScanner.scanDocument(
        pageLimit: 50,
        allowGalleryImport: true,
      );
      if (pages.isEmpty || !mounted) return;
      await _openReview(pages);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.t('scanError')}: $e')),
      );
    }
  }

  Future<void> _importFromGallery() async {
    final picker = ImagePicker();
    final picked = await picker.pickMultiImage(imageQuality: 95);
    if (picked.isEmpty || !mounted) return;

    final cropped = <String>[];
    for (final file in picked) {
      final path = await widget.nativeScanner.detectAndCropGalleryImage(file.path);
      cropped.add(path);
    }
    if (!mounted) return;
    await _openReview(cropped);
  }

  Future<void> _openReview(List<String> imagePaths) async {
    final result = await Navigator.of(context).push<ScannedDocument>(
      MaterialPageRoute(
        builder: (_) => ScanReviewScreen(
          initialImagePaths: imagePaths,
          nativeScanner: widget.nativeScanner,
          pdfExportService: widget.pdfExportService,
          settings: widget.settings,
          monetization: widget.monetization,
        ),
      ),
    );
    if (result != null) {
      await _loadDocuments();
    }
  }

  Future<void> _renameDocument(ScannedDocument doc) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(text: doc.title);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('rename')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(labelText: l10n.t('documentName')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.t('cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: Text(l10n.t('save')),
          ),
        ],
      ),
    );
    if (newName != null && newName.isNotEmpty) {
      await widget.database.rename(doc.id, newName);
      await _loadDocuments();
    }
  }

  Future<void> _deleteDocument(ScannedDocument doc) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.t('deleteConfirmTitle')),
        content: Text(l10n.t('deleteConfirmMsg')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.t('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.t('delete')),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.database.delete(doc);
      await _loadDocuments();
    }
  }

  Future<void> _saveToDevice(ScannedDocument doc) async {
    final l10n = AppLocalizations.of(context);
    try {
      final path = await widget.nativeScanner.saveToDownloads(
        pdfPath: doc.pdfPath,
        displayName: doc.title,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${l10n.t('savedToDeviceMsg')}: $path')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        if (_selectedIds.isEmpty) _selectionMode = false;
      } else {
        _selectedIds.add(id);
        _selectionMode = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        leading: _selectionMode
            ? IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => setState(() {
                  _selectionMode = false;
                  _selectedIds.clear();
                }),
              )
            : null,
        title: Text(
          _selectionMode ? l10n.selectedCount(_selectedIds.length) : l10n.t('appName'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_selectionMode)
            IconButton(
              tooltip: l10n.t('wifiShare'),
              icon: const Icon(Icons.wifi_tethering_rounded),
              onPressed: _selectedIds.isEmpty
                  ? null
                  : () {
                      final selectedDocs =
                          _documents.where((d) => _selectedIds.contains(d.id)).toList();
                      WifiTransferSheet.show(context, documents: selectedDocs);
                    },
            )
          else ...[
            IconButton(
              tooltip: l10n.t('importGallery'),
              icon: const Icon(Icons.photo_library_outlined),
              onPressed: _importFromGallery,
            ),
            IconButton(
              tooltip: l10n.t('settings'),
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => SettingsScreen(settings: widget.settings)),
              ),
            ),
          ],
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => _loadDocuments(),
              decoration: InputDecoration(
                hintText: l10n.t('searchHint'),
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          _loadDocuments();
                        },
                      )
                    : null,
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _documents.isEmpty
                    ? _EmptyState(
                        isSearching: _searchController.text.trim().isNotEmpty,
                        l10n: l10n,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                        itemCount: _documents.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final doc = _documents[index];
                          final isSelected = _selectedIds.contains(doc.id);
                          return _DocumentCard(
                            document: doc,
                            l10n: l10n,
                            selected: isSelected,
                            selectionMode: _selectionMode,
                            onTap: () {
                              if (_selectionMode) {
                                _toggleSelection(doc.id);
                              } else {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PdfViewerScreen(
                                      document: doc,
                                      nativeScanner: widget.nativeScanner,
                                    ),
                                  ),
                                );
                              }
                            },
                            onLongPress: () => _toggleSelection(doc.id),
                            onAction: (action) async {
                              switch (action) {
                                case 'share':
                                  await SharePlus.instance.share(
                                    ShareParams(
                                      files: [XFile(doc.pdfPath, mimeType: 'application/pdf')],
                                      subject: doc.title,
                                    ),
                                  );
                                case 'wifi':
                                  if (context.mounted) {
                                    await WifiTransferSheet.show(context, documents: [doc]);
                                  }
                                case 'save':
                                  await _saveToDevice(doc);
                                case 'rename':
                                  await _renameDocument(doc);
                                case 'delete':
                                  await _deleteDocument(doc);
                              }
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startCameraScan,
        icon: const Icon(Icons.document_scanner_rounded),
        label: Text(l10n.t('scanCamera')),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.isSearching,
    required this.l10n,
  });

  final bool isSearching;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isSearching ? Icons.search_off_rounded : Icons.document_scanner_outlined,
              size: 64,
              color: theme.colorScheme.primary.withValues(alpha: 0.65),
            ),
            const SizedBox(height: 16),
            Text(
              isSearching ? l10n.t('noResults') : l10n.t('emptyTitle'),
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            if (!isSearching) ...[
              const SizedBox(height: 8),
              Text(
                l10n.t('emptySubtitle'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.document,
    required this.l10n,
    required this.selected,
    required this.selectionMode,
    required this.onTap,
    required this.onLongPress,
    required this.onAction,
  });

  final ScannedDocument document;
  final AppLocalizations l10n;
  final bool selected;
  final bool selectionMode;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final void Function(String action) onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateText = DateFormat('dd/MM/yyyy • HH:mm').format(document.updatedAt);
    final thumbFile = File(document.thumbnailPath);

    return Card(
      color: selected ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45) : null,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (selectionMode)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Icon(
                    selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: selected ? theme.colorScheme.primary : theme.colorScheme.outline,
                  ),
                ),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 52,
                  height: 68,
                  child: thumbFile.existsSync()
                      ? Image.file(thumbFile, fit: BoxFit.cover)
                      : Container(
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Icon(Icons.picture_as_pdf_rounded),
                        ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      document.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${l10n.pagesCount(document.pageCount)} • ${document.formattedSize}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      dateText,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                  ],
                ),
              ),
              if (!selectionMode)
                PopupMenuButton<String>(
                  onSelected: onAction,
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'share', child: Text(l10n.t('share'))),
                    PopupMenuItem(value: 'wifi', child: Text(l10n.t('wifiShare'))),
                    PopupMenuItem(value: 'save', child: Text(l10n.t('saveToDevice'))),
                    PopupMenuItem(value: 'rename', child: Text(l10n.t('rename'))),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        l10n.t('delete'),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
