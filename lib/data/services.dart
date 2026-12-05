import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'local_db.dart';
import 'models.dart';
import 'repo.dart';
import 'settings.dart';
import 'sync_service.dart';

/// Uygulamanın ortak parçaları: yerel veritabanı, ayarlar, bulut bağlantısı.
class Services extends ChangeNotifier {
  Services._(this.db, this.settings, this.sync, this.fileDir) : repo = Repo(db);

  final LocalDb db;
  final AppSettings settings;
  final SyncService sync;
  final String fileDir;
  final Repo repo;

  bool _cloudReady = false;
  StreamSubscription<AuthState>? _authSub;

  static Future<Services> init() async {
    final support = await getApplicationSupportDirectory();
    await support.create(recursive: true);
    final fileDir = p.join(support.path, 'dosyalar');
    await Directory(fileDir).create(recursive: true);
    final db = await LocalDb.open(p.join(support.path, 'is_takip.db'));
    final settings = await AppSettings.load();
    final s = Services._(
      db,
      settings,
      SyncService(db, fileDir: fileDir),
      fileDir,
    );
    // Süresi dolan çöpler (bulut olmadan kullanılıyorsa burada temizlenir).
    try {
      await db.purgeExpired();
    } catch (_) {}
    if (settings.isCloudConfigured) {
      try {
        await s._initSupabase(settings.supabaseUrl, settings.supabaseKey);
      } catch (e) {
        debugPrint('Supabase başlatılamadı: $e');
      }
    }
    return s;
  }

  bool get cloudReady => _cloudReady;
  SupabaseClient? get client => _cloudReady ? Supabase.instance.client : null;
  Session? get session => client?.auth.currentSession;
  String? get userEmail => session?.user.email;

  String? get userId => session?.user.id;

  /// Giriş yapan kişinin üye kaydı.
  Member? me;

  /// Kayıtlara "kim yaptı" olarak yazılan ad.
  String get authorName {
    if (me != null && me!.name.isNotEmpty) return me!.name;
    final e = userEmail;
    if (e == null) return '';
    return e.split('@').first;
  }

  /// Giriş yapınca üye kaydını oluşturur ya da son görülme zamanını yazar.
  Future<void> _ensureMember() async {
    final id = userId, email = userEmail;
    if (id == null || email == null) return;
    final rec = await db.get(id);
    final m = rec == null || rec.deleted
        ? Member.create(id, email)
        : Member(rec);
    m.rec.deleted = false;
    final last = m.lastSeen;
    if (rec == null ||
        last == null ||
        DateTime.now().difference(last) > const Duration(hours: 1)) {
      m.lastSeen = DateTime.now();
      await db.save(m.rec);
    }
    me = m;
    notifyListeners();
  }

  Future<void> saveMe(Member m) async {
    await db.save(m.rec);
    me = m;
    notifyListeners();
  }

  /// Bulut kurulu değilse ve kullanıcı "yalnız bu cihaz" demediyse kurulum
  /// ekranı gösterilir.
  bool get needsSetup =>
      !settings.isCloudConfigured && !settings.localOnlyChosen;
  bool get needsLogin => settings.isCloudConfigured && session == null;

  Future<void> _initSupabase(String url, String key) async {
    if (_cloudReady) {
      sync.stop();
      await _authSub?.cancel();
      await Supabase.instance.dispose();
      _cloudReady = false;
    }
    await Supabase.initialize(url: url, publishableKey: key);
    _cloudReady = true;
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((_) {
      _updateSync();
      notifyListeners();
    });
    _updateSync();
  }

  void _updateSync() {
    final c = client;
    if (c != null && c.auth.currentSession != null) {
      if (me == null || me!.id != c.auth.currentSession!.user.id) {
        _ensureMember();
      }
      if (sync.state == SyncState.off)
        sync.start(
          SupabaseRemoteStore(
            c,
            url: settings.supabaseUrl,
            key: settings.supabaseKey,
          ),
        );
    } else {
      sync.stop();
    }
  }

  /// Bulut bilgilerini dener ve kaydeder. Hata varsa açıklamasını döndürür.
  Future<String?> connectCloud(String url, String key) async {
    url = url.trim();
    key = key.trim();
    if (url.endsWith('/')) url = url.substring(0, url.length - 1);
    if (!url.startsWith('https://')) {
      return 'Adres https:// ile başlamalı (ör. https://abcd.supabase.co).';
    }
    if (key.isEmpty) return 'Anahtar boş olamaz.';
    try {
      await _initSupabase(url, key);
      await Supabase.instance.client.from('records').select('id').limit(1);
    } on PostgrestException catch (e) {
      // 42501: tablo var ama giriş yapmadan okunamıyor. Bu beklenen durum,
      // giriş sonrası çalışır.
      if (e.code == '42501' || e.message.contains('permission denied')) {
        final changed = url != settings.supabaseUrl;
        await settings.saveCloud(url, key);
        if (changed) await db.resetSyncState();
        notifyListeners();
        return null;
      }
      if (e.code == '42P01' ||
          e.code == 'PGRST205' ||
          e.message.contains('does not exist') ||
          e.message.contains('Could not find')) {
        return 'Bağlantı kuruldu ama "records" tablosu yok. Rehberdeki SQL '
            'kodunu Supabase\'de çalıştırdığından emin ol.';
      }
      if (e.code == '401' || e.message.contains('Invalid API key')) {
        return 'Anahtar hatalı görünüyor. "Publishable key" değerini kopyala.';
      }
      return 'Supabase hatası: ${e.message}';
    } catch (e) {
      return 'Bağlanılamadı. Adresi ve internet bağlantısını kontrol et.\n($e)';
    }
    final changed = url != settings.supabaseUrl;
    await settings.saveCloud(url, key);
    if (changed) await db.resetSyncState();
    notifyListeners();
    return null;
  }

  Future<String?> signIn(String email, String password) async {
    final c = client;
    if (c == null) return 'Önce bulut ayarlarını gir.';
    try {
      await c.auth.signInWithPassword(email: email.trim(), password: password);
      _updateSync();
      notifyListeners();
      return null;
    } on AuthException catch (e) {
      if (e.message.contains('Invalid login')) {
        return 'E-posta veya şifre hatalı.';
      }
      return e.message;
    } catch (e) {
      return 'Giriş yapılamadı. İnternet bağlantını kontrol et.';
    }
  }

  Future<void> signOut() async {
    sync.stop();
    me = null;
    try {
      await client?.auth.signOut();
    } catch (_) {}
    notifyListeners();
  }

  Future<void> chooseLocalOnly() async {
    await settings.setLocalOnly(true);
    notifyListeners();
  }

  Future<void> disconnectCloud() async {
    await signOut();
    await settings.clearCloud();
    await settings.setLocalOnly(true);
    notifyListeners();
  }
}
