import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'job.dart';

/// Cihazdaki veritabanı. Uygulama her zaman buradan okur ve buraya yazar;
/// senkron servisi arka planda bulutla eşitler. Böylece internet yokken de
/// her şey çalışır.
class LocalDb extends ChangeNotifier {
  LocalDb._(this._db);

  final Database _db;

  static Future<LocalDb> open(String path) async {
    sqfliteFfiInit();
    final db = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE jobs (
              id TEXT PRIMARY KEY,
              customer_name TEXT,
              phone TEXT,
              description TEXT,
              received_at TEXT NOT NULL,
              due_at TEXT,
              status TEXT,
              price REAL,
              assignee TEXT,
              photos TEXT,
              updated_at TEXT NOT NULL,
              deleted INTEGER NOT NULL DEFAULT 0,
              dirty INTEGER NOT NULL DEFAULT 1
            )''');
          await db.execute('''
            CREATE TABLE photos (
              id TEXT PRIMARY KEY,
              job_id TEXT NOT NULL,
              local_path TEXT,
              remote_path TEXT
            )''');
          await db.execute(
              'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
        },
      ),
    );
    return LocalDb._(db);
  }

  Future<void> close() => _db.close();

  /// Ekranların yeniden yüklenmesini ister.
  void changed() => notifyListeners();

  // ---------------- İşler ----------------

  Future<List<Job>> allJobs() async {
    final rows = await _db.query('jobs',
        where: 'deleted = 0', orderBy: 'received_at DESC');
    final counts = {
      for (final r in await _db.rawQuery(
          'SELECT job_id, COUNT(*) AS n FROM photos GROUP BY job_id'))
        r['job_id'] as String: r['n'] as int,
    };
    return [
      for (final r in rows)
        Job.fromLocal(r)..photoCount = counts[r['id']] ?? 0,
    ];
  }

  Future<Job?> getJob(String id) async {
    final rows = await _db.query('jobs', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : Job.fromLocal(rows.first);
  }

  /// Kullanıcının yaptığı bir değişikliği kaydeder ve gönderilmek üzere
  /// işaretler.
  Future<void> saveJob(Job job) async {
    job.updatedAt = DateTime.now();
    job.dirty = true;
    job.photos = await _remotePhotoPaths(job.id);
    await _db.insert('jobs', job.toLocal(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  Future<void> deleteJob(Job job) async {
    job.deleted = true;
    await saveJob(job);
  }

  Future<List<Job>> dirtyJobs() async {
    final rows = await _db.query('jobs', where: 'dirty = 1');
    return rows.map(Job.fromLocal).toList();
  }

  /// Gönderim başarılı olduktan sonra çağrılır. Gönderim sırasında iş yeniden
  /// düzenlendiyse (updated_at değiştiyse) işaret kalır, bir sonraki turda
  /// tekrar gönderilir.
  Future<void> markClean(Job sent) async {
    await _db.update('jobs', {'dirty': 0},
        where: 'id = ? AND updated_at = ?',
        whereArgs: [sent.id, sent.updatedAt.toUtc().toIso8601String()]);
  }

  /// Buluttan gelen bir kaydı yerelle birleştirir: son değiştirilen kazanır.
  Future<void> mergeRemote(Job remote) async {
    final local = await getJob(remote.id);
    if (local != null &&
        local.dirty &&
        !local.updatedAt.isBefore(remote.updatedAt)) {
      return; // yerel değişiklik daha yeni, o gönderilecek
    }

    await _db.transaction((txn) async {
      // Fotoğrafları eşitle.
      final photoRows = await txn
          .query('photos', where: 'job_id = ?', whereArgs: [remote.id]);
      final localPhotos = photoRows.map(JobPhoto.fromMap).toList();
      var hasPending = false;
      for (final ph in localPhotos) {
        if (ph.remotePath == null) {
          hasPending = true; // henüz yüklenmemiş, koru
        } else if (!remote.photos.contains(ph.remotePath)) {
          await txn.delete('photos', where: 'id = ?', whereArgs: [ph.id]);
          _deleteFile(ph.localPath);
        }
      }
      final known = localPhotos.map((e) => e.remotePath).toSet();
      for (final path in remote.photos) {
        if (!known.contains(path)) {
          await txn.insert(
              'photos',
              JobPhoto(
                id: p.basenameWithoutExtension(path),
                jobId: remote.id,
                remotePath: path,
              ).toMap(),
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      // Yüklenmeyi bekleyen fotoğraf varsa iş tekrar gönderilmeli.
      remote.dirty = hasPending;
      await txn.insert('jobs', remote.toLocal(),
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
    notifyListeners();
  }

  // ---------------- Fotoğraflar ----------------

  Future<List<JobPhoto>> photosOf(String jobId) async {
    final rows =
        await _db.query('photos', where: 'job_id = ?', whereArgs: [jobId]);
    return rows.map(JobPhoto.fromMap).toList();
  }

  Future<void> addPhoto(JobPhoto photo) async {
    await _db.insert('photos', photo.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  Future<void> removePhoto(JobPhoto photo) async {
    await _db.delete('photos', where: 'id = ?', whereArgs: [photo.id]);
    _deleteFile(photo.localPath);
    notifyListeners();
  }

  Future<void> updatePhoto(JobPhoto photo) async {
    await _db.update('photos', photo.toMap(),
        where: 'id = ?', whereArgs: [photo.id]);
  }

  Future<List<JobPhoto>> photosToUpload(String jobId) async {
    final rows = await _db.query('photos',
        where: 'job_id = ? AND remote_path IS NULL AND local_path IS NOT NULL',
        whereArgs: [jobId]);
    return rows.map(JobPhoto.fromMap).toList();
  }

  Future<List<JobPhoto>> photosToDownload() async {
    final rows = await _db.query('photos',
        where: 'local_path IS NULL AND remote_path IS NOT NULL');
    return rows.map(JobPhoto.fromMap).toList();
  }

  /// Fotoğraflar yüklendikten sonra işin bulut fotoğraf listesini günceller.
  Future<List<String>> refreshPhotoList(Job job) async {
    final paths = await _remotePhotoPaths(job.id);
    await _db.update('jobs', {'photos': paths.join('\n')},
        where: 'id = ?', whereArgs: [job.id]);
    job.photos = paths;
    return paths;
  }

  Future<List<String>> _remotePhotoPaths(String jobId) async {
    final rows = await _db.query('photos',
        columns: ['remote_path'],
        where: 'job_id = ? AND remote_path IS NOT NULL',
        whereArgs: [jobId],
        orderBy: 'remote_path');
    return rows.map((r) => r['remote_path'] as String).toList();
  }

  void _deleteFile(String? path) {
    if (path == null) return;
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  // ---------------- Ayarlar ----------------

  Future<String?> getMeta(String key) async {
    final rows = await _db.query('meta', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setMeta(String key, String? value) async {
    await _db.insert('meta', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Ayarlar değişince (başka bir buluta bağlanınca) eşitleme baştan yapılsın.
  Future<void> resetSyncState() async {
    await _db.delete('meta', where: "key = 'last_pull'");
    await _db.update('jobs', {'dirty': 1});
    await _db.update('photos', {'remote_path': null},
        where: 'local_path IS NOT NULL');
    notifyListeners();
  }
}
