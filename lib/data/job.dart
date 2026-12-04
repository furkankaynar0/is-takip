/// Bir iş kaydı.
class Job {
  Job({
    required this.id,
    this.customerName = '',
    this.phone = '',
    this.description = '',
    required this.receivedAt,
    this.dueAt,
    this.status = JobStatus.waiting,
    this.price,
    this.assignee = '',
    this.photos = const [],
    required this.updatedAt,
    this.deleted = false,
    this.dirty = true,
  });

  final String id;
  String customerName;
  String phone;
  String description;
  DateTime receivedAt;
  DateTime? dueAt;
  String status;
  double? price;
  String assignee;

  /// Buluttaki fotoğraf yolları (Supabase Storage).
  List<String> photos;
  DateTime updatedAt;
  bool deleted;

  /// Yerelde değişti, henüz buluta gönderilmedi.
  bool dirty;

  /// Cihazdaki fotoğraf sayısı (listede göstermek için, kaydedilmez).
  int photoCount = 0;

  bool get isOverdue =>
      dueAt != null &&
      !JobStatus.closed.contains(status) &&
      dueAt!.isBefore(DateTime.now().subtract(const Duration(days: 1)));

  Job copy() => Job.fromLocal(toLocal())..photoCount = photoCount;

  // ---- Yerel veritabanı (SQLite) ----
  Map<String, Object?> toLocal() => {
        'id': id,
        'customer_name': customerName,
        'phone': phone,
        'description': description,
        'received_at': receivedAt.toUtc().toIso8601String(),
        'due_at': dueAt?.toUtc().toIso8601String(),
        'status': status,
        'price': price,
        'assignee': assignee,
        'photos': photos.join('\n'),
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted ? 1 : 0,
        'dirty': dirty ? 1 : 0,
      };

  factory Job.fromLocal(Map<String, Object?> m) => Job(
        id: m['id'] as String,
        customerName: (m['customer_name'] as String?) ?? '',
        phone: (m['phone'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        receivedAt: DateTime.parse(m['received_at'] as String).toLocal(),
        dueAt: m['due_at'] == null
            ? null
            : DateTime.parse(m['due_at'] as String).toLocal(),
        status: (m['status'] as String?) ?? JobStatus.waiting,
        price: (m['price'] as num?)?.toDouble(),
        assignee: (m['assignee'] as String?) ?? '',
        photos: ((m['photos'] as String?) ?? '')
            .split('\n')
            .where((e) => e.isNotEmpty)
            .toList(),
        updatedAt: DateTime.parse(m['updated_at'] as String).toLocal(),
        deleted: (m['deleted'] as int? ?? 0) == 1,
        dirty: (m['dirty'] as int? ?? 0) == 1,
      );

  // ---- Bulut (Supabase) ----
  Map<String, Object?> toRemote() => {
        'id': id,
        'customer_name': customerName,
        'phone': phone,
        'description': description,
        'received_at': receivedAt.toUtc().toIso8601String(),
        'due_at': dueAt?.toUtc().toIso8601String(),
        'status': status,
        'price': price,
        'assignee': assignee,
        'photos': photos,
        'updated_at': updatedAt.toUtc().toIso8601String(),
        'deleted': deleted,
      };

  factory Job.fromRemote(Map<String, dynamic> m) => Job(
        id: m['id'] as String,
        customerName: (m['customer_name'] as String?) ?? '',
        phone: (m['phone'] as String?) ?? '',
        description: (m['description'] as String?) ?? '',
        receivedAt: DateTime.parse(m['received_at'] as String).toLocal(),
        dueAt: m['due_at'] == null
            ? null
            : DateTime.parse(m['due_at'] as String).toLocal(),
        status: (m['status'] as String?) ?? JobStatus.waiting,
        price: (m['price'] as num?)?.toDouble(),
        assignee: (m['assignee'] as String?) ?? '',
        photos: ((m['photos'] as List?) ?? const []).cast<String>(),
        updatedAt: DateTime.parse(m['updated_at'] as String).toLocal(),
        deleted: (m['deleted'] as bool?) ?? false,
        dirty: false,
      );
}

class JobStatus {
  static const waiting = 'Bekliyor';
  static const inProgress = 'Yapılıyor';
  static const done = 'Tamamlandı';
  static const delivered = 'Teslim edildi';
  static const cancelled = 'İptal';

  static const all = [waiting, inProgress, done, delivered, cancelled];
  static const closed = [done, delivered, cancelled];
}

/// Bir işe bağlı fotoğraf. [localPath] cihazdaki dosya, [remotePath] buluttaki
/// yol. Biri boş olabilir: henüz yüklenmemiş ya da henüz indirilmemiş.
class JobPhoto {
  JobPhoto({
    required this.id,
    required this.jobId,
    this.localPath,
    this.remotePath,
  });

  final String id;
  final String jobId;
  String? localPath;
  String? remotePath;

  Map<String, Object?> toMap() => {
        'id': id,
        'job_id': jobId,
        'local_path': localPath,
        'remote_path': remotePath,
      };

  factory JobPhoto.fromMap(Map<String, Object?> m) => JobPhoto(
        id: m['id'] as String,
        jobId: m['job_id'] as String,
        localPath: m['local_path'] as String?,
        remotePath: m['remote_path'] as String?,
      );
}
