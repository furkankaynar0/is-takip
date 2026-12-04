import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'job.dart';
import 'local_db.dart';

/// Bulutla konuşan kısım. Testlerde sahtesiyle değiştirilebilsin diye ayrı.
abstract class RemoteStore {
  /// [since] zamanından (sunucu saati) sonra değişen işler ve bunların en
  /// yeni sunucu zamanı.
  Future<(List<Job>, DateTime?)> changedSince(DateTime? since);
  Future<void> upsert(Job job);
  Future<void> uploadPhoto(String remotePath, Uint8List bytes);
  Future<Uint8List> downloadPhoto(String remotePath);
}

class SupabaseRemoteStore implements RemoteStore {
  SupabaseRemoteStore(this.client);

  final SupabaseClient client;
  static const bucket = 'photos';

  @override
  Future<(List<Job>, DateTime?)> changedSince(DateTime? since) async {
    final result = <Job>[];
    DateTime? newest;
    const pageSize = 500;
    var from = 0;
    while (true) {
      var q = client.from('jobs').select();
      if (since != null) {
        q = q.gt('server_updated_at', since.toUtc().toIso8601String());
      }
      final rows = await q
          .order('server_updated_at')
          .range(from, from + pageSize - 1);
      for (final r in rows) {
        result.add(Job.fromRemote(r));
        final t = DateTime.parse(r['server_updated_at'] as String);
        if (newest == null || t.isAfter(newest)) newest = t;
      }
      if (rows.length < pageSize) break;
      from += pageSize;
    }
    return (result, newest);
  }

  @override
  Future<void> upsert(Job job) async {
    await client.from('jobs').upsert(job.toRemote());
  }

  @override
  Future<void> uploadPhoto(String remotePath, Uint8List bytes) async {
    await client.storage.from(bucket).uploadBinary(remotePath, bytes,
        fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
  }

  @override
  Future<Uint8List> downloadPhoto(String remotePath) =>
      client.storage.from(bucket).download(remotePath);
}

enum SyncState { off, idle, syncing, offline, error }

/// Yerel veritabanını bulutla eşitler: önce sunucudaki yenilikleri alır, sonra
/// cihazdaki değişiklikleri gönderir. Dakikada bir, internet gelince ve her
/// değişiklikten kısa süre sonra kendiliğinden çalışır.
class SyncService extends ChangeNotifier {
  SyncService(this.db, {required this.photoDir});

  final LocalDb db;
  final String photoDir;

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

  void start(RemoteStore remote) {
    stop();
    _remote = remote;
    state = SyncState.idle;
    db.addListener(_onLocalChange);
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => syncNow());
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
    _debounce = Timer(const Duration(seconds: 2), syncNow);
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
    // 1) Sunucudaki yenilikleri al.
    final lastPullText = await db.getMeta('last_pull');
    final since = lastPullText == null
        ? null
        : DateTime.parse(lastPullText).subtract(_overlap);
    final (changed, newest) = await remote.changedSince(since);
    for (final job in changed) {
      await db.mergeRemote(job);
    }
    if (newest != null) {
      await db.setMeta('last_pull', newest.toUtc().toIso8601String());
    }

    // 2) Cihazdaki değişiklikleri gönder (önce fotoğraflar).
    for (final job in await db.dirtyJobs()) {
      for (final photo in await db.photosToUpload(job.id)) {
        final file = File(photo.localPath!);
        if (!file.existsSync()) {
          await db.removePhoto(photo);
          continue;
        }
        final path = '${job.id}/${photo.id}.jpg';
        await remote.uploadPhoto(path, await file.readAsBytes());
        photo.remotePath = path;
        await db.updatePhoto(photo);
      }
      await db.refreshPhotoList(job);
      await remote.upsert(job);
      await db.markClean(job);
    }

    // 3) Başka cihazlardan gelen fotoğrafları indir.
    for (final photo in await db.photosToDownload()) {
      try {
        final bytes = await remote.downloadPhoto(photo.remotePath!);
        final file = File(p.join(photoDir, '${photo.id}.jpg'));
        await file.parent.create(recursive: true);
        await file.writeAsBytes(bytes);
        photo.localPath = file.path;
        await db.updatePhoto(photo);
      } on StorageException {
        // Silinmiş olabilir; bir sonraki turda tekrar denenir.
      }
    }
    db.changed();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
