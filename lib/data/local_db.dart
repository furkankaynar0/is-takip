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
        version: 3,
        onCreate: (db, version) async {
          await _createV2(db);
          await _migrateV2toV3(db);
        },
        onUpgrade: (db, oldV, newV) async {
          if (oldV < 2) await _migrateV1toV2(db);
          if (oldV < 3) await _migrateV2toV3(db);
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
      'CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT)',
    );
  }

  /// Silinen dosyalar çöp kutusunda bekler.
  static Future<void> _migrateV2toV3(DatabaseExecutor db) async {
    await db.execute('ALTER TABLE files ADD COLUMN deleted_at TEXT');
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
    final rows = await _db.query(
      'records',
      where: 'tbl = ? AND deleted = 0',
      whereArgs: [table],
    );
    return rows.map(_fromRow).toList();
  }

  Future<Rec?> get(String id) async {
    final rows = await _db.query('records', where: 'id = ?', whereArgs: [id]);
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  /// Kullanıcının yaptığı bir değişikliği kaydeder ve gönderilmek üzere
  /// işaretler.
  /// Cihaz saatinin sunucu saatinden farkı (eşitlemede ölçülür). Aksi halde
  /// saati geri ya da ileri olan cihazın değişiklikleri sunucuda
  /// "eski" sayılıp sessizce reddedilebilir.
  Duration clockOffset = Duration.zero;

  /// Sunucu saatine göre düzeltilmiş şimdiki zaman.
  DateTime now() => DateTime.now().add(clockOffset);

  Future<void> save(Rec rec) async {
    rec.updatedAt = now();
    rec.dirty = true;
    await _applyFileLists(rec);
    await _db.insert(
      'records',
      _toRow(rec),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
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
    await _db.update(
      'records',
      {'dirty': 0},
      where: 'id = ? AND updated_at = ?',
      whereArgs: [sent.id, sent.updatedAt.toUtc().toIso8601String()],
    );
  }

  /// Buluttan gelen bir kaydı yerelle birleştirir: son değiştirilen kazanır.
  /// Gönderim sırasında sunucu reddettiğinde kaydın zamanını değiştirmeden
  /// yeniden yazar (dirty kalır).
  Future<void> restamp(Rec rec, DateTime t) async {
    rec.updatedAt = t;
    rec.dirty = true;
    await _db.update(
      'records',
      {'updated_at': t.toUtc().toIso8601String()},
      where: 'id = ?',
      whereArgs: [rec.id],
    );
  }

  Future<void> mergeRemote(Rec remote) async {
    // Bu cihazda kalıcı silinmiş, buluttan silinmeyi bekliyor: geri getirme.
    if ((await pendingRecordDeletes()).contains(remote.id)) return;
    final local = await get(remote.id);
    // Aynı sürüm zaten bu cihazda: bir şey yapma (ekran gereksiz yenilenmesin).
    if (local != null &&
        !local.dirty &&
        local.deleted == remote.deleted &&
        local.updatedAt.difference(remote.updatedAt).abs() <
            const Duration(milliseconds: 2)) {
      return;
    }
    if (local != null && local.dirty) {
      // Yerel değişiklik daha yeniyse ya da sunucudaki zaman gelecekte kalmışsa
      // (başka cihazın saati yanlış), yerel değişiklik gönderilecek.
      final remoteInFuture = remote.updatedAt.isAfter(
        now().add(const Duration(seconds: 5)),
      );
      if (remoteInFuture || !local.updatedAt.isBefore(remote.updatedAt)) {
        return;
      }
    }

    await _db.transaction((txn) async {
      final rows = await txn.query(
        'files',
        where: 'owner_id = ?',
        whereArgs: [remote.id],
      );
      final localFiles = rows.map(Attachment.fromMap).toList();
      final remoteFiles = remote.files;
      final remoteTrash = {
        for (final t in ((remote.data['trash'] as List?) ?? const []))
          (t as Map)['p'] as String: DateTime.parse(t['at'] as String)
              .toLocal(),
      };
      var hasPending = false;
      for (final f in localFiles) {
        if (f.remotePath == null) {
          if (f.deletedAt == null) hasPending = true; // henüz yüklenmemiş
        } else if (remoteFiles.contains(f.remotePath)) {
          if (f.deletedAt != null) {
            await txn.update(
              'files',
              {'deleted_at': null},
              where: 'id = ?',
              whereArgs: [f.id],
            );
          }
        } else if (remoteTrash.containsKey(f.remotePath)) {
          if (f.deletedAt == null) {
            await txn.update(
              'files',
              {
                'deleted_at': remoteTrash[f.remotePath]!
                    .toUtc()
                    .toIso8601String(),
              },
              where: 'id = ?',
              whereArgs: [f.id],
            );
          }
        } else {
          await txn.delete('files', where: 'id = ?', whereArgs: [f.id]);
          _deleteFile(f.localPath);
        }
      }
      final known = localFiles.map((e) => e.remotePath).toSet();
      Future<void> addKnown(String path, DateTime? deletedAt) async {
        if (known.contains(path)) return;
        final (id, name) = Attachment.parseRemote(path);
        await txn.insert(
          'files',
          Attachment(
            id: id,
            ownerId: remote.id,
            name: name,
            remotePath: path,
            deletedAt: deletedAt,
          ).toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      for (final path in remoteFiles) {
        await addKnown(path, null);
      }
      for (final e in remoteTrash.entries) {
        await addKnown(e.key, e.value);
      }
      remote.dirty = hasPending;
      await txn.insert(
        'records',
        _toRow(remote),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    notifyListeners();
  }

  /// Çöp kutusundaki kayıtlar (en yeni silinen önce).
  Future<List<Rec>> trashed() async {
    final rows = await _db.query(
      'records',
      where: 'deleted = 1',
      orderBy: 'updated_at DESC',
    );
    return rows.map(_fromRow).toList();
  }

  Future<void> restore(Rec rec) async {
    rec.deleted = false;
    await save(rec);
  }

  /// Kaydı ve dosyalarını cihazdan kalıcı siler; buluttaki dosyalar bir
  /// sonraki eşitlemede silinir. Buluttaki kayıt [SyncService] tarafından
  /// silinir.
  Future<void> purge(Rec rec) async {
    final rows = await _db.query(
      'files',
      where: 'owner_id = ?',
      whereArgs: [rec.id],
    );
    final remote = <String>[];
    for (final f in rows.map(Attachment.fromMap)) {
      _deleteFile(f.localPath);
      if (f.remotePath != null) remote.add(f.remotePath!);
    }
    await _db.delete('files', where: 'owner_id = ?', whereArgs: [rec.id]);
    await _db.delete('records', where: 'id = ?', whereArgs: [rec.id]);
    if (remote.isNotEmpty) await _queueStorageDelete(remote);
    await _queueRecordDelete(rec.id);
    notifyListeners();
  }

  Future<void> _queueRecordDelete(String id) async {
    final cur = await getMeta('record_delete');
    final list = cur == null
        ? <String>[]
        : (jsonDecode(cur) as List).cast<String>().toList();
    list.add(id);
    await setMeta('record_delete', jsonEncode(list));
  }

  Future<List<String>> pendingRecordDeletes() async {
    final cur = await getMeta('record_delete');
    return cur == null ? [] : (jsonDecode(cur) as List).cast<String>();
  }

  Future<void> clearRecordDeletes(List<String> done) async {
    final rest = (await pendingRecordDeletes())
        .where((e) => !done.contains(e))
        .toList();
    await setMeta('record_delete', jsonEncode(rest));
  }

  /// 30 günden eski çöpleri kalıcı siler.
  Future<int> purgeExpired({Duration keep = const Duration(days: 30)}) async {
    final limit = now().subtract(keep);
    var n = 0;
    for (final r in await trashed()) {
      if (r.updatedAt.isBefore(limit)) {
        await purge(r);
        n++;
      }
    }
    final owners = <String>{};
    for (final f in await trashedFiles()) {
      if (f.deletedAt!.isBefore(limit)) {
        await removeFile(f);
        owners.add(f.ownerId);
        n++;
      }
    }
    for (final id in owners) {
      final rec = await get(id);
      if (rec != null) await save(rec);
    }
    return n;
  }

  /// Yedekleme için her şey (silinenler dahil).
  Future<List<Rec>> everything() async =>
      (await _db.query('records')).map(_fromRow).toList();

  Future<List<Attachment>> allFiles() async =>
      (await _db.query('files')).map(Attachment.fromMap).toList();

  /// Yedekten gelen kaydı yazar (son değişiklik olarak işaretlenir).
  Future<void> putRestored(Rec rec) async {
    await _db.insert(
      'records',
      _toRow(rec),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ---------------- Dosyalar ----------------

  Future<List<Attachment>> filesOf(String ownerId) async {
    final rows = await _db.query(
      'files',
      where: 'owner_id = ? AND deleted_at IS NULL',
      whereArgs: [ownerId],
      orderBy: 'rowid',
    );
    return rows.map(Attachment.fromMap).toList();
  }

  /// Çöp kutusundaki dosyalar.
  Future<List<Attachment>> trashedFiles() async {
    final rows = await _db.query(
      'files',
      where: 'deleted_at IS NOT NULL',
      orderBy: 'deleted_at DESC',
    );
    return rows.map(Attachment.fromMap).toList();
  }

  Future<Map<String, int>> fileCounts() async => {
    for (final r in await _db.rawQuery(
      'SELECT owner_id, COUNT(*) AS n '
      'FROM files WHERE deleted_at IS NULL GROUP BY owner_id',
    ))
      r['owner_id'] as String: r['n'] as int,
  };

  Future<void> addFile(Attachment f) async {
    await _db.insert(
      'files',
      f.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    notifyListeners();
  }

  /// Dosyayı çöp kutusuna taşır (30 gün sonra kalıcı silinir).
  Future<void> trashFile(Attachment f) async {
    f.deletedAt = DateTime.now();
    await updateFile(f);
    notifyListeners();
  }

  Future<void> restoreFile(Attachment f) async {
    f.deletedAt = null;
    await updateFile(f);
    notifyListeners();
  }

  /// Dosyayı kalıcı siler. Buluttaki kopyası bir sonraki eşitlemede silinir.
  Future<void> removeFile(Attachment f) async {
    await _db.delete('files', where: 'id = ?', whereArgs: [f.id]);
    _deleteFile(f.localPath);
    if (f.remotePath != null) await _queueStorageDelete([f.remotePath!]);
    notifyListeners();
  }

  Future<void> _queueStorageDelete(List<String> paths) async {
    final cur = await getMeta('storage_delete');
    final list = cur == null
        ? <String>[]
        : (jsonDecode(cur) as List).cast<String>().toList();
    list.addAll(paths);
    await setMeta('storage_delete', jsonEncode(list));
  }

  Future<List<String>> pendingStorageDeletes() async {
    final cur = await getMeta('storage_delete');
    return cur == null ? [] : (jsonDecode(cur) as List).cast<String>();
  }

  Future<void> clearStorageDeletes(List<String> done) async {
    final rest = (await pendingStorageDeletes())
        .where((e) => !done.contains(e))
        .toList();
    await setMeta('storage_delete', jsonEncode(rest));
  }

  Future<void> updateFile(Attachment f) async {
    await _db.update('files', f.toMap(), where: 'id = ?', whereArgs: [f.id]);
  }

  Future<List<Attachment>> filesToUpload(String ownerId) async {
    final rows = await _db.query(
      'files',
      where:
          'owner_id = ? AND remote_path IS NULL '
          'AND local_path IS NOT NULL AND deleted_at IS NULL',
      whereArgs: [ownerId],
    );
    return rows.map(Attachment.fromMap).toList();
  }

  Future<List<Attachment>> filesToDownload() async {
    final rows = await _db.query(
      'files',
      where:
          'local_path IS NULL AND remote_path IS NOT NULL '
          'AND deleted_at IS NULL',
    );
    return rows.map(Attachment.fromMap).toList();
  }

  /// Dosyalar yüklendikten sonra kaydın bulut dosya listesini günceller.
  Future<void> refreshFileList(Rec rec) async {
    if (!await _applyFileLists(rec)) return;
    await _db.update(
      'records',
      {'data': jsonEncode(rec.data)},
      where: 'id = ?',
      whereArgs: [rec.id],
    );
  }

  /// Kayda bulut dosya listesini (files) ve çöpteki dosyaları (trash) yazar.
  Future<bool> _applyFileLists(Rec rec) async {
    final rows = await _db.query(
      'files',
      where: 'owner_id = ? AND remote_path IS NOT NULL',
      whereArgs: [rec.id],
      orderBy: 'rowid',
    );
    if (rows.isEmpty &&
        !rec.data.containsKey('files') &&
        !rec.data.containsKey('trash')) {
      return false;
    }
    final files = <String>[];
    final trash = <Map<String, String>>[];
    for (final r in rows.map(Attachment.fromMap)) {
      if (r.deletedAt == null) {
        files.add(r.remotePath!);
      } else {
        trash.add({
          'p': r.remotePath!,
          'at': r.deletedAt!.toUtc().toIso8601String(),
        });
      }
    }
    rec.files = files;
    rec.data['trash'] = trash;
    return true;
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
    await _db.insert('meta', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Başka bir buluta bağlanınca eşitleme baştan yapılsın.
  Future<void> resetSyncState() async {
    await _db.delete('meta', where: "key = 'last_pull'");
    await _db.update('records', {'dirty': 1});
    await _db.update('files', {
      'remote_path': null,
    }, where: 'local_path IS NOT NULL');
    notifyListeners();
  }
}
