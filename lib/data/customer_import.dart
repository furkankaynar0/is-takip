import 'package:excel/excel.dart' as xl;

import 'local_db.dart';
import 'models.dart';
import 'repo.dart';

class ImportResult {
  ImportResult(this.added, this.updated, this.skipped);
  final int added;
  final int updated;
  final int skipped;
}

/// Excel'den cari içe aktarır. İlk satır başlık olmalı; "Cari No" ve
/// "Ad / Ünvan" (ya da "Ad", "Ünvan", "Müşteri") sütunları aranır. Aynı cari
/// numarası varsa güncellenir, yoksa eklenir.
Future<ImportResult> importCustomersXlsx(
    LocalDb db, Repo repo, List<int> bytes) async {
  final excel = xl.Excel.decodeBytes(bytes);
  if (excel.tables.isEmpty) throw const FormatException('Dosyada sayfa yok.');
  final sheet = excel.tables.values.first;
  if (sheet.maxRows < 2) throw const FormatException('Dosyada satır yok.');

  String cellText(xl.Data? d) {
    final v = d?.value;
    return switch (v) {
      null => '',
      xl.TextCellValue(:final value) => value.toString(),
      xl.IntCellValue(:final value) => '$value',
      xl.DoubleCellValue(:final value) =>
        value == value.roundToDouble() ? '${value.toInt()}' : '$value',
      _ => v.toString(),
    }
        .trim();
  }

  String norm(String s) => s
      .toLowerCase()
      .replaceAll('ı', 'i')
      .replaceAll('İ', 'i')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ş', 's')
      .replaceAll('ç', 'c')
      .replaceAll('ğ', 'g')
      .replaceAll(RegExp(r'[^a-z0-9]'), '');

  final header = sheet.rows.first.map(cellText).map(norm).toList();
  int col(List<String> names) {
    for (final n in names) {
      final i = header.indexOf(n);
      if (i >= 0) return i;
    }
    return -1;
  }

  final cNo = col(['carino', 'cari', 'no', 'carikodu', 'kod']);
  final cName = col(['adunvan', 'ad', 'unvan', 'musteri', 'adsoyad', 'firma']);
  final cPhone = col(['telefon', 'tel', 'gsm', 'cep']);
  final cEmail = col(['eposta', 'email', 'mail']);
  final cAddr = col(['adres']);
  final cTax = col(['vergino', 'vergi', 'tc', 'vkn', 'vergitc']);
  final cNotes = col(['notlar', 'not', 'aciklama']);
  if (cName < 0) {
    throw const FormatException(
        'İlk satırda "Ad / Ünvan" (ya da "Müşteri") başlığı bulunamadı.');
  }

  final byNo = {
    for (final c in await repo.customers()) normalizeNo(c.no): c,
  };
  var next = int.parse(await repo.nextCustomerNo());
  var added = 0, updated = 0, skipped = 0;

  for (final row in sheet.rows.skip(1)) {
    String at(int i) => i < 0 || i >= row.length ? '' : cellText(row[i]);
    final name = at(cName);
    if (name.isEmpty) {
      skipped++;
      continue;
    }
    var no = at(cNo);
    final existing = no.isEmpty ? null : byNo[normalizeNo(no)];
    final c = existing?.copy() ?? Customer.create(no.isEmpty ? '${next++}' : no);
    c.name = name;
    if (at(cPhone).isNotEmpty) c.phone = at(cPhone);
    if (at(cEmail).isNotEmpty) c.email = at(cEmail);
    if (at(cAddr).isNotEmpty) c.address = at(cAddr);
    if (at(cTax).isNotEmpty) c.taxNo = at(cTax);
    if (at(cNotes).isNotEmpty) c.notes = at(cNotes);
    await db.save(c.rec);
    byNo[normalizeNo(c.no)] = c;
    if (existing == null) {
      added++;
    } else {
      updated++;
    }
  }
  return ImportResult(added, updated, skipped);
}
