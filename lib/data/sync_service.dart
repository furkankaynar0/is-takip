import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'record.dart';
import 'local_db.dart';

/// Bulutla konuşan kısım. Testlerde sahtesiyle değiştirilebilsin diye ayrı.
abstract class RemoteStore {
  /// [since] zamanından (sunucu saati) sonra değişen kayıtlar ve bunların en
  /// yeni sunucu zamanı.
  Future<(List<Rec>, DateTime?)> changedSince(DateTime? since);

  /// Kaydı gönderir ve sunucuda SAKLANAN halini döndürür. Sunucu daha yeni bir
  /// sürümü olduğu için göndereni reddettiyse dönen kaydın zamanı farklıdır.
  Future<Rec?> upsert(Rec rec);

  /// Sunucunun şimdiki saati (saat farkını ölçmek için); bilinmiyorsa null.
  Future<DateTime?> currentTime();
  Future<void> uploadFile(String remotePath, Uint8List bytes);
  Future<Uint8List> downloadFile(String remotePath);
  Future<void> deleteRecords(List<String> ids);
  Future<void> deleteFiles(List<String> paths);
}

class SupabaseRemoteStore implements RemoteStore {
  SupabaseRemoteStore(this.client, {required this.url, required this.key});

  final SupabaseClient client;
  final String url;
  final String key;
  static const bucket = 'files';

  @override
  Future<(List<Rec>, DateTime?)> changedSince(DateTime? since) async {
    final result = <Rec>[];
    DateTime? newest;
    const pageSize = 500;
    var from = 0;
    while (true) {
      var q = client.from('records').select();
      if (since != null) {
        q = q.gt('server_updated_at', since.toUtc().toIso8601String());
      }
      final rows = await q
          .order('server_updated_at')
          .range(from, from + pageSize - 1);
      for (final r in rows) {
        result.add(Rec.fromRemote(r));
        final t = DateTime.parse(r['server_updated_at'] as String);
        if (newest == null || t.isAfter(newest)) newest = t;
      }
      if (rows.length < pageSize) break;
      from += pageSize;
    }
    return (result, newest);
  }

  @override
  Future<Rec?> upsert(Rec rec) async {
    final rows = await client.from('records').upsert(rec.toRemote()).select();
    if (rows.isEmpty) return null;
    return Rec.fromRemote(rows.first);
  }

