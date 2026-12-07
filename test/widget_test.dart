import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:docsnap/app/app_localizations.dart';
import 'package:docsnap/app/app_settings.dart';
import 'package:docsnap/core/models/export_options.dart';
import 'package:docsnap/core/models/scanned_document.dart';
import 'package:docsnap/features/settings/settings_screen.dart';

void main() {
  test('ScannedDocument serializes and formats size accurately', () {
    final now = DateTime(2026, 12, 7, 16, 30);
    final doc = ScannedDocument(
      id: 'doc_1',
      title: 'HopDong_2026',
      pdfPath: '/app/pdfs/doc_1.pdf',
      thumbnailPath: '/app/thumbs/doc_1.jpg',
      pageCount: 4,
      sizeBytes: 1572864,
      createdAt: now,
      updatedAt: now,
    );

    final restored = ScannedDocument.fromMap(doc.toMap());
    expect(restored.id, 'doc_1');
    expect(restored.title, 'HopDong_2026');
    expect(restored.pageCount, 4);
    expect(restored.formattedSize, '1.50 MB');
  });

  test('AppLocalizations returns VI and EN strings', () {
    final vi = AppLocalizations(const Locale('vi'));
    final en = AppLocalizations(const Locale('en'));

    expect(vi.t('scanCamera'), 'Quét tài liệu');
    expect(en.t('scanCamera'), 'Scan Document');
    expect(vi.pagesCount(3), '3 trang');
    expect(en.pagesCount(1), '1 page');
    expect(en.pagesCount(3), '3 pages');
  });

  test('ExportOptions quality presets scale dimension and JPEG quality', () {
    expect(PdfQuality.low.maxDimension, lessThan(PdfQuality.medium.maxDimension));
    expect(PdfQuality.medium.maxDimension, lessThan(PdfQuality.high.maxDimension));
    expect(PdfQuality.high.jpegQuality, greaterThan(PdfQuality.low.jpegQuality));
  });

  testWidgets('SettingsScreen renders language, theme, and privacy badge', (tester) async {
    final settings = AppSettings();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('vi'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: SettingsScreen(settings: settings),
      ),
    );

    expect(find.text('Cài đặt'), findsOneWidget);
    expect(find.text('100% Offline • Không thu thập dữ liệu'), findsOneWidget);
  });
}
