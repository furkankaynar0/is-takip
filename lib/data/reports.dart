import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'excel_export.dart';
import 'models.dart';
import 'record.dart';

/// Çıktı biçimleri.
enum ReportFormat {
  pdf('PDF', 'pdf'),
  xlsx('Excel', 'xlsx'),
  docx('Word', 'docx');

  const ReportFormat(this.label, this.ext);
  final String label;
  final String ext;
}

/// Biçimden bağımsız rapor: başlık, bilgi blokları ve tablolar.
class Report {
  Report(this.title, this.fileBase, this.sections);
  final String title;
  final String fileBase;
  final List<ReportSection> sections;
}

sealed class ReportSection {
  ReportSection(this.title);
  final String title;
}

class InfoSection extends ReportSection {
  InfoSection(super.title, this.pairs);
  final List<(String, String)> pairs;
}

class TableSection extends ReportSection {
  TableSection(super.title, this.headers, this.rows, {this.flex});
  final List<String> headers;
  final List<List<String>> rows;
  final List<int>? flex;
}

const companyName = 'Deniz Makina Kalıp';
final _d = DateFormat('dd.MM.yyyy', 'tr_TR');
final _dt = DateFormat('dd.MM.yyyy HH:mm', 'tr_TR');
String _date(DateTime? d) => d == null ? '' : _d.format(d);
String _m(double? v, [String cur = Currency.tl]) => v == null
    ? ''
    : NumberFormat.currency(
        locale: 'tr_TR',
        symbol: Currency.symbol(cur),
      ).format(v);
String _q(double? v) => v == null
    ? ''
    : v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toString().replaceAll('.', ',');

String _fileSafe(String s) => safeFileName(s.replaceAll(' ', '_'));

Report jobReport(Job j, List<Revision> revisions, List<Attachment> files) {
  return Report(
    'İş Formu',
    _fileSafe(
      'is_${j.customerNo.isEmpty ? '' : '${j.customerNo}_'}${j.customerName}',
    ),
    [
      InfoSection('Müşteri', [
        ('Cari No', j.customerNo),
        ('Müşteri', j.customerName),
      ]),
      InfoSection('İş bilgileri', [
        ('İş tanımı', j.description),
        ('Geliş tarihi', _date(j.receivedAt)),
        ('Teslim tarihi', _date(j.dueAt)),
        ('Durum', j.status),
        ('Sorumlu', j.assignee),
        if (j.createdBy.isNotEmpty) ('Kaydeden', j.createdBy),
        if (j.priority) ('Öncelik', 'Öncelikli'),
      ]),
      if (j.items.isNotEmpty)
        TableSection(
          'Ücret (${Currency.label(j.currency)})',
          const ['Kalem', 'Adet', 'Birim ücret', 'Tutar'],
          [
            for (final it in j.items)
              [
                it.name,
                _q(it.qty ?? 1),
                _m(it.unit, j.currency),
                _m(it.total, j.currency),
              ],
            if (j.paid > 0) ...[
              ['Toplam', '', '', _m(j.price, j.currency)],
              for (final x in j.payments)
                [
                  'Alınan${x.note.isEmpty ? '' : ' (${x.note})'}',
                  '',
                  '',
                  '- ${_m(x.amount, j.currency)}',
                ],
              ['KALAN', '', '', _m(j.balance, j.currency)],
            ] else
              ['TOPLAM', '', '', _m(j.price, j.currency)],
          ],
          flex: const [6, 1, 2, 2],
        ),
      if (revisions.isNotEmpty)
        TableSection(
          'Revizyonlar',
          const ['No', 'Tarih', 'Açıklama', 'Kaydeden'],
          [
            for (final r in revisions.reversed)
              ['R${r.no}', _date(r.date), r.description, r.author],
          ],
          flex: const [1, 2, 6, 2],
        ),
      if (files.isNotEmpty)
        TableSection(
          'Ekli dosyalar',
          const ['Dosya adı'],
          [
            for (final f in files) [f.name],
          ],
        ),
    ],
  );
}

