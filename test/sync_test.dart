import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:is_takip/data/excel_export.dart';
import 'package:is_takip/data/local_db.dart';
import 'package:is_takip/data/models.dart';
import 'package:is_takip/data/record.dart';
import 'package:is_takip/data/repo.dart';
import 'package:is_takip/data/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Bellekte çalışan sahte bulut: Supabase'deki tetikleyicinin davranışını
/// (eski tarihli güncellemeyi yok say, server_updated_at ata) taklit eder.
class FakeRemote implements RemoteStore {
  final rows = <String, Rec>{};
  final serverTime = <String, DateTime>{};
  final files = <String, Uint8List>{};
  var _clock = DateTime.utc(2026, 1, 1);

  @override
  Future<(List<Rec>, DateTime?)> changedSince(DateTime? since) async {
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
    return ([for (final k in keys) Rec.fromRemote(_json(rows[k]!))], newest);
  }

  Map<String, dynamic> _json(Rec r) =>
      Map<String, dynamic>.from(r.toRemote());

  @override
  Future<void> upsert(Rec rec) async {
    final old = rows[rec.id];
    if (old != null && rec.updatedAt.isBefore(old.updatedAt)) return;
    rows[rec.id] = Rec.fromRemote(_json(rec.copy()));
    _clock = _clock.add(const Duration(minutes: 10));
    serverTime[rec.id] = _clock;
  }

  @override
  Future<void> uploadFile(String path, Uint8List bytes) async =>
      files[path] = bytes;

  @override
  Future<Uint8List> downloadFile(String path) async => files[path]!;
}

