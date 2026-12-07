import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/models/export_options.dart';

class AppSettings extends ChangeNotifier {
  static const _keyLocale = 'settings_locale';
  static const _keyTheme = 'settings_theme';
  static const _keyQuality = 'settings_pdf_quality';
  static const _keyPaper = 'settings_pdf_paper';

  Locale? _locale;
  ThemeMode _themeMode = ThemeMode.system;
  PdfQuality _defaultQuality = PdfQuality.medium;
  PaperSizeOption _defaultPaperSize = PaperSizeOption.a4;

  Locale? get locale => _locale;
  ThemeMode get themeMode => _themeMode;
  PdfQuality get defaultQuality => _defaultQuality;
  PaperSizeOption get defaultPaperSize => _defaultPaperSize;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final localeCode = prefs.getString(_keyLocale);
    if (localeCode == 'vi' || localeCode == 'en') {
      _locale = Locale(localeCode!);
    } else {
      _locale = null;
    }

    final themeStr = prefs.getString(_keyTheme);
    _themeMode = switch (themeStr) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };

    final qualityStr = prefs.getString(_keyQuality);
    _defaultQuality = PdfQuality.values.firstWhere(
      (q) => q.name == qualityStr,
      orElse: () => PdfQuality.medium,
    );

    final paperStr = prefs.getString(_keyPaper);
    _defaultPaperSize = PaperSizeOption.values.firstWhere(
      (p) => p.name == paperStr,
      orElse: () => PaperSizeOption.a4,
    );
    notifyListeners();
  }

  Future<void> setLocale(Locale? locale) async {
    _locale = locale;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (locale == null) {
      await prefs.remove(_keyLocale);
    } else {
      await prefs.setString(_keyLocale, locale.languageCode);
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyTheme, mode.name);
  }

  Future<void> setDefaultQuality(PdfQuality quality) async {
    _defaultQuality = quality;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyQuality, quality.name);
  }

  Future<void> setDefaultPaperSize(PaperSizeOption paper) async {
    _defaultPaperSize = paper;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyPaper, paper.name);
  }
}
