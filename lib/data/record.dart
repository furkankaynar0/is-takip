/// Senkronlanan her kaydın ortak biçimi. Kayıt türüne özel bilgiler [data]
/// içinde durur; böylece cihaz ve bulut tek bir genel tabloyla çalışır.
class Rec {
  Rec({
    required this.table,
    required this.id,
    Map<String, dynamic>? data,
    DateTime? updatedAt,
    this.deleted = false,
    this.dirty = true,
  }) : data = data ?? {},
       updatedAt = updatedAt ?? DateTime.now();

  final String table;
  final String id;
  Map<String, dynamic> data;
  DateTime updatedAt;
  bool deleted;
  bool dirty;

  /// Kayda bağlı dosyaların buluttaki yolları.
  List<String> get files =>
      ((data['files'] as List?) ?? const []).cast<String>().toList();
  set files(List<String> v) => data['files'] = v;

  Rec copy() => Rec(
    table: table,
    id: id,
    data: Map<String, dynamic>.from(data),
    updatedAt: updatedAt,
    deleted: deleted,
    dirty: dirty,
  );

  // Yardımcı okuyucular
  String s(String k) => (data[k] as String?) ?? '';
  double? d(String k) => (data[k] as num?)?.toDouble();
  int? i(String k) => (data[k] as num?)?.toInt();
  DateTime? t(String k) {
    final v = data[k];
    return v is String && v.isNotEmpty ? DateTime.parse(v).toLocal() : null;
  }

  void setT(String k, DateTime? v) => data[k] = v?.toUtc().toIso8601String();

  Map<String, Object?> toRemote() => {
    'id': id,
    'tbl': table,
    'data': data,
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted': deleted,
  };

  factory Rec.fromRemote(Map<String, dynamic> m) => Rec(
    table: m['tbl'] as String,
    id: m['id'] as String,
    data: Map<String, dynamic>.from((m['data'] as Map?) ?? const {}),
    updatedAt: DateTime.parse(m['updated_at'] as String).toLocal(),
    deleted: (m['deleted'] as bool?) ?? false,
    dirty: false,
  );
}

class Tables {
  static const customers = 'customers';
  static const jobs = 'jobs';
  static const revisions = 'revisions';
  static const materials = 'materials';
  static const moves = 'material_moves';
  static const members = 'members';
  static const messages = 'messages';
}

/// Bir kayda (ör. işe) bağlı dosya. [localPath] cihazdaki kopya,
/// [remotePath] buluttaki yedek. Biri boş olabilir: henüz yüklenmemiş ya da
/// henüz indirilmemiş.
class Attachment {
  Attachment({
    required this.id,
    required this.ownerId,
    required this.name,
    this.localPath,
    this.remotePath,
    this.deletedAt,
  });

  final String id;
  final String ownerId;
  final String name;
  String? localPath;
  String? remotePath;

  /// Çöp kutusuna atıldığı zaman (null ise etkin).
  DateTime? deletedAt;

  bool get isImage {
    final n = name.toLowerCase();
    return n.endsWith('.jpg') ||
        n.endsWith('.jpeg') ||
        n.endsWith('.png') ||
        n.endsWith('.webp') ||
        n.endsWith('.heic') ||
        n.endsWith('.gif') ||
        n.endsWith('.bmp');
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'owner_id': ownerId,
    'name': name,
    'local_path': localPath,
    'remote_path': remotePath,
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
  };

  factory Attachment.fromMap(Map<String, Object?> m) => Attachment(
    id: m['id'] as String,
    ownerId: m['owner_id'] as String,
    name: (m['name'] as String?) ?? 'dosya',
    localPath: m['local_path'] as String?,
    remotePath: m['remote_path'] as String?,
    deletedAt: m['deleted_at'] == null
        ? null
        : DateTime.parse(m['deleted_at'] as String).toLocal(),
  );

  /// Buluttaki yol: sahip/dosyaId/güvenli-ad
  static String remotePathFor(String ownerId, String fileId, String name) =>
      '$ownerId/$fileId/${safeFileName(name)}';

  /// Buluttaki yoldan dosya kimliği ve adını çıkarır. Eski biçim
  /// (sahip/id.jpg) da desteklenir.
  static (String id, String name) parseRemote(String path) {
    // Sıkıştırılarak yüklenen dosyaların sonuna .gz eklenir; ad bunsuz.
    final parts = (path.endsWith('.gz')
            ? path.substring(0, path.length - 3)
            : path)
        .split('/');
    if (parts.length >= 3) return (parts[1], parts.sublist(2).join('/'));
    final last = parts.last;
    final dot = last.lastIndexOf('.');
    return (dot > 0 ? last.substring(0, dot) : last, last);
  }
}

/// Bulut depolaması Türkçe karakter ve boşlukları sevmez.
String safeFileName(String name) {
  const map = {
    'ç': 'c',
    'Ç': 'C',
    'ğ': 'g',
    'Ğ': 'G',
    'ı': 'i',
    'İ': 'I',
    'ö': 'o',
    'Ö': 'O',
    'ş': 's',
    'Ş': 'S',
    'ü': 'u',
    'Ü': 'U',
  };
  final b = StringBuffer();
  for (final ch in name.split('')) {
    final m = map[ch] ?? ch;
    b.write(RegExp(r'[A-Za-z0-9._-]').hasMatch(m) ? m : '_');
  }
  var out = b.toString();
  if (out.isEmpty || out.startsWith('.')) out = 'dosya$out';
  return out.length > 100 ? out.substring(out.length - 100) : out;
}
