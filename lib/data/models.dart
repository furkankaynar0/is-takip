import 'package:uuid/uuid.dart';

import 'record.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// Ortak taban: her model bir [Rec] sarar.
abstract class Model {
  Model(this.rec);
  final Rec rec;
  String get id => rec.id;
  DateTime get updatedAt => rec.updatedAt;
  bool get dirty => rec.dirty;
}

class JobStatus {
  static const waiting = 'Bekliyor';
  static const inProgress = 'Yapılıyor';
  static const done = 'Tamamlandı';
  static const delivered = 'Teslim edildi';
  static const paymentPending = 'Ödeme bekliyor';
  static const processed = 'İşlendi';
  static const cancelled = 'İptal';

  static const all = [
    waiting,
    inProgress,
    done,
    delivered,
    paymentPending,
    processed,
    cancelled,
  ];
  static const closed = [done, delivered, paymentPending, processed, cancelled];

  /// Kendi sekmesi olan durumlar; bunlar "İşler" listesinde görünmez.
  static const tabbed = [done, delivered, paymentPending, processed];
}

/// Para birimleri.
class Currency {
  static const tl = 'TRY', usd = 'USD', eur = 'EUR';
  static const all = [tl, usd, eur];
  static String of(String v) => all.contains(v) ? v : tl;
  static String symbol(String c) => switch (c) {
    usd => r'$',
    eur => '€',
    _ => '₺',
  };
  static String label(String c) => switch (c) {
    usd => 'Dolar',
    eur => 'Euro',
    _ => 'TL',
  };
}

/// Bir ücret kalemi: açıklama, adet, birim ücret.
class PriceItem {
  PriceItem({this.name = '', this.qty, this.unit});

  String name;
  double? qty;
  double? unit;

  double? get total => unit == null ? null : (qty ?? 1) * unit!;
  bool get isEmpty => name.trim().isEmpty && unit == null;

  Map<String, dynamic> toMap() => {'name': name, 'qty': qty, 'unit': unit};
  factory PriceItem.fromMap(Map m) => PriceItem(
    name: (m['name'] ?? '') as String,
    qty: (m['qty'] as num?)?.toDouble(),
    unit: (m['unit'] as num?)?.toDouble(),
  );
}

/// İşten alınan bir ödeme.
class Payment {
  Payment({this.note = '', this.amount});

  String note;
  double? amount;

  bool get isEmpty => amount == null;

  Map<String, dynamic> toMap() => {'note': note, 'amount': amount};
  factory Payment.fromMap(Map m) => Payment(
        note: (m['note'] ?? '') as String,
        amount: (m['amount'] as num?)?.toDouble(),
      );
}

/// İş kaydı. Müşteri bilgisi cari kaydından gelir; cari henüz yokken ya da
/// silinse bile görünmesi için adı işin içinde de saklanır.
class Job extends Model {
  Job(super.rec);

  factory Job.create() {
    final j = Job(Rec(table: Tables.jobs, id: newId()));
    j.receivedAt = DateTime.now();
    j.status = JobStatus.waiting;
    j.rec.files = [];
    return j;
  }

  Job copy() => Job(rec.copy())..fileCount = fileCount;

  String get customerId => rec.s('customer_id');
  set customerId(String v) => rec.data['customer_id'] = v;
  String get customerNo => rec.s('customer_no');
  set customerNo(String v) => rec.data['customer_no'] = v;
  String get customerName => rec.s('customer_name');
  set customerName(String v) => rec.data['customer_name'] = v;
  String get phone => rec.s('phone');
  set phone(String v) => rec.data['phone'] = v;
  String get description => rec.s('description');
  set description(String v) => rec.data['description'] = v;
  DateTime get receivedAt => rec.t('received_at') ?? rec.updatedAt;
  set receivedAt(DateTime v) => rec.setT('received_at', v);
  DateTime? get dueAt => rec.t('due_at');
  set dueAt(DateTime? v) => rec.setT('due_at', v);
  String get status =>
      rec.s('status').isEmpty ? JobStatus.waiting : rec.s('status');
  set status(String v) => rec.data['status'] = v;

  /// Toplam ücret (kalemlerin toplamı). Listeler ve raporlar bunu kullanır.
  double? get price => rec.d('price');
  set price(double? v) => rec.data['price'] = v;

  /// Para birimi: TRY, USD ya da EUR.
  String get currency => Currency.of(rec.s('currency'));
  set currency(String v) => rec.data['currency'] = v;

