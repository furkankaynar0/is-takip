import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'record.dart';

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
        version: 2,
        onCreate: (db, version) async => _createV2(db),
        onUpgrade: (db, oldV, newV) async {
          if (oldV < 2) await _migrateV1toV2(db);
        },
      ),
    );
    return LocalDb._(db);
  }

  static Future<void> _createV2(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE records (
        tbl TEXT NOT NULL,
        id TEXT PRIMARY KEY,
        data TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        deleted INTEGER NOT NULL DEFAULT 0,
        dirty INTEGER NOT NULL DEFAULT 1
      )''');
    await db.execute('CREATE INDEX records_tbl ON records (tbl)');
    await db.execute('''
      CREATE TABLE files (
        id TEXT PRIMARY KEY,
        owner_id TEXT NOT NULL,
        name TEXT NOT NULL,
        local_path TEXT,
        remote_path TEXT
      )''');
    await db.execute('CREATE INDEX files_owner ON files (owner_id)');
    await db.execute(
        'CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT)');
  }

  /// İlk sürümdeki iş ve fotoğraf tablolarını yeni genel yapıya taşır.
  static Future<void> _migrateV1toV2(Database db) async {
    await db.transaction((txn) async {
      await _createV2(txn);
      for (final r in await txn.query('jobs')) {
        final data = <String, dynamic>{
          'customer_name': r['customer_name'] ?? '',
          'phone': r['phone'] ?? '',
          'description': r['description'] ?? '',
          'received_at': r['received_at'],
          'due_at': r['due_at'],
          'status': r['status'],
          'price': r['price'],
          'assignee': r['assignee'] ?? '',
          'files': ((r['photos'] as String?) ?? '')
              .split('\n')
              .where((e) => e.isNotEmpty)
              .toList(),
        };
        await txn.insert('records', {
          'tbl': Tables.jobs,
          'id': r['id'],
          'data': jsonEncode(data),
          'updated_at': r['updated_at'],
          'deleted': r['deleted'],
          'dirty': 1,
        });
      }
      for (final r in await txn.query('photos')) {
        final local = r['local_path'] as String?;
        await txn.insert('files', {
          'id': r['id'],
          'owner_id': r['job_id'],
          'name': local != null ? p.basename(local) : '${r['id']}.jpg',
          'local_path': local,
          'remote_path': r['remote_path'],
        });
      }
      await txn.execute('DROP TABLE jobs');
      await txn.execute('DROP TABLE photos');
      await txn.delete('meta', where: "key = 'last_pull'");
    });
  }

  Future<void> close() => _db.close();

  /// Ekranların yeniden yüklenmesini ister.
  void changed() => notifyListeners();

  // ---------------- Kayıtlar ----------------

  static Rec _fromRow(Map<String, Object?> r) => Rec(
        table: r['tbl'] as String,
        id: r['id'] as String,
        data: Map<String, dynamic>.from(jsonDecode(r['data'] as String) as Map),
        updatedAt: DateTime.parse(r['updated_at'] as String).toLocal(),
        deleted: (r['deleted'] as int) == 1,
        dirty: (r['dirty'] as int) == 1,
      );

  static Map<String, Object?> _toRow(Rec r) => {
        'tbl': r.table,
        'id': r.id,
        'data': jsonEncode(r.data),
        'updated_at': r.updatedAt.toUtc().toIso8601String(),
        'deleted': r.deleted ? 1 : 0,
        'dirty': r.dirty ? 1 : 0,
      };

  Future<List<Rec>> all(String table) async {
    final rows = await _db
        .query('records', where: 'tbl = ? AND deleted = 0', whereArgs: [table]);
    return rows.map(_fromRow).toList();
  }

  Future<Rec?> get(String id) async {
    final rows = await _db.query('records', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  /// Kullanıcının yaptığı bir değişikliği kaydeder ve gönderilmek üzere
  /// işaretler.
  Future<void> save(Rec rec) async {
    rec.updatedAt = DateTime.now();
    rec.dirty = true;
    final paths = await _remoteFilePaths(rec.id);
    if (paths.isNotEmpty || rec.data.containsKey('files')) rec.files = paths;
    await _db.insert('records', _toRow(rec),
        conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  Future<void> delete(Rec rec) async {
    rec.deleted = true;
    await save(rec);
  }

  Future<List<Rec>> dirtyRecords() async {
    final rows = await _db.query('records', where: 'dirty = 1');
    return rows.map(_fromRow).toList();
  }

  /// Gönderim başarılı olduktan sonra çağrılır. Gönderim sırasında kayıt
  /// yeniden düzenlendiyse (updated_at değiştiyse) işaret kalır.
  Future<void> markClean(Rec sent) async {
    await _db.update('records', {'dirty': 0},
        where: 'id = ? AND updated_at = ?',
        whereArgs: [sent.id, sent.updatedAt.toUtc().toIso8601String()]);
  }

  /// Buluttan gelen bir kaydı yerelle birleştirir: son değiştirilen kazanır.
  Future<void> mergeRemote(Rec remote) async {
    final local = await get(remote.id);
    if (local != null &&
        local.dirty &&
        !local.updatedAt.isBefore(remote.updatedAt)) {
      return; // yerel değişiklik daha yeni, o gönderilecek
    }

    await _db.transaction((txn) async {
      final rows = await txn
          .query('files', where: 'owner_id = ?', whereArgs: [remote.id]);
      final localFiles = rows.map(Attachment.fromMap).toList();
      final remoteFiles = remote.files;
      var hasPending = false;
      for (final f in localFiles) {
        if (f.remotePath == null) {
          hasPending = true; // henüz yüklenmemiş, koru
        } else if (!remoteFiles.contains(f.remotePath)) {
          await txn.delete('files', where: 'id = ?', whereArgs: [f.id]);
          _deleteFile(f.localPath);
        }
      }
      final known = localFiles.map((e) => e.remotePath).toSet();
      for (final path in remoteFiles) {
        if (known.contains(path)) continue;
        final (id, name) = Attachment.parseRemote(path);
        await txn.insert(
            'files',
            Attachment(id: id, ownerId: remote.id, name: name, remotePath: path)
                .toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      remote.dirty = hasPending;
      await txn.insert('records', _toRow(remote),
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
    notifyListeners();
  }

  // ---------------- Dosyalar ----------------

  Future<List<Attachment>> filesOf(String ownerId) async {
    final rows = await _db.query('files',
        where: 'owner_id = ?', whereArgs: [ownerId], orderBy: 'rowid');
    return rows.map(Attachment.fromMap).toList();
  }

  Future<Map<String, int>> fileCounts() async => {
        for (final r in await _db.rawQuery(
            'SELECT owner_id, COUNT(*) AS n FROM files GROUP BY owner_id'))
          r['owner_id'] as String: r['n'] as int,
      };

  Future<void> addFile(Attachment f) async {
    await _db.insert('files', f.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
    notifyListeners();
  }

  Future<void> removeFile(Attachment f) async {
    await _db.delete('files', where: 'id = ?', whereArgs: [f.id]);
    _deleteFile(f.localPath);
    notifyListeners();
  }

  Future<void> updateFile(Attachment f) async {
    await _db.update('files', f.toMap(), where: 'id = ?', whereArgs: [f.id]);
  }

  Future<List<Attachment>> filesToUpload(String ownerId) async {
    final rows = await _db.query('files',
        where:
            'owner_id = ? AND remote_path IS NULL AND local_path IS NOT NULL',
        whereArgs: [ownerId]);
    return rows.map(Attachment.fromMap).toList();
  }

  Future<List<Attachment>> filesToDownload() async {
    final rows = await _db.query('files',
        where: 'local_path IS NULL AND remote_path IS NOT NULL');
    return rows.map(Attachment.fromMap).toList();
  }

  /// Dosyalar yüklendikten sonra kaydın bulut dosya listesini günceller.
  Future<void> refreshFileList(Rec rec) async {
    final paths = await _remoteFilePaths(rec.id);
    if (paths.isEmpty && !rec.data.containsKey('files')) return;
    rec.files = paths;
    await _db.update('records', {'data': jsonEncode(rec.data)},
        where: 'id = ?', whereArgs: [rec.id]);
  }

  Future<List<String>> _remoteFilePaths(String ownerId) async {
    final rows = await _db.query('files',
        columns: ['remote_path'],
        where: 'owner_id = ? AND remote_path IS NOT NULL',
        whereArgs: [ownerId],
        orderBy: 'rowid');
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

  /// Başka bir buluta bağlanınca eşitleme baştan yapılsın.
  Future<void> resetSyncState() async {
    await _db.delete('meta', where: "key = 'last_pull'");
    await _db.update('records', {'dirty': 1});
    await _db.update('files', {'remote_path': null},
        where: 'local_path IS NOT NULL');
    notifyListeners();
  }
}
