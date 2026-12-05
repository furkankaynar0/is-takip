import 'package:flutter/widgets.dart' show ValueNotifier;
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

/// Supabase bağlantı bilgileri. Uygulama dosyası bunlar olmadan derlenir;
/// kullanıcı ilk açılışta Ayarlar ekranından girer.
class AppSettings {
  AppSettings(this._prefs)
    : themeMode = ValueNotifier(_parseTheme(_prefs.getString('theme')));

  final SharedPreferences _prefs;

  /// Açık, koyu ya da cihazın ayarına uyan tema.
  final ValueNotifier<ThemeMode> themeMode;

  static ThemeMode _parseTheme(String? v) => switch (v) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode.value = mode;
    await _prefs.setString('theme', mode.name);
  }

  static Future<AppSettings> load() async =>
      AppSettings(await SharedPreferences.getInstance());

  String get supabaseUrl => _prefs.getString('supabase_url') ?? '';
  String get supabaseKey => _prefs.getString('supabase_key') ?? '';
  bool get isCloudConfigured =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  /// Bulut kurulmadan yalnız bu cihazda kullanmayı seçti mi?
  bool get localOnlyChosen => _prefs.getBool('local_only') ?? false;

  Future<void> setLocalOnly(bool v) => _prefs.setBool('local_only', v);

  /// Mesajlarda en son okunan zaman (okunmamış sayısı için).
  DateTime get lastRead =>
      DateTime.tryParse(_prefs.getString('last_read') ?? '') ?? DateTime(2000);

  Future<void> setLastRead(DateTime t) async {
    if (!t.isAfter(lastRead)) return;
    await _prefs.setString('last_read', t.toIso8601String());
  }

  /// Bu cihazı kullanan kişinin adı: yeni işlerde "kaydeden" olarak yazılır.
  String get userName => _prefs.getString('user_name') ?? '';
  Future<void> setUserName(String v) => _prefs.setString('user_name', v.trim());

  Future<void> saveCloud(String url, String key) async {
    await _prefs.setString('supabase_url', url.trim());
    await _prefs.setString('supabase_key', key.trim());
  }

  Future<void> clearCloud() async {
    await _prefs.remove('supabase_url');
    await _prefs.remove('supabase_key');
  }
}
