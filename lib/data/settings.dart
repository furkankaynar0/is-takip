import 'package:shared_preferences/shared_preferences.dart';

/// Supabase bağlantı bilgileri. Uygulama dosyası bunlar olmadan derlenir;
/// kullanıcı ilk açılışta Ayarlar ekranından girer.
class AppSettings {
  AppSettings(this._prefs);

  final SharedPreferences _prefs;

  static Future<AppSettings> load() async =>
      AppSettings(await SharedPreferences.getInstance());

  String get supabaseUrl => _prefs.getString('supabase_url') ?? '';
  String get supabaseKey => _prefs.getString('supabase_key') ?? '';
  bool get isCloudConfigured => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  /// Bulut kurulmadan yalnız bu cihazda kullanmayı seçti mi?
  bool get localOnlyChosen => _prefs.getBool('local_only') ?? false;

  Future<void> setLocalOnly(bool v) => _prefs.setBool('local_only', v);

  Future<void> saveCloud(String url, String key) async {
    await _prefs.setString('supabase_url', url.trim());
    await _prefs.setString('supabase_key', key.trim());
  }

  Future<void> clearCloud() async {
    await _prefs.remove('supabase_url');
    await _prefs.remove('supabase_key');
  }
}