Report customerReport(Customer c, List<Job> jobs) {
  // Para birimlerine göre ayrı toplam.
  final totals = <String, double>{};
  for (final j in jobs) {
    if (j.price != null) {
      totals[j.currency] = (totals[j.currency] ?? 0) + j.price!;
    }
  }
  return Report('Cari İş Dökümü', _fileSafe('cari_${c.no}_${c.name}'), [
    InfoSection('Cari', [
      ('Cari No', c.no),
      ('Ad / Ünvan', c.name),
      ('Adres', c.address),
    ]),
    TableSection(
      'İşler (${jobs.length})',
      const ['Geliş', 'İş tanımı', 'Teslim', 'Durum', 'Ücret'],
      [
        for (final j in jobs)
          [
            _date(j.receivedAt),
            j.description,
            _date(j.dueAt),
            j.status,
            _m(j.price, j.currency),
          ],
        for (final c in Currency.all)
          if (totals.containsKey(c))
            ['', 'TOPLAM (${Currency.label(c)})', '', '', _m(totals[c], c)],
      ],
      flex: const [2, 6, 2, 2, 2],
    ),
  ]);
}

// ---------------- PDF ----------------

Future<Uint8List> renderPdf(
  Report r, {
  required Uint8List font,
  required Uint8List bold,
  Uint8List? logo,
}) async {
  final theme = pw.ThemeData.withFont(
    base: pw.Font.ttf(ByteData.sublistView(font)),
    bold: pw.Font.ttf(ByteData.sublistView(bold)),
  );
  const brown = PdfColor.fromInt(0xFF6F4E37);
  const light = PdfColor.fromInt(0xFFEAD9C6);
  final doc = pw.Document(theme: theme, title: r.title, author: companyName);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      header: (ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: brown, width: 1.5)),
        ),
        child: pw.Row(
          children: [
            if (logo != null) pw.Image(pw.MemoryImage(logo), height: 28),
            if (logo != null) pw.SizedBox(width: 10),
            pw.Text(
              companyName,
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13),
            ),
            pw.Spacer(),
            pw.Text(
              r.title,
              style: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 13,
                color: brown,
              ),
            ),
          ],
        ),
      ),
      footer: (ctx) => pw.Row(
        children: [
          pw.Text(
            'Oluşturma: ${_dt.format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
          pw.Spacer(),
          pw.Text(
            'Sayfa ${ctx.pageNumber} / ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
      build: (ctx) => [
        for (final s in r.sections) ...[
          pw.SizedBox(height: 14),
          pw.Text(
            s.title,
            style: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              fontSize: 12,
              color: brown,
            ),
          ),
          pw.SizedBox(height: 6),
          switch (s) {
            InfoSection(:final pairs) => pw.Table(
              columnWidths: const {
                0: pw.FixedColumnWidth(110),
                1: pw.FlexColumnWidth(),
              },
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              children: [
                for (final (k, v) in pairs)
                  pw.TableRow(
                    children: [
                      pw.Container(
                        color: light,
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(
                          k,
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(
                          v,
                          style: const pw.TextStyle(fontSize: 10),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            TableSection(:final headers, :final rows, :final flex) => pw.Table(
              columnWidths: {
                for (var i = 0; i < headers.length; i++)
                  i: pw.FlexColumnWidth((flex?[i] ?? 1).toDouble()),
              },
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: light),
                  children: [
                    for (final h in headers)
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(
                          h,
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 10,
                          ),
                        ),
                      ),
                  ],
                ),
                for (final row in rows)
                  pw.TableRow(
                    children: [
                      for (final c in row)
                        pw.Padding(
                          padding: const pw.EdgeInsets.all(5),
                          child: pw.Text(
                            c,
                            style: const pw.TextStyle(fontSize: 9),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          },
        ],
      ],
    ),
  );
  return doc.save();
}

// ---------------- Excel ----------------

List<int> renderXlsx(Report r) {
  final rows = <List<Object?>>[
    [companyName, r.title],
    [],
  ];
  for (final s in r.sections) {
    rows.add([s.title.toUpperCase()]);
    switch (s) {
      case InfoSection(:final pairs):
        for (final (k, v) in pairs) {
          rows.add([k, v]);
        }
      case TableSection(:final headers, rows: final data):
        rows.add(headers);
        rows.addAll(data);
    }
    rows.add([]);
  }
  rows.add(['Oluşturma', _dt.format(DateTime.now())]);
  return buildXlsx([
    SheetSpec(r.title, const [], rows, widths: const [18, 40, 16, 16, 16]),
  ]);
}

// ---------------- Word (.docx) ----------------

List<int> renderDocx(Report r) {
  String esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');
  String run(String t, {bool bold = false, int size = 20, String? color}) =>
      '<w:r><w:rPr>${bold ? '<w:b/>' : ''}'
      '${color != null ? '<w:color w:val="$color"/>' : ''}'
      '<w:sz w:val="$size"/></w:rPr>'
      '<w:t xml:space="preserve">${esc(t)}</w:t></w:r>';
  String para(String runs, {int after = 80}) =>
      '<w:p><w:pPr><w:spacing w:after="$after"/></w:pPr>$runs</w:p>';
  String cell(String t, {bool bold = false, String? fill, int? width}) =>
      '<w:tc><w:tcPr>${width != null ? '<w:tcW w:w="$width" w:type="dxa"/>' : ''}'
      '${fill != null ? '<w:shd w:val="clear" w:color="auto" w:fill="$fill"/>' : ''}'
      '</w:tcPr>${para(run(t, bold: bold, size: 18), after: 0)}</w:tc>';
  String table(List<String> rows) =>
      '<w:tbl><w:tblPr><w:tblW w:w="5000" w:type="pct"/><w:tblBorders>'
      '${['top', 'left', 'bottom', 'right', 'insideH', 'insideV'].map((b) => '<w:$b w:val="single" w:sz="4" w:space="0" w:color="A0A0A0"/>').join()}'
      '</w:tblBorders></w:tblPr>${rows.join()}</w:tbl>';

  final body = StringBuffer()
    ..write(
      para(
        run(companyName, bold: true, size: 26) +
            run('    ${r.title}', bold: true, size: 26, color: '6F4E37'),
      ),
    )
    ..write(
      para(
        run(
          'Oluşturma: ${_dt.format(DateTime.now())}',
          size: 16,
          color: '666666',
        ),
      ),
    );
  for (final s in r.sections) {
    body.write(
      para(run(s.title, bold: true, size: 24, color: '6F4E37'), after: 60),
    );
    switch (s) {
      case InfoSection(:final pairs):
        body.write(
          table([
            for (final (k, v) in pairs)
              '<w:tr>${cell(k, bold: true, fill: 'EAD9C6', width: 2200)}${cell(v)}</w:tr>',
          ]),
        );
      case TableSection(:final headers, :final rows):
        body.write(
          table([
            '<w:tr>${headers.map((h) => cell(h, bold: true, fill: 'EAD9C6')).join()}</w:tr>',
            for (final row in rows)
              '<w:tr>${row.map((c) => cell(c)).join()}</w:tr>',
          ]),
        );
    }
    body.write(para(''));
  }

  final documentXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
      '<w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1000" w:right="1000" w:bottom="1000" w:left="1000" '
      'w:header="500" w:footer="500" w:gutter="0"/></w:sectPr></w:body></w:document>';
  const contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
      '</Types>';
  const rels =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
      '</Relationships>';

  final archive = Archive();
  void add(String name, String content) {
    final bytes = utf8.encode(content);
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('[Content_Types].xml', contentTypes);
  add('_rels/.rels', rels);
  add('word/document.xml', documentXml);
  return ZipEncoder().encode(archive)!;
}
