import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:is_takip/data/backup.dart';
import 'package:is_takip/data/customer_import.dart';
import 'package:is_takip/data/reports.dart';
import 'package:is_takip/data/excel_export.dart';
import 'package:is_takip/data/local_db.dart';
import 'package:is_takip/data/models.dart';
import 'package:is_takip/data/record.dart';
import 'package:is_takip/data/repo.dart';
import 'package:is_takip/data/sync_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show StorageException;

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

  Map<String, dynamic> _json(Rec r) => Map<String, dynamic>.from(r.toRemote());

  /// Sunucu saatinin cihaz saatinden farkı (saat kayması denemesi için).
  Duration skew = Duration.zero;

  @override
  Future<DateTime?> currentTime() async => DateTime.now().add(skew);

  @override
  Future<Rec?> upsert(Rec rec) async {
    final old = rows[rec.id];
    if (old != null && rec.updatedAt.isBefore(old.updatedAt)) {
      return Rec.fromRemote(_json(old)); // tetikleyici eskiyi saklar
    }
    rows[rec.id] = Rec.fromRemote(_json(rec.copy()));
    _clock = _clock.add(const Duration(minutes: 10));
    serverTime[rec.id] = _clock;
    return Rec.fromRemote(_json(rows[rec.id]!));
  }

  @override
  Future<void> uploadFile(String path, Uint8List bytes) async =>
      files[path] = bytes;

  @override
  Future<Uint8List> downloadFile(String path) async {
    final f = files[path];
    if (f == null) {
      print('eksik dosya istendi: $path');
      throw const StorageException('Object not found', statusCode: '404');
    }
    return f;
  }

  @override
  Future<void> deleteRecords(List<String> ids) async {
    for (final id in ids) {
      rows.remove(id);
      serverTime.remove(id);
    }
  }

  @override
  Future<void> deleteFiles(List<String> paths) async {
    for (final p in paths) {
      files.remove(p);
    }
  }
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
    final j = newJob('x')
      ..applyCustomer(c)
      ..price = 1250.5;
    await phone.save(j.rec);
    await phone.save(
      (Revision.create(j.id, 1)..description = 'Ölçü değişti').rec,
    );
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
    await phone.addFile(
      Attachment(
        id: 'f1',
        ownerId: job.id,
        name: 'Teklif Çizimi.pdf',
        localPath: file.path,
      ),
    );
    await phone.save(job.rec);
    await phoneSync.runOnce(remote);

    expect(remote.rows[job.id]!.files, ['${job.id}/f1/Teklif_Cizimi.pdf']);
    await pcSync.runOnce(remote);
    final pcFiles = await pc.filesOf(job.id);
    expect(pcFiles.single.name, 'Teklif_Cizimi.pdf');
    expect(File(pcFiles.single.localPath!).readAsBytesSync(), [1, 2, 3]);
    expect((await pcRepo.jobs()).single.fileCount, 1);
  });

  test(
    'stok hareketlerden hesaplanır, iki cihazın hareketi birleşir',
    () async {
      final remote = FakeRemote();
      final (phone, phoneSync, _) = await device('phone');
      final (pc, pcSync, pcRepo) = await device('pc');
      final m = StockItem.create()
        ..name = 'Sac 2mm'
        ..minStock = 10;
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
    },
  );

  test('eski sürümün veritabanı yeni yapıya taşınır', () async {
    final path = '${tmp.path}/old.sqlite';
    sqfliteFfiInit();
    final old = await databaseFactoryFfi.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE jobs (id TEXT PRIMARY KEY, '
            'customer_name TEXT, phone TEXT, description TEXT, '
            'received_at TEXT NOT NULL, due_at TEXT, status TEXT, '
            'price REAL, assignee TEXT, photos TEXT, '
            'updated_at TEXT NOT NULL, deleted INTEGER, dirty INTEGER)',
          );
          await db.execute(
            'CREATE TABLE photos (id TEXT PRIMARY KEY, '
            'job_id TEXT, local_path TEXT, remote_path TEXT)',
          );
          await db.execute(
            'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)',
          );
        },
      ),
    );
    await old.insert('jobs', {
      'id': 'j1',
      'customer_name': 'Eski Müşteri',
      'phone': '0555',
      'description': 'Kalıp',
      'received_at': '2026-11-01T00:00:00.000Z',
      'status': 'Bekliyor',
      'price': 100.0,
      'assignee': 'Ali',
      'photos': '',
      'updated_at': '2026-11-01T00:00:00.000Z',
      'deleted': 0,
      'dirty': 0,
    });
    await old.insert('photos', {
      'id': 'p1',
      'job_id': 'j1',
      'local_path': '/x/p1.jpg',
    });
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

  test('çöp kutusu: geri alınır, 30 gün sonra her yerden silinir', () async {
    final remote = FakeRemote();
    final (phone, phoneSync, phoneRepo) = await device('phone');
    final (pc, pcSync, pcRepo) = await device('pc');
    final job = newJob('Çöp');
    final file = File('${tmp.path}/phone/a.txt')..writeAsBytesSync([7]);
    await phone.addFile(
      Attachment(
        id: 'f9',
        ownerId: job.id,
        name: 'a.txt',
        localPath: file.path,
      ),
    );
    await phone.save(job.rec);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);

    await phone.delete((await phone.get(job.id))!);
    expect(await phoneRepo.jobs(), isEmpty);
    expect((await phone.trashed()).single.id, job.id);
    await phone.restore((await phone.get(job.id))!);
    expect(await phoneRepo.jobs(), hasLength(1));

    await phone.delete((await phone.get(job.id))!);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    expect(await pcRepo.jobs(), isEmpty);
    expect(await pc.trashed(), hasLength(1));

    // 30 gün geçmiş gibi: süreyi sıfır ver.
    expect(await phone.purgeExpired(keep: Duration.zero), 1);
    await phoneSync.runOnce(remote);
    expect(remote.rows, isEmpty);
    expect(remote.files, isEmpty);
    expect(await phone.trashed(), isEmpty);
    await pc.purgeExpired(keep: Duration.zero);
    await pcSync.runOnce(remote);
    expect(await pc.trashed(), isEmpty);
  });

  test('komple yedek alınır ve boş cihaza geri yüklenir', () async {
    final (phone, _, _) = await device('phone');
    final (pc, _, pcRepo) = await device('pc');
    final c = Customer.create('1005')..name = 'Yedek Cari';
    await phone.save(c.rec);
    final job = newJob('x')..applyCustomer(c);
    final file = File('${tmp.path}/phone/resim.jpg')..writeAsBytesSync([1, 9]);
    await phone.addFile(
      Attachment(
        id: 'f2',
        ownerId: job.id,
        name: 'resim.jpg',
        localPath: file.path,
      ),
    );
    await phone.save(job.rec);

    final zip = await buildBackup(phone);
    final res = await restoreBackup(pc, zip, '${tmp.path}/pc');
    expect(res.records, 2);
    expect(res.files, 1);
    expect((await pcRepo.jobs()).single.customerName, 'Yedek Cari');
    final f = (await pc.filesOf(job.id)).single;
    expect(File(f.localPath!).readAsBytesSync(), [1, 9]);
    expect(await pc.dirtyRecords(), hasLength(2));
  });

  test('cari Excel yedeği geri içe aktarılır', () async {
    final (phone, _, repo) = await device('phone');
    final (pc, _, pcRepo) = await device('pc');
    await phone.save(
      (Customer.create('1001')
            ..name = 'Ali Usta'
            ..address = 'Ankara')
          .rec,
    );
    await phone.save((Customer.create('1002')..name = 'Veli Kalıp').rec);
    final bytes = buildXlsx([customersSheet(await repo.customers())]);
    final r1 = await importCustomersXlsx(pc, pcRepo, bytes);
    expect(r1.added, 2);
    final r2 = await importCustomersXlsx(pc, pcRepo, bytes);
    expect(r2.added, 0);
    expect(r2.updated, 2);
    expect((await pcRepo.customerByNo('1001'))!.address, 'Ankara');
  });

  test('iş ve cari çıktısı PDF, Excel ve Word olarak oluşur', () async {
    await initializeDateFormatting('tr_TR');
    final c = Customer.create('1001')..name = 'Şükrü Öztürk';
    final j = newJob('x')
      ..applyCustomer(c)
      ..description = 'Kalıp tamiri'
      ..price = 1500;
    final rev = Revision.create(j.id, 1)..description = 'İlk revizyon';
    final d = JobDetail(j, [rev], [], []);
    for (final r in [
      jobReport(j, [rev], []),
      customerReport(c, [d]),
      jobsReport('Tamamlandı', [d, d]),
      customersReport([
        (c, [d]),
        (c, []),
      ]),
    ]) {
      final pdf = await renderPdf(
        r,
        font: File('assets/fonts/DejaVuSans.ttf').readAsBytesSync(),
        bold: File('assets/fonts/DejaVuSans-Bold.ttf').readAsBytesSync(),
      );
      expect(String.fromCharCodes(pdf.take(4)), '%PDF');
      final docx = ZipDecoder().decodeBytes(renderDocx(r));
      final xml = utf8.decode(
        docx.findFile('word/document.xml')!.content as List<int>,
      );
      expect(xml, contains('Şükrü Öztürk'));
      expect(xml, contains('İlk revizyon'));
      expect(renderXlsx(r).length, greaterThan(1000));
    }
  });

  test(
    'çok carili çıktıda her cari ayrı sayfa ve ayrı Excel sekmesi',
    () async {
      await initializeDateFormatting('tr_TR');
      final a = Customer.create('2')..name = 'Ahmet';
      final b = Customer.create('1')..name = 'Bora: Kalıp/Makina';
      JobDetail det(Customer c, String desc) => JobDetail(
        newJob('x')
          ..applyCustomer(c)
          ..description = desc,
        [],
        [],
        [],
      );
      final r = jobsReport('İşler', [
        det(a, 'a-iş-1'),
        det(b, 'b-iş-1'),
        det(a, 'a-iş-2'),
      ]);
      expect(r.pages.map((p) => p.name), ['1 Bora: Kalıp/Makina', '2 Ahmet']);
      expect(r.pages[1].sections.whereType<InfoSection>().length, 3);

      final docx = ZipDecoder().decodeBytes(renderDocx(r));
      final xml = utf8.decode(
        docx.findFile('word/document.xml')!.content as List<int>,
      );
      expect('w:type="page"'.allMatches(xml).length, 1);

      final x = ZipDecoder().decodeBytes(renderXlsx(r));
      final wb = utf8.decode(
        x.findFile('xl/workbook.xml')!.content as List<int>,
      );
      expect(wb, contains('name="1 Bora Kalıp Makina"'));
      expect(wb, contains('name="2 Ahmet"'));

      final cr = customersReport([(a, []), (b, [])]);
      expect(cr.pages.length, 2);
      final pdf = await renderPdf(
        cr,
        font: File('assets/fonts/DejaVuSans.ttf').readAsBytesSync(),
        bold: File('assets/fonts/DejaVuSans-Bold.ttf').readAsBytesSync(),
      );
      expect(
        RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(pdf)).length,
        2,
      );
    },
  );

  test('ücret kalemleri toplanır, eski ücret tek kalem görünür', () {
    final j = newJob('x')
      ..currency = Currency.usd
      ..items = [
        PriceItem(name: 'Kalıp', qty: 3, unit: 1500),
        PriceItem(name: 'İşçilik', unit: 250.5),
        PriceItem(qty: 1),
      ];
    expect(j.price, 4750.5);
    expect(j.items, hasLength(2));
    expect(j.totalQty, 4);
    expect(j.currency, 'USD');
    final old = newJob('y')..price = 900;
    expect(old.items.single.total, 900);
    expect(old.currency, 'TRY');
  });

  test('alınan para toplamdan düşer, işlendi durumu ve öncelik saklanır', () {
    final j = newJob('p')
      ..items = [PriceItem(qty: 2, unit: 500)]
      ..payments = [
        Payment(note: 'peşinat', amount: 300),
        Payment(amount: 200.5),
        Payment(),
      ]
      ..priority = true
      ..status = JobStatus.processed;
    expect(j.price, 1000);
    expect(j.payments, hasLength(2));
    expect(j.paid, 500.5);
    expect(j.balance, 499.5);
    expect(j.priority, isTrue);
    expect(j.status, 'İşlendi');
    expect(newJob('q').balance, isNull);
  });

  test(
    'büyük, sıkışabilen dosya .gz olarak yüklenir ve açılarak iner',
    () async {
      final remote = FakeRemote();
      final (phone, phoneSync, _) = await device('phone');
      final (pc, pcSync, _) = await device('pc');
      final job = newJob('Sıkış');
      final text = List.filled(20000, 65); // çok sıkışır
      File('${tmp.path}/phone/cizim.dwg').writeAsBytesSync(text);
      await phone.addFile(
        Attachment(
          id: 'g1',
          ownerId: job.id,
          name: 'cizim.dwg',
          localPath: '${tmp.path}/phone/cizim.dwg',
        ),
      );
      await phone.save(job.rec);
      await phoneSync.runOnce(remote);
      final path = '${job.id}/g1/cizim.dwg.gz';
      expect(remote.files.keys, [path]);
      expect(remote.files[path]!.length, lessThan(2000));
      expect(remote.rows[job.id]!.files, [path]);
      await pcSync.runOnce(remote);
      final f = (await pc.filesOf(job.id)).single;
      expect(f.name, 'cizim.dwg');
      expect(File(f.localPath!).readAsBytesSync(), text);
    },
  );

  test('silme ve düzeltme iki cihaza yansır, saati yanlış cihaz kaybettirmez', () async {
    final remote = FakeRemote();
    final (phone, phoneSync, phoneRepo) = await device('phone');
    final (pc, pcSync, pcRepo) = await device('pc');
    final job = newJob('Ali')..description = 'ilk';
    await phone.save(job.rec);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);

    // PC düzeltir -> telefona gelir
    final e = Job((await pc.get(job.id))!)..description = 'pc düzeltti';
    await pc.save(e.rec);
    await pcSync.runOnce(remote);
    await phoneSync.runOnce(remote);
    expect((await phoneRepo.jobs()).single.description, 'pc düzeltti');

    // Telefon düzeltir -> PC'ye gelir (hemen arkasından)
    final e2 = Job((await phone.get(job.id))!)
      ..description = 'telefon düzeltti';
    await phone.save(e2.rec);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    expect((await pcRepo.jobs()).single.description, 'telefon düzeltti');

    // PC'nin saati 10 dk GERİ: sunucu 10 dk ileriyi söylüyor -> ölçülür
    remote.skew = const Duration(minutes: 10);
    final e3 = Job((await pc.get(job.id))!)..description = 'pc geri saatli';
    await pc.save(e3.rec);
    await pcSync.runOnce(remote);
    expect(pc.clockOffset.inMinutes, closeTo(10, 1));
    await phoneSync.runOnce(remote);
    expect((await phoneRepo.jobs()).single.description, 'pc geri saatli');

    // Sunucuda yanlış (ileri) damgalı kayıt var: bizim sonraki düzeltme kazanır
    remote.skew = Duration.zero;
    final bogus = remote.rows[job.id]!.copy()
      ..updatedAt = DateTime.now().add(const Duration(hours: 3));
    await remote.upsert(bogus);
    await phoneSync.runOnce(remote); // yanlış damgalı sürüm telefona iner
    final e4 = Job((await phone.get(job.id))!)..description = 'telefon sonra';
    await phone.save(e4.rec);
    await phoneSync.runOnce(remote);
    expect(Job(remote.rows[job.id]!).description, 'telefon sonra');
    await pcSync.runOnce(remote);
    expect((await pcRepo.jobs()).single.description, 'telefon sonra');

    // Silme yansır
    await phone.delete((await phone.get(job.id))!);
    await phoneSync.runOnce(remote);
    await pcSync.runOnce(remote);
    expect(await pcRepo.jobs(), isEmpty);
    expect((await pc.trashed()).single.id, job.id);
  });
}
