import 'dart:io';

import 'package:excel/excel.dart' as xl;
import 'package:file_selector/file_selector.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'models.dart';

/// Excel'e yazılacak bir sayfa.
class SheetSpec {
  SheetSpec(this.name, this.headers, this.rows, {this.widths});
  final String name;
  final List<String> headers;
  final List<List<Object?>> rows; // String, num, DateTime ya da null
  final List<double>? widths;
}

List<int> buildXlsx(List<SheetSpec> sheets) {
  final excel = xl.Excel.createExcel();
  final defaultName = excel.getDefaultSheet()!;
  final headerStyle = xl.CellStyle(
    bold: true,
    backgroundColorHex: xl.ExcelColor.fromHexString('#EAD9C6'),
  );
  for (var si = 0; si < sheets.length; si++) {
    final spec = sheets[si];
    if (si == 0) excel.rename(defaultName, spec.name);
    final sheet = excel[spec.name];
    for (var c = 0; c < spec.headers.length; c++) {
      final cell = sheet.cell(
        xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
      );
      cell.value = xl.TextCellValue(spec.headers[c]);
      cell.cellStyle = headerStyle;
    }
    for (var r = 0; r < spec.rows.length; r++) {
      final row = spec.rows[r];
      for (var c = 0; c < row.length; c++) {
        final v = row[c];
        final xl.CellValue? cv = switch (v) {
          null => null,
          final DateTime d => xl.DateCellValue(
            year: d.year,
            month: d.month,
            day: d.day,
          ),
          final int n => xl.IntCellValue(n),
          final num n => xl.DoubleCellValue(n.toDouble()),
          _ => xl.TextCellValue('$v'),
        };
        if (cv == null) continue;
        sheet
                .cell(
                  xl.CellIndex.indexByColumnRow(
                    columnIndex: c,
                    rowIndex: r + 1,
                  ),
                )
                .value =
            cv;
      }
    }
    final widths = spec.widths;
    if (widths != null) {
      for (var i = 0; i < widths.length; i++) {
        sheet.setColumnWidth(i, widths[i]);
      }
    }
  }
  return excel.save()!;
}

final _stamp = DateFormat('dd.MM.yyyy HH:mm');

SheetSpec jobsSheet(List<Job> jobs) => SheetSpec(
  'İşler',
  const [
    'Cari No',
    'Müşteri',
    'İş tanımı',
    'Geliş tarihi',
    'Teslim tarihi',
    'Durum',
    'Ücret',
    'Para birimi',
    'Alınan',
    'Kalan',
    'Öncelikli',
    'Sorumlu',
    'Kaydeden',
    'Revizyon',
    'Dosya',
    'Son değişiklik',
  ],
  [
    for (final j in jobs)
      [
        j.customerNo,
        j.customerName,
        j.description,
        j.receivedAt,
        j.dueAt,
        j.status,
        j.price,
        Currency.label(j.currency),
        j.paid > 0 ? j.paid : null,
        j.paid > 0 ? j.balance : null,
        j.priority ? 'Evet' : '',
        j.assignee,
        j.createdBy,
        j.revisionCount,
        j.fileCount,
        _stamp.format(j.updatedAt),
      ],
  ],
  widths: const [10, 24, 40, 14, 14, 14, 12, 10, 12, 12, 10, 16, 16, 10, 8, 18],
);

SheetSpec customersSheet(List<Customer> list) => SheetSpec(
  'Cariler',
  const ['Cari No', 'Ad / Ünvan', 'Adres', 'Notlar'],
  [
    for (final c in list) [c.no, c.name, c.address, c.notes],
  ],
  widths: const [10, 30, 40, 30],
);

SheetSpec stockSheet(List<StockItem> list) => SheetSpec(
  'Malzemeler',
  const [
    'Kod',
    'Malzeme',
    'Birim',
    'Stok',
    'Asgari stok',
    'Birim fiyat (₺)',
    'Notlar',
  ],
  [
    for (final m in list)
      [m.code, m.name, m.unit, m.stock, m.minStock, m.price, m.notes],
  ],
  widths: const [12, 30, 10, 10, 12, 14, 30],
);

SheetSpec movesSheet(List<(MaterialMove, StockItem?)> list) => SheetSpec(
  'Stok hareketleri',
  const [
    'Tarih',
    'Kod',
    'Malzeme',
    'Giriş',
    'Çıkış',
    'İş',
    'Açıklama',
    'Kaydeden',
  ],
  [
    for (final (m, s) in list)
      [
        m.date,
        s?.code ?? '',
        s?.name ?? '',
        m.qty > 0 ? m.qty : null,
        m.qty < 0 ? -m.qty : null,
        m.jobLabel,
        m.note,
        m.author,
      ],
  ],
  widths: const [14, 12, 30, 10, 10, 24, 30, 14],
);

/// Dosyayı kaydeder. Windows'ta "Farklı kaydet" penceresi açılır, Android'de
/// paylaşma menüsü (Drive, WhatsApp, e-posta...) açılır.
/// Kaydedilen yolu döndürür, vazgeçilirse null.
Future<String?> saveXlsx(String baseName, List<SheetSpec> sheets) =>
    saveBytes(baseName, 'xlsx', buildXlsx(sheets));

const _typeLabels = {
  'xlsx': 'Excel',
  'pdf': 'PDF',
  'docx': 'Word',
  'zip': 'Yedek dosyası',
};

/// Baytları dosya olarak kaydeder (Windows) ya da paylaşır (Android).
Future<String?> saveBytes(String baseName, String ext, List<int> bytes) async {
  final name =
      '${baseName}_${DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now())}.$ext';

  if (Platform.isAndroid || Platform.isIOS) {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], subject: name),
    );
    return file.path;
  }

  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: [
      XTypeGroup(label: _typeLabels[ext] ?? ext, extensions: [ext]),
    ],
  );
  if (location == null) return null;
  var path = location.path;
  if (!path.toLowerCase().endsWith('.$ext')) path = '$path.$ext';
  await File(path).writeAsBytes(bytes);
  return path;
}