  /// Ücret kalemleri (adet × birim ücret). Eski kayıtlarda kalem yoksa ve
  /// ücret varsa tek kalem gibi gösterilir.
  List<PriceItem> get items {
    final raw = rec.data['items'];
    if (raw is List && raw.isNotEmpty) {
      return [for (final e in raw) PriceItem.fromMap(Map.from(e as Map))];
    }
    if (price != null) return [PriceItem(qty: 1, unit: price)];
    return [];
  }

  /// Kalemleri yazar ve toplamı [price]'a koyar.
  set items(List<PriceItem> list) {
    final kept = list.where((e) => !e.isEmpty).toList();
    rec.data['items'] = [for (final e in kept) e.toMap()];
    price = kept.every((e) => e.total == null)
        ? null
        : kept.fold<double>(0, (s, e) => s + (e.total ?? 0));
  }

  /// Kalemlerin toplam adedi (kalem yoksa null).
  double? get totalQty {
    final list = items;
    if (list.isEmpty) return null;
    return list.fold<double>(0, (s, e) => s + (e.qty ?? 1));
  }

  String get assignee => rec.s('assignee');
  set assignee(String v) => rec.data['assignee'] = v;

  /// Öncelikli iş (listede kırmızı etiket).
  bool get priority => rec.data['priority'] == true;
  set priority(bool v) => rec.data['priority'] = v;

  /// İşi ilk kaydeden kişinin adı (Ayarlar'daki isim).
  String get createdBy => rec.s('created_by');
  set createdBy(String v) => rec.data['created_by'] = v;

  /// İşten alınan paralar (kapora, ödeme...). Toplamdan düşülür.
  List<Payment> get payments {
    final raw = rec.data['payments'];
    if (raw is! List) return [];
    return [for (final e in raw) Payment.fromMap(Map.from(e as Map))];
  }

  set payments(List<Payment> list) {
    final kept = list.where((e) => !e.isEmpty).toList();
    rec.data['payments'] = [for (final e in kept) e.toMap()];
  }

  /// Alınan paraların toplamı.
  double get paid => payments.fold<double>(0, (s, e) => s + (e.amount ?? 0));

  /// Kalan tutar (toplam eksi alınan). Ücret yoksa null.
  double? get balance => price == null ? null : price! - paid;

  /// Cihazdaki dosya sayısı (listede göstermek için).
  int fileCount = 0;

  /// Revizyon sayısı (listede göstermek için).
  int revisionCount = 0;

  void applyCustomer(Customer c) {
    customerId = c.id;
    customerNo = c.no;
    customerName = c.name;
  }

  bool get isOverdue =>
      dueAt != null &&
      !JobStatus.closed.contains(status) &&
      dueAt!.isBefore(DateTime.now().subtract(const Duration(days: 1)));
}

/// Cari (müşteri) kaydı. [no] cari numarasıdır: o numarayla çağrılır.
class Customer extends Model {
  Customer(super.rec);

  factory Customer.create(String no) =>
      Customer(Rec(table: Tables.customers, id: newId()))..no = no;

  Customer copy() => Customer(rec.copy());

  String get no => rec.s('no');
  set no(String v) => rec.data['no'] = v;
  String get name => rec.s('name');
  set name(String v) => rec.data['name'] = v;
  String get phone => rec.s('phone');
  set phone(String v) => rec.data['phone'] = v;
  String get email => rec.s('email');
  set email(String v) => rec.data['email'] = v;
  String get address => rec.s('address');
  set address(String v) => rec.data['address'] = v;
  String get taxNo => rec.s('tax_no');
  set taxNo(String v) => rec.data['tax_no'] = v;
  String get notes => rec.s('notes');
  set notes(String v) => rec.data['notes'] = v;

  String get label => no.isEmpty ? name : '$no - $name';
}

/// Bir işin revizyonu: ayrı kayıt olarak saklanır.
class Revision extends Model {
  Revision(super.rec);

  factory Revision.create(String jobId, int no) {
    final r = Revision(Rec(table: Tables.revisions, id: newId()));
    r.jobId = jobId;
    r.no = no;
    r.date = DateTime.now();
    return r;
  }

  String get jobId => rec.s('job_id');
  set jobId(String v) => rec.data['job_id'] = v;
  int get no => rec.i('no') ?? 0;
  set no(int v) => rec.data['no'] = v;
  DateTime get date => rec.t('date') ?? rec.updatedAt;
  set date(DateTime v) => rec.setT('date', v);
  String get description => rec.s('description');
  set description(String v) => rec.data['description'] = v;
  String get author => rec.s('author');
  set author(String v) => rec.data['author'] = v;
}

