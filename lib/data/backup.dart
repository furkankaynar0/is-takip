import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;

import 'local_db.dart';
import 'record.dart';

/// Komple yedek: tüm kayıtlar (silinenler dahil) ve cihazdaki dosyalar tek
/// bir .zip dosyasında.
Future<List<int>> buildBackup(LocalDb db) async {
  final archive = Archive();
  final records = [
    for (final r in await db.everything()) {...r.toRemote(), 'data': r.data},
  ];
  final files = <Map<String, Object?>>[];
  for (final f in await db.allFiles()) {
    final m = <String, Object?>{
      'id': f.id,
      'owner_id': f.ownerId,
      'name': f.name,
      'remote_path': f.remotePath,
      'deleted_at': f.deletedAt?.toUtc().toIso8601String(),
    };
    final path = f.localPath;
    if (path != null && File(path).existsSync()) {
      final bytes = await File(path).readAsBytes();
      final entry = 'dosyalar/${f.id}/${safeFileName(f.name)}';
      archive.addFile(ArchiveFile(entry, bytes.length, bytes));
      m['entry'] = entry;
    }
    files.add(m);
  }
  final meta = utf8.encode(
    jsonEncode({
      'app': 'DMK Takip',
      'version': 1,
      'created': DateTime.now().toUtc().toIso8601String(),
      'records': records,
      'files': files,
    }),
  );
  archive.addFile(ArchiveFile('yedek.json', meta.length, meta));
  return ZipEncoder().encode(archive)!;
}

class RestoreResult {
  RestoreResult(this.records, this.files);
  final int records;
  final int files;
}

/// Yedeği geri yükler. Yedekteki her kayıt "şimdi değiştirildi" olarak
/// yazılır; böylece buluta ve diğer cihazlara da geri yüklenmiş hali gider.
Future<RestoreResult> restoreBackup(
  LocalDb db,
  List<int> zipBytes,
  String fileDir,
) async {
  final archive = ZipDecoder().decodeBytes(zipBytes);
  final metaFile = archive.findFile('yedek.json');
  if (metaFile == null) {
    throw const FormatException('Bu dosya bir DMK Takip yedeği değil.');
  }
  final meta = jsonDecode(utf8.decode(metaFile.content as List<int>)) as Map;
  final now = DateTime.now();
  var nRec = 0, nFile = 0;

  final existingFiles = {for (final f in await db.allFiles()) f.id: f};
  for (final f in (meta['files'] as List).cast<Map>()) {
    final id = f['id'] as String;
    final entry = f['entry'] as String?;
    String? localPath = existingFiles[id]?.localPath;
    if (entry != null && (localPath == null || !File(localPath).existsSync())) {
      final af = archive.findFile(entry);
      if (af != null) {
        final dest = p.join(fileDir, id, safeFileName(f['name'] as String));
        await Directory(p.dirname(dest)).create(recursive: true);
        await File(dest).writeAsBytes(af.content as List<int>);
        localPath = dest;
      }
    }
    await db.addFile(
      Attachment(
        id: id,
        ownerId: f['owner_id'] as String,
        name: f['name'] as String,
        localPath: localPath,
        remotePath:
            existingFiles[id]?.remotePath ?? f['remote_path'] as String?,
        deletedAt: f['deleted_at'] == null
            ? null
            : DateTime.parse(f['deleted_at'] as String).toLocal(),
      ),
    );
    nFile++;
  }

  for (final m in (meta['records'] as List).cast<Map>()) {
    final rec = Rec.fromRemote(Map<String, dynamic>.from(m));
    rec.updatedAt = now;
    rec.dirty = true;
    await db.putRestored(rec);
    nRec++;
  }
  db.changed();
  return RestoreResult(nRec, nFile);
}