  @override
  Future<DateTime?> currentTime() async {
    try {
      final base = Uri.parse(url);
      final t0 = DateTime.now();
      final res = await http
          .get(base.replace(path: '/'), headers: {'apikey': key})
          .timeout(const Duration(seconds: 10));
      final t1 = DateTime.now();
      final date = res.headers['date'];
      if (date == null) return null;
      // Date başlığı saniye hassasiyetinde; gecikmenin yarısını ve yarım
      // saniyeyi ekleyerek şimdiki sunucu zamanını kestir.
      final server = HttpDate.parse(date);
      return server.add(
        const Duration(milliseconds: 500) + t1.difference(t0) ~/ 2,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> uploadFile(String remotePath, Uint8List bytes) async {
    await client.storage
        .from(bucket)
        .uploadBinary(
          remotePath,
          bytes,
          fileOptions: const FileOptions(upsert: true),
        );
  }

  @override
  Future<void> deleteRecords(List<String> ids) async {
    if (ids.isEmpty) return;
    await client.from('records').delete().inFilter('id', ids);
  }

  @override
  Future<void> deleteFiles(List<String> paths) async {
    if (paths.isEmpty) return;
    await client.storage.from(bucket).remove(paths);
  }

  @override
  Future<Uint8List> downloadFile(String remotePath) =>
      client.storage.from(bucket).download(remotePath);
}

enum SyncState { off, idle, syncing, offline, error }

/// Yerel veritabanını bulutla eşitler: önce sunucudaki yenilikleri alır, sonra
/// cihazdaki değişiklikleri gönderir. Dakikada bir, internet gelince ve her
/// değişiklikten kısa süre sonra kendiliğinden çalışır.
class SyncService extends ChangeNotifier {
  SyncService(this.db, {required this.fileDir});

  final LocalDb db;
  final String fileDir;

  RemoteStore? _remote;
  Timer? _timer;
  Timer? _debounce;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  bool _running = false;
  bool _again = false;

  SyncState state = SyncState.off;
  String? lastError;
  DateTime? lastSyncAt;

  /// Son görülen sunucu zamanından biraz geriden almak, aynı anda yazılan
  /// kayıtların kaçmamasını sağlar. Birleştirme tekrarlara karşı güvenli.
  static const _overlap = Duration(minutes: 2);

  Duration _interval = const Duration(seconds: 10);

  /// Mesajlar ekranı açıkken daha sık eşitler.
  void setFastMode(bool fast) {
    final want = Duration(seconds: fast ? 3 : 10);
    if (want == _interval) return;
    _interval = want;
    if (_remote != null) {
      _timer?.cancel();
      _timer = Timer.periodic(_interval, (_) => syncNow());
      if (fast) syncNow();
    }
  }

  void start(RemoteStore remote) {
    stop();
    _remote = remote;
    state = SyncState.idle;
    db.addListener(_onLocalChange);
    _timer = Timer.periodic(_interval, (_) => syncNow());
    try {
      _connSub = Connectivity().onConnectivityChanged.listen((r) {
        if (!r.contains(ConnectivityResult.none)) syncNow();
      });
    } catch (_) {}
    notifyListeners();
    syncNow();
  }

  void stop() {
    _timer?.cancel();
    _debounce?.cancel();
    _connSub?.cancel();
    _connSub = null;
    db.removeListener(_onLocalChange);
    _remote = null;
    state = SyncState.off;
    notifyListeners();
  }

  void _onLocalChange() {
    if (_running) return; // kendi yazdıklarımız
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 800), syncNow);
  }

  Future<void> syncNow() async {
    final remote = _remote;
    if (remote == null) return;
    if (_running) {
      _again = true;
      return;
    }
    _running = true;
    state = SyncState.syncing;
    notifyListeners();
    try {
      do {
        _again = false;
        await runOnce(remote);
      } while (_again);
      state = SyncState.idle;
      lastError = null;
      lastSyncAt = DateTime.now();
    } on SocketException {
      state = SyncState.offline;
    } on AuthException catch (e) {
      state = SyncState.error;
      lastError = 'Oturum hatası: ${e.message}';
    } on PostgrestException catch (e) {
      state = SyncState.error;
      lastError = 'Veritabanı hatası: ${e.message}';
    } catch (e) {
      final text = e.toString();
      if (text.contains('SocketException') ||
          text.contains('ClientException') ||
          text.contains('Failed host lookup')) {
        state = SyncState.offline;
      } else {
        state = SyncState.error;
        lastError = text;
      }
    } finally {
      _running = false;
      notifyListeners();
    }
  }

  /// Tek bir eşitleme turu. Testler doğrudan çağırır.
  Future<void> runOnce(RemoteStore remote) async {
    // 0) Saat farkını ölç: kayıtlar sunucu saatine göre damgalansın.
    final serverNow = await remote.currentTime();
    if (serverNow != null) {
      final offset = serverNow.difference(DateTime.now());
      // Birkaç saniyelik farkı yok say (ölçüm payı); gerçek fark varsa uygula.
      db.clockOffset = offset.abs() < const Duration(seconds: 3)
          ? Duration.zero
          : offset;
    }

    // 1) Sunucudaki yenilikleri al.
    final lastPullText = await db.getMeta('last_pull');
    final since = lastPullText == null
        ? null
        : DateTime.parse(lastPullText).subtract(_overlap);
    final (changed, newest) = await remote.changedSince(since);
    for (final rec in changed) {
      await db.mergeRemote(rec);
    }
    if (newest != null) {
      await db.setMeta('last_pull', newest.toUtc().toIso8601String());
    }

    // 2) Cihazdaki değişiklikleri gönder (önce dosyalar).
    for (final rec in await db.dirtyRecords()) {
      for (final f in await db.filesToUpload(rec.id)) {
        final file = File(f.localPath!);
        if (!file.existsSync()) {
          await db.removeFile(f);
          continue;
        }
        var path = Attachment.remotePathFor(rec.id, f.id, f.name);
        var bytes = await file.readAsBytes();
        // Yer kazanmak için sıkıştır (yalnız gerçekten küçülüyorsa).
        if (!f.isImage && bytes.length > 1024) {
          final gz = Uint8List.fromList(gzip.encode(bytes));
          if (gz.length < bytes.length * 0.9) {
            bytes = gz;
            path = '$path.gz';
          }
        }
        await remote.uploadFile(path, bytes);
        f.remotePath = path;
        await db.updateFile(f);
      }
      await db.refreshFileList(rec);
      await _push(remote, rec);
    }

    // 3) Çöp kutusundan kalıcı silinenleri buluttan da sil.
    await db.purgeExpired();
    final recDel = await db.pendingRecordDeletes();
    if (recDel.isNotEmpty) {
      await remote.deleteRecords(recDel);
      await db.clearRecordDeletes(recDel);
    }
    final fileDel = await db.pendingStorageDeletes();
    if (fileDel.isNotEmpty) {
      try {
        await remote.deleteFiles(fileDel);
      } on StorageException {
        // zaten silinmiş olabilir
      }
      await db.clearStorageDeletes(fileDel);
    }
    // Süresi dolup bu turda silinen kayıtların değişen dosya listelerini gönder.
    for (final rec in await db.dirtyRecords()) {
      await _push(remote, rec);
    }

    // 4) Başka cihazlardan gelen dosyaları indir.
    for (final f in await db.filesToDownload()) {
      try {
        var bytes = await remote.downloadFile(f.remotePath!);
        if (f.remotePath!.endsWith('.gz')) {
          bytes = Uint8List.fromList(gzip.decode(bytes));
        }
        final file = File(p.join(fileDir, f.id, safeFileName(f.name)));
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes);
        f.localPath = file.path;
        await db.updateFile(f);
      } on StorageException {
        // Silinmiş olabilir; bir sonraki turda tekrar denenir.
      }
    }
    db.changed();
  }

  /// Kaydı gönderir. Sunucu daha yeni bir sürümü olduğu için reddederse:
  /// - sunucudaki zaman gelecekte kalmışsa (başka cihazın saati yanlışmış) bizim
  ///   değişikliğimiz gerçekte sonradır; zamanı ilerletip yeniden göndeririz,
  /// - değilse gerçekten daha yeni bir değişiklik var; onu kabul ederiz.
  Future<void> _push(RemoteStore remote, Rec rec) async {
    var stored = await remote.upsert(rec);
    if (stored != null && _rejected(rec, stored)) {
      if (stored.updatedAt.isAfter(db.now().add(const Duration(seconds: 5)))) {
        await db.restamp(
          rec,
          stored.updatedAt.add(const Duration(milliseconds: 1)),
        );
        stored = await remote.upsert(rec);
      }
      if (stored != null && _rejected(rec, stored)) {
        await db.mergeRemote(stored..dirty = false);
        return;
      }
    }
    await db.markClean(rec);
  }

  static bool _rejected(Rec sent, Rec stored) =>
      stored.updatedAt.difference(sent.updatedAt).abs() >
      const Duration(milliseconds: 2);

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