/// Malzeme (stok kartı). Stok miktarı hareketlerden hesaplanır; böylece iki
/// cihaz aynı anda giriş/çıkış yapsa da sayı kaybolmaz.
class StockItem extends Model {
  StockItem(super.rec);

  factory StockItem.create() =>
      StockItem(Rec(table: Tables.materials, id: newId()))..unit = 'Adet';

  StockItem copy() => StockItem(rec.copy())..stock = stock;

  String get code => rec.s('code');
  set code(String v) => rec.data['code'] = v;
  String get name => rec.s('name');
  set name(String v) => rec.data['name'] = v;
  String get unit => rec.s('unit');
  set unit(String v) => rec.data['unit'] = v;
  double? get minStock => rec.d('min_stock');
  set minStock(double? v) => rec.data['min_stock'] = v;
  double? get price => rec.d('price');
  set price(double? v) => rec.data['price'] = v;
  String get notes => rec.s('notes');
  set notes(String v) => rec.data['notes'] = v;

  /// Hesaplanan stok (hareketlerin toplamı).
  double stock = 0;

  bool get isLow => minStock != null && stock < minStock!;
}

/// Stok hareketi: giriş (+) ya da çıkış (-). Değiştirilmez, yalnız eklenir
/// veya silinir.
class MaterialMove extends Model {
  MaterialMove(super.rec);

  factory MaterialMove.create(String materialId, double qty) {
    final m = MaterialMove(Rec(table: Tables.moves, id: newId()));
    m.materialId = materialId;
    m.qty = qty;
    m.date = DateTime.now();
    return m;
  }

  String get materialId => rec.s('material_id');
  set materialId(String v) => rec.data['material_id'] = v;
  double get qty => rec.d('qty') ?? 0;
  set qty(double v) => rec.data['qty'] = v;
  DateTime get date => rec.t('date') ?? rec.updatedAt;
  set date(DateTime v) => rec.setT('date', v);
  String get note => rec.s('note');
  set note(String v) => rec.data['note'] = v;
  String get jobId => rec.s('job_id');
  set jobId(String v) => rec.data['job_id'] = v;
  String get jobLabel => rec.s('job_label');
  set jobLabel(String v) => rec.data['job_label'] = v;
  String get author => rec.s('author');
  set author(String v) => rec.data['author'] = v;
}

/// Uygulamayı kullanan kişi. Kimliği Supabase hesabının kimliğidir; ilk
/// girişte kendiliğinden oluşur.
class Member extends Model {
  Member(super.rec);

  factory Member.create(String userId, String email) {
    final m = Member(Rec(table: Tables.members, id: userId));
    m.email = email;
    m.name = email.split('@').first;
    return m;
  }

  Member copy() => Member(rec.copy());

  String get email => rec.s('email');
  set email(String v) => rec.data['email'] = v;
  String get name => rec.s('name');
  set name(String v) => rec.data['name'] = v;
  String get role => rec.s('role');
  set role(String v) => rec.data['role'] = v;
  String get phone => rec.s('phone');
  set phone(String v) => rec.data['phone'] = v;
  DateTime? get lastSeen => rec.t('last_seen');
  set lastSeen(DateTime? v) => rec.setT('last_seen', v);
}

/// Ekip içi mesaj.
class Message extends Model {
  Message(super.rec);

  factory Message.create(String text, String authorId, String authorName) {
    final m = Message(Rec(table: Tables.messages, id: newId()));
    m.text = text;
    m.authorId = authorId;
    m.authorName = authorName;
    m.sentAt = DateTime.now();
    return m;
  }

  String get text => rec.s('text');
  set text(String v) => rec.data['text'] = v;
  String get authorId => rec.s('author_id');
  set authorId(String v) => rec.data['author_id'] = v;
  String get authorName => rec.s('author_name');
  set authorName(String v) => rec.data['author_name'] = v;
  DateTime get sentAt => rec.t('sent_at') ?? rec.updatedAt;
  set sentAt(DateTime v) => rec.setT('sent_at', v);
  String get jobId => rec.s('job_id');
  set jobId(String v) => rec.data['job_id'] = v;
  String get jobLabel => rec.s('job_label');
  set jobLabel(String v) => rec.data['job_label'] = v;
}
