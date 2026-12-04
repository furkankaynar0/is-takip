import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:is_takip/data/excel_export.dart';
import 'package:is_takip/data/job.dart';
import 'package:is_takip/data/local_db.dart';
import 'package:is_takip/data/sync_service.dart';

/// Bellekte çalışan sahte bulut: Supabase'deki tetikleyicinin davranışını
/// (eski tarihli güncellemeyi yok say, server_updated_at ata) taklit eder.
class FakeRemote implements RemoteStore {
  final rows = <String, Job>{};
  final serverTime = <String, DateTime>{};
  final files = <String, Uint8List>{};
  var _clock = DateTime.utc(2026, 1, 1);

  @override
  Future<(List<Job>, DateTime?)> changedSince(DateTime? since) async {
    final keys = [
      for (final e in rows.entries)
        if (since == null || serverTime[e.key]!.isAfter(since)) e.key,
    ];
    DateTime? newest;
    for (final k in keys) {
      if (newest == null || serverTime[k]!.isAfter(newest)) {
        newest = serverTime[k];
      }
    }
    return ([for (final k in keys) Job.fromRemote(rows[k]!.toRemote())], newest);
  }

  @override
  Future<void> upsert(Job job) async {
    final old = rows[job.id];
    if (old != null && job.updatedAt.isBefore(old.updatedAt)) return;
    rows[job.id] = Job.fromRemote(job.toRemote());
    _clock = _clock.add(const Duration(minutes: 10));
    serverTime[job.id] = _clock;
  }

  @override
  Future<void> uploadPhoto(String path, Uint8List bytes) async =>
      files[path] = bytes;

  @override
  Future<Uint8List> downloadPhoto(String path) async => files[path]!;
}

Job newJob(String name) => Job(
      id: 'id-$name',
      customerName: name,
      receivedAt: DateTime(2026, 12, 1),
      updatedAt: DateTime.now(),
    );

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('istakip'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(LocalDb, SyncService)> device(String name) async {
    final dir = Directory('${tmp.path}/$name')..createSync();
    final db = await LocalDb.open('${dir.path}/db.sqlite');
    return (db, SyncService(db, photoDir: dir.path));
  }

  test('bir cihazda eklenen iş diğerine geçer', () async {
    final remote = FakeRemote();
    final (phone, phoneSync) = await device('phone');
    final (pc, pcSync) = await device('pc');

    await phone.saveJob(newJob('Ahmet')..price = 1250.5);
    await phoneSync.runOnce(remote);
    expect((await phone.dirtyJobs()), isEmpty);

    await pcSync.runOnce(remote);
    final jobs = await pc.allJobs();
    expect(jobs.single.customerName, 'Ahmet');
    expect(jobs.single.price, 1250.5);
  });

  test('çevrimdışı yapılan değişiklik sonra gönderilir, son yazan kazanır',
      () async {
    final remote = FakeRemote();
    final (phone, phoneSync) = await device('phone');
    final (pc, pcSync) = await device('pc');
    await phone.saveJob(newJob('Ayşe'));
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);

    // Telefon çevrimdışıyken düzenler.
    final a = (await phone.getJob('id-Ayşe'))!..status = JobStatus.inProgress;
    await phone.saveJob(a);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    // Bilgisayar daha sonra düzenler ve gönderir.
    final b = (await pc.getJob('id-Ayşe'))!..status = JobStatus.done;
    await pc.saveJob(b);
    await pcSync.runOnce(remote);

    // Telefon internete bağlanır: bilgisayarın daha yeni değişikliği kazanır.
    await phoneSync.runOnce(remote);
    expect((await phone.getJob('id-Ayşe'))!.status, JobStatus.done);
    expect(remote.rows['id-Ayşe']!.status, JobStatus.done);
  });

  test('silinen iş diğer cihazdan da kalkar', () async {
    final remote = FakeRemote();
    final (phone, phoneSync) = await device('phone');
    final (pc, pcSync) = await device('pc');
    await phone.saveJob(newJob('Mehmet'));
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    expect(await pc.allJobs(), hasLength(1));

    await phone.deleteJob((await phone.getJob('id-Mehmet'))!);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    expect(await pc.allJobs(), isEmpty);
  });

  test('fotoğraf yüklenir ve diğer cihaza iner', () async {
    final remote = FakeRemote();
    final (phone, phoneSync) = await device('phone');
    final (pc, pcSync) = await device('pc');
    final job = newJob('Zeynep');
    final file = File('${tmp.path}/phone/p1.jpg')..writeAsBytesSync([1, 2, 3]);
    await phone.addPhoto(JobPhoto(id: 'p1', jobId: job.id, localPath: file.path));
    await phone.saveJob(job);
    await phoneSync.runOnce(remote);

    expect(remote.rows[job.id]!.photos, ['${job.id}/p1.jpg']);
    await pcSync.runOnce(remote);
    final pcPhotos = await pc.photosOf(job.id);
    expect(pcPhotos.single.localPath, isNotNull);
    expect(File(pcPhotos.single.localPath!).readAsBytesSync(), [1, 2, 3]);
    expect((await pc.allJobs()).single.photoCount, 1);
  });

  test('Excel dosyası oluşur', () async {
    final bytes = buildJobsXlsx([newJob('Ali')..price = 99]);
    expect(bytes.length, greaterThan(1000));
    expect(bytes.sublist(0, 2), [0x50, 0x4B]); // zip (xlsx) imzası
  });
}