Job newJob(String name) => Job.create()..customerName = name;

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('istakip'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<(LocalDb, SyncService, Repo)> device(String name) async {
    final dir = Directory('${tmp.path}/$name')..createSync();
    final db = await LocalDb.open('${dir.path}/db.sqlite');
    return (db, SyncService(db, fileDir: dir.path), Repo(db));
  }

  test('bir cihazda eklenen iş, cari ve revizyon diğerine geçer', () async {
    final remote = FakeRemote();
    final (phone, phoneSync, _) = await device('phone');
    final (pc, pcSync, pcRepo) = await device('pc');

    final c = Customer.create('1001')..name = 'Ahmet Yılmaz';
    await phone.save(c.rec);
    final j = newJob('x')..applyCustomer(c)..price = 1250.5;
    await phone.save(j.rec);
    await phone.save((Revision.create(j.id, 1)..description = 'Ölçü değişti').rec);
    await phoneSync.runOnce(remote);
    expect(await phone.dirtyRecords(), isEmpty);

    await pcSync.runOnce(remote);
    final jobs = await pcRepo.jobs();
    expect(jobs.single.customerName, 'Ahmet Yılmaz');
    expect(jobs.single.customerNo, '1001');
    expect(jobs.single.price, 1250.5);
    expect(jobs.single.revisionCount, 1);
    expect((await pcRepo.customerByNo('01001'))!.name, 'Ahmet Yılmaz');
    expect(await pcRepo.nextCustomerNo(), '1002');
  });

  test('çevrimdışı değişiklik sonra gönderilir, son yazan kazanır', () async {
    final remote = FakeRemote();
    final (phone, phoneSync, _) = await device('phone');
    final (pc, pcSync, _) = await device('pc');
    final job = newJob('Ayşe');
    await phone.save(job.rec);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);

    final a = Job((await phone.get(job.id))!)..status = JobStatus.inProgress;
    await phone.save(a.rec);
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final b = Job((await pc.get(job.id))!)..status = JobStatus.done;
    await pc.save(b.rec);
    await pcSync.runOnce(remote);

    await phoneSync.runOnce(remote);
    expect(Job((await phone.get(job.id))!).status, JobStatus.done);
  });

  test('silinen kayıt diğer cihazdan da kalkar', () async {
    final remote = FakeRemote();
    final (phone, phoneSync, _) = await device('phone');
    final (pc, pcSync, pcRepo) = await device('pc');
    final job = newJob('Mehmet');
    await phone.save(job.rec);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    expect(await pcRepo.jobs(), hasLength(1));

    await phone.delete((await phone.get(job.id))!);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    expect(await pcRepo.jobs(), isEmpty);
  });

  test('dosya yedeklenir ve diğer cihaza iner', () async {
    final remote = FakeRemote();
    final (phone, phoneSync, _) = await device('phone');
    final (pc, pcSync, pcRepo) = await device('pc');
    final job = newJob('Zeynep');
    final file = File('${tmp.path}/phone/Teklif Çizimi.pdf')
      ..writeAsBytesSync([1, 2, 3]);
    await phone.addFile(Attachment(
        id: 'f1', ownerId: job.id, name: 'Teklif Çizimi.pdf', localPath: file.path));
    await phone.save(job.rec);
    await phoneSync.runOnce(remote);

    expect(remote.rows[job.id]!.files, ['${job.id}/f1/Teklif_Cizimi.pdf']);
    await pcSync.runOnce(remote);
    final pcFiles = await pc.filesOf(job.id);
    expect(pcFiles.single.name, 'Teklif_Cizimi.pdf');
    expect(File(pcFiles.single.localPath!).readAsBytesSync(), [1, 2, 3]);
    expect((await pcRepo.jobs()).single.fileCount, 1);
  });

  test('stok hareketlerden hesaplanır, iki cihazın hareketi birleşir',
      () async {
    final remote = FakeRemote();
    final (phone, phoneSync, _) = await device('phone');
    final (pc, pcSync, pcRepo) = await device('pc');
    final m = StockItem.create()..name = 'Sac 2mm'..minStock = 10;
    await phone.save(m.rec);
    await phone.save(MaterialMove.create(m.id, 20).rec);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    // İki cihaz aynı anda çıkış yapar.
    await phone.save(MaterialMove.create(m.id, -5).rec);
    await pc.save(MaterialMove.create(m.id, -8).rec);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    final item = (await pcRepo.stockItems()).single;
    expect(item.stock, 7);
    expect(item.isLow, isTrue);
  });

  test('eski sürümün veritabanı yeni yapıya taşınır', () async {
    final path = '${tmp.path}/old.sqlite';
    sqfliteFfiInit();
    final old = await databaseFactoryFfi.openDatabase(path,
        options: OpenDatabaseOptions(
            version: 1,
            onCreate: (db, _) async {
              await db.execute('CREATE TABLE jobs (id TEXT PRIMARY KEY, '
                  'customer_name TEXT, phone TEXT, description TEXT, '
                  'received_at TEXT NOT NULL, due_at TEXT, status TEXT, '
                  'price REAL, assignee TEXT, photos TEXT, '
                  'updated_at TEXT NOT NULL, deleted INTEGER, dirty INTEGER)');
              await db.execute('CREATE TABLE photos (id TEXT PRIMARY KEY, '
                  'job_id TEXT, local_path TEXT, remote_path TEXT)');
              await db.execute(
                  'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)');
            }));
    await old.insert('jobs', {
      'id': 'j1', 'customer_name': 'Eski Müşteri', 'phone': '0555',
      'description': 'Kalıp', 'received_at': '2026-11-01T00:00:00.000Z',
      'status': 'Bekliyor', 'price': 100.0, 'assignee': 'Ali', 'photos': '',
      'updated_at': '2026-11-01T00:00:00.000Z', 'deleted': 0, 'dirty': 0,
    });
    await old.insert('photos',
        {'id': 'p1', 'job_id': 'j1', 'local_path': '/x/p1.jpg'});
    await old.close();

    final db = await LocalDb.open(path);
    final jobs = await Repo(db).jobs();
    expect(jobs.single.customerName, 'Eski Müşteri');
    expect(jobs.single.price, 100);
    expect(jobs.single.fileCount, 1);
    expect(jobs.single.dirty, isTrue);
  });

  test('Excel dosyası oluşur', () async {
    final bytes = buildXlsx([
      jobsSheet([newJob('Ali')..price = 99]),
      customersSheet([Customer.create('1001')..name = 'Ali']),
      stockSheet([StockItem.create()..name = 'Vida']),
    ]);
    expect(bytes.sublist(0, 2), [0x50, 0x4B]); // zip (xlsx) imzası
  });

  test('dosya adı buluta uygun hale gelir', () {
    expect(safeFileName('Çizim Ölçü (son).dwg'), 'Cizim_Olcu__son_.dwg');
    expect(Attachment.parseRemote('job/f1/a.pdf'), ('f1', 'a.pdf'));
    expect(Attachment.parseRemote('job/p1.jpg'), ('p1', 'p1.jpg'));
  });
}
