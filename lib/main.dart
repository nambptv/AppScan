import 'package:material_ui/material_ui.dart';
import 'app/app_localizations.dart';
import 'app/app_settings.dart';
import 'app/app_theme.dart';
import 'core/services/document_database.dart';
import 'core/services/monetization_service.dart';
import 'core/services/native_scanner_service.dart';
import 'core/services/pdf_export_service.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final settings = AppSettings();
  await settings.load();

  final monetization = NoOpMonetizationService();
  await monetization.initialize();

  final nativeScanner = NativeScannerService();
  final database = DocumentDatabase();
  final pdfExportService = PdfExportService(
    nativeScanner: nativeScanner,
    database: database,
  );

  runApp(
    DocSnapApp(
      settings: settings,
      nativeScanner: nativeScanner,
      database: database,
      pdfExportService: pdfExportService,
      monetization: monetization,
    ),
  );
}

class DocSnapApp extends StatelessWidget {
  const DocSnapApp({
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
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return MaterialApp(
          title: 'DocSnap',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: settings.themeMode,
          locale: settings.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: HomeScreen(
            settings: settings,
            nativeScanner: nativeScanner,
            database: database,
            pdfExportService: pdfExportService,
            monetization: monetization,
          ),
        );
      },
    );
  }
}
