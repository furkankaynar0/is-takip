import 'local_db.dart';
import 'models.dart';
import 'record.dart';

/// Kayıtlara türlerine göre erişim.
class Repo {
  Repo(this.db);

  final LocalDb db;

  Future<List<Job>> jobs() async {
    final counts = await db.fileCounts();
    final revs = <String, int>{};
    for (final r in await db.all(Tables.revisions)) {
      final j = r.s('job_id');
      revs[j] = (revs[j] ?? 0) + 1;
    }
    final list = [
      for (final r in await db.all(Tables.jobs))
        Job(r)
          ..fileCount = counts[r.id] ?? 0
          ..revisionCount = revs[r.id] ?? 0,
    ];
    list.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
    return list;
  }

  Future<List<Customer>> customers() async {
    final list = (await db.all(Tables.customers)).map(Customer.new).toList();
    list.sort((a, b) => compareNo(a.no, b.no));
    return list;
  }

  /// Cari numarasıyla müşteri bulur (baştaki sıfırlar ve boşluklar önemsiz).
  Future<Customer?> customerByNo(String no) async {
    final key = normalizeNo(no);
    if (key.isEmpty) return null;
    for (final c in await customers()) {
      if (normalizeNo(c.no) == key) return c;
    }
    return null;
  }

  /// Sıradaki boş cari numarası (en büyük sayısal numara + 1).
  Future<String> nextCustomerNo() async {
    var max = 1000;
    for (final c in await customers()) {
      final n = int.tryParse(c.no.trim());
      if (n != null && n > max) max = n;
    }
    return '${max + 1}';
  }

  Future<List<Job>> jobsOfCustomer(String customerId) async =>
      (await jobs()).where((j) => j.customerId == customerId).toList();

  Future<List<Revision>> revisionsOf(String jobId) async {
    final list = (await db.all(Tables.revisions))
        .where((r) => r.s('job_id') == jobId)
        .map(Revision.new)
        .toList();
    list.sort((a, b) => b.no.compareTo(a.no));
    return list;
  }

  Future<List<StockItem>> stockItems() async {
    final totals = <String, double>{};
    for (final m in await db.all(Tables.moves)) {
      final id = m.s('material_id');
      totals[id] = (totals[id] ?? 0) + (m.d('qty') ?? 0);
    }
    final list = [
      for (final r in await db.all(Tables.materials))
        StockItem(r)..stock = totals[r.id] ?? 0,
    ];
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Future<List<MaterialMove>> movesOf(String materialId) async {
    final list = (await db.all(Tables.moves))
        .where((r) => r.s('material_id') == materialId)
        .map(MaterialMove.new)
        .toList();
    list.sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<List<MaterialMove>> movesOfJob(String jobId) async =>
      (await db.all(Tables.moves))
          .where((r) => r.s('job_id') == jobId)
          .map(MaterialMove.new)
          .toList();
}

String normalizeNo(String no) {
  final t = no.trim().toUpperCase();
  final n = int.tryParse(t);
  return n != null ? '$n' : t;
}

/// Cari numaralarını sayıysa sayı gibi, değilse yazı gibi sıralar.
int compareNo(String a, String b) {
  final x = int.tryParse(a.trim()), y = int.tryParse(b.trim());
  if (x != null && y != null) return x.compareTo(y);
  if (x != null) return -1;
  if (y != null) return 1;
  return a.compareTo(b);
}

extension TeamRepo on Repo {
  Future<List<Member>> members() async {
    final list = (await db.all(Tables.members)).map(Member.new).toList();
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Future<List<Message>> messages() async {
    final list = (await db.all(Tables.messages)).map(Message.new).toList();
    list.sort((a, b) => a.sentAt.compareTo(b.sentAt));
    return list;
  }
}
