import 'dart:io';

import 'package:excel/excel.dart' as xl;
import 'package:file_selector/file_selector.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'job.dart';

/// İş listesini .xlsx dosyasına çevirir.
List<int> buildJobsXlsx(List<Job> jobs) {
  final excel = xl.Excel.createExcel();
  const sheetName = 'İşler';
  excel.rename(excel.getDefaultSheet()!, sheetName);
  final sheet = excel[sheetName];

  const headers = [
    'Müşteri',
    'Telefon',
    'İş tanımı',
    'Geliş tarihi',
    'Teslim tarihi',
    'Durum',
    'Ücret (₺)',
    'Sorumlu',
    'Fotoğraf sayısı',
    'Son değişiklik',
  ];
  final headerStyle = xl.CellStyle(
    bold: true,
    backgroundColorHex: xl.ExcelColor.fromHexString('#D9E1F2'),
  );
  for (var i = 0; i < headers.length; i++) {
    final cell =
        sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
    cell.value = xl.TextCellValue(headers[i]);
    cell.cellStyle = headerStyle;
  }

  xl.CellValue date(DateTime d) =>
      xl.DateCellValue(year: d.year, month: d.month, day: d.day);

  for (var r = 0; r < jobs.length; r++) {
    final j = jobs[r];
    final values = <xl.CellValue?>[
      xl.TextCellValue(j.customerName),
      xl.TextCellValue(j.phone),
      xl.TextCellValue(j.description),
      date(j.receivedAt),
      j.dueAt == null ? null : date(j.dueAt!),
      xl.TextCellValue(j.status),
      j.price == null ? null : xl.DoubleCellValue(j.price!),
      xl.TextCellValue(j.assignee),
      xl.IntCellValue(j.photoCount),
      xl.TextCellValue(DateFormat('dd.MM.yyyy HH:mm').format(j.updatedAt)),
    ];
    for (var c = 0; c < values.length; c++) {
      if (values[c] == null) continue;
      sheet
          .cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1))
          .value = values[c];
    }
  }

  const widths = [24.0, 16.0, 40.0, 14.0, 14.0, 14.0, 12.0, 16.0, 10.0, 18.0];
  for (var i = 0; i < widths.length; i++) {
    sheet.setColumnWidth(i, widths[i]);
  }
  return excel.save()!;
}

/// Dosyayı kaydeder. Windows'ta "Farklı kaydet" penceresi açılır, Android'de
/// paylaşma menüsü (Drive, WhatsApp, e-posta...) açılır.
/// Kaydedilen yolu döndürür, vazgeçilirse null.
Future<String?> exportJobs(List<Job> jobs) async {
  final bytes = buildJobsXlsx(jobs);
  final name = 'isler_${DateFormat('yyyy-MM-dd_HHmm').format(DateTime.now())}.xlsx';

  if (Platform.isAndroid || Platform.isIOS) {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path)],
      subject: 'İş listesi',
    ));
    return file.path;
  }

  final location = await getSaveLocation(
    suggestedName: name,
    acceptedTypeGroups: const [
      XTypeGroup(label: 'Excel', extensions: ['xlsx']),
    ],
  );
  if (location == null) return null;
  var path = location.path;
  if (!path.toLowerCase().endsWith('.xlsx')) path = '$path.xlsx';
  await File(path).writeAsBytes(bytes);
  return path;
}
