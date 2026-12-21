import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'excel_export.dart';
import 'models.dart';
import 'record.dart';
import 'report_images.dart';

export 'report_images.dart' show ReportImage, loadReportImages;

/// Çıktı biçimleri.
enum ReportFormat {
  pdf('PDF', 'pdf'),
  xlsx('Excel', 'xlsx'),
  docx('Word', 'docx');

  const ReportFormat(this.label, this.ext);
  final String label;
  final String ext;
}

/// Biçimden bağımsız rapor: başlık ve sayfalar. Her sayfa (ör. her cari)
/// PDF ve Word'de yeni sayfadan başlar, Excel'de ayrı sekme olur.
class Report {
  Report(this.title, this.fileBase, this.pages);

  /// Tek sayfalık rapor (ör. tek iş formu).
  Report.single(this.title, this.fileBase, List<ReportSection> sections)
    : pages = [ReportPage(title, sections)];

  final String title;
  final String fileBase;
  final List<ReportPage> pages;

  List<ReportSection> get sections => [for (final p in pages) ...p.sections];
}

/// Raporun bir sayfası. [name] sayfa başlığı ve Excel sekmesinin adıdır;
/// [heading] verilirse sayfanın en üstünde büyük yazılır.
class ReportPage {
  ReportPage(this.name, this.sections, {this.heading});
  final String name;
  final String? heading;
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

/// Fotoğraflar: her biri adıyla birlikte görüntü olarak basılır.
class ImageSection extends ReportSection {
  ImageSection(super.title, this.images);
  final List<ReportImage> images;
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

/// [images]: [loadReportImages] ile hazırlanmış fotoğraflar. Bunlar çıktıda
/// görüntü olarak yer alır; diğer ekler dosya adıyla listelenir.
Report jobReport(
  Job j,
  List<Revision> revisions,
  List<Attachment> files, {
  List<ReportImage> images = const [],
}) {
  final shown = {for (final im in images) im.fileId};
  final others = [
    for (final f in files)
      if (!shown.contains(f.id)) f,
  ];
  return Report.single(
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
      if (others.isNotEmpty)
        TableSection(
          'Ekli dosyalar',
          const ['Dosya adı'],
          [
            for (final f in others) [f.name],
          ],
        ),
      if (images.isNotEmpty) ImageSection('Fotoğraflar', images),
    ],
  );
}

/// Bir işin çıktıda gereken her şeyi: revizyonları, dosyaları, fotoğrafları.
class JobDetail {
  JobDetail(this.job, this.revisions, this.files, this.images);
  final Job job;
  final List<Revision> revisions;
  final List<Attachment> files;
  final List<ReportImage> images;
}

String _jobHeading(Job j) => [
  if (j.customerNo.isNotEmpty) j.customerNo,
  j.customerName.isEmpty ? '(isimsiz)' : j.customerName,
  if (j.description.isNotEmpty) j.description,
].join(' · ');

/// Bir işin bölümleri; çok işli çıktılarda iş başlığıyla tek blokta.
List<ReportSection> _jobDetailSections(JobDetail d, String heading) {
  final secs = jobReport(
    d.job,
    d.revisions,
    d.files,
    images: d.images,
  ).sections;
  final info = [
    for (final s in secs.take(2))
      if (s is InfoSection) ...s.pairs,
  ];
  return [InfoSection(heading, info), ...secs.skip(2)];
}

/// Carinin sayfa adı: "00030 CEYMAK".
String _customerPageName(String no, String name) =>
    [if (no.isNotEmpty) no, name.isEmpty ? '(isimsiz)' : name].join(' ');

/// Bir sekmedeki (ya da seçilen) işlerin çıktısı: işler carilerine göre
/// gruplanır, her cari kendi sayfasında (Excel'de kendi sekmesinde) olur.
Report jobsReport(String tab, List<JobDetail> list) {
  final groups = <String, List<JobDetail>>{};
  for (final d in list) {
    final j = d.job;
    final key = j.customerId.isNotEmpty
        ? j.customerId
        : '${j.customerNo}\u0000${j.customerName}';
    groups.putIfAbsent(key, () => []).add(d);
  }
  final sorted = groups.values.toList()
    ..sort((a, b) => _customerOrder(a.first.job, b.first.job));
  return Report('İş Listesi - $tab', _fileSafe('isler_$tab'), [
    for (final jobs in sorted)
      () {
        final j = jobs.first.job;
        final name = _customerPageName(j.customerNo, j.customerName);
        return ReportPage(
          name,
          _customerSections(
            j.customerNo,
            j.customerName,
            null,
            jobs,
            jobsTitle: '$tab (${jobs.length} iş)',
          ),
          heading: 'Cari: $name',
        );
      }(),
  ]);
}

int _customerOrder(Job a, Job b) {
  final na = int.tryParse(a.customerNo), nb = int.tryParse(b.customerNo);
  if (na != null && nb != null && na != nb) return na.compareTo(nb);
  final c = a.customerNo.compareTo(b.customerNo);
  return c != 0
      ? c
      : a.customerName.toLowerCase().compareTo(b.customerName.toLowerCase());
}

List<ReportSection> _customerSections(
  String no,
  String name,
  String? address,
  List<JobDetail> jobs, {
  String? jobsTitle,
}) {
  // Para birimlerine göre ayrı toplam.
  final totals = <String, double>{};
  for (final d in jobs) {
    final j = d.job;
    if (j.price != null) {
      totals[j.currency] = (totals[j.currency] ?? 0) + j.price!;
    }
  }
  return [
    InfoSection('Cari', [
      ('Cari No', no),
      ('Ad / Ünvan', name),
      if (address != null) ('Adres', address),
    ]),
    TableSection(
      jobsTitle ?? 'İşler (${jobs.length})',
      const ['Geliş', 'İş tanımı', 'Teslim', 'Durum', 'Ücret'],
      [
        for (final d in jobs)
          [
            _date(d.job.receivedAt),
            d.job.description,
            _date(d.job.dueAt),
            d.job.status,
            _m(d.job.price, d.job.currency),
          ],
        for (final c in Currency.all)
          if (totals.containsKey(c))
            ['', 'TOPLAM (${Currency.label(c)})', '', '', _m(totals[c], c)],
      ],
      flex: const [2, 6, 2, 2, 2],
    ),
    for (var i = 0; i < jobs.length; i++)
      ..._jobDetailSections(
        jobs[i],
        'İş ${i + 1}/${jobs.length} · ${_jobHeading(jobs[i].job)}',
      ),
  ];
}

ReportPage _customerPage(Customer c, List<JobDetail> jobs) {
  final name = _customerPageName(c.no, c.name);
  return ReportPage(
    name,
    _customerSections(c.no, c.name, c.address, jobs),
    heading: 'Cari: $name',
  );
}

/// Tek carinin dökümü: işleri, her işin revizyonları ve fotoğraflarıyla.
Report customerReport(Customer c, List<JobDetail> jobs) => Report(
  'Cari İş Dökümü',
  _fileSafe('cari_${c.no}_${c.name}'),
  [_customerPage(c, jobs)],
);

/// Birden çok carinin dökümü (Cari sekmesi): her cari ayrı sayfada.
Report customersReport(List<(Customer, List<JobDetail>)> list) => Report(
  'Cari Dökümü',
  _fileSafe('cariler'),
  [for (final (c, jobs) in list) _customerPage(c, jobs)],
);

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
  final multi = r.pages.length > 1;
  // Her sayfa (ör. her cari) ayrı MultiPage: yeni sayfadan başlar.
  for (final page in r.pages) {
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
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              pw.Spacer(),
              pw.Text(
                multi ? '${r.title} · ${page.name}' : r.title,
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
          if (page.heading != null) ...[
            pw.SizedBox(height: 10),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 8,
              ),
              color: light,
              child: pw.Text(
                page.heading!,
                style: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 16,
                  color: brown,
                ),
              ),
            ),
          ],
          for (final s in page.sections) ...[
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
            if (s is ImageSection)
              ..._pdfImageRows(s.images)
            else
              switch (s) {
                InfoSection(:final pairs) => pw.Table(
                  columnWidths: const {
                    0: pw.FixedColumnWidth(110),
                    1: pw.FlexColumnWidth(),
                  },
                  border: pw.TableBorder.all(
                    color: PdfColors.grey400,
                    width: 0.5,
                  ),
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
                TableSection(:final headers, :final rows, :final flex) =>
                  pw.Table(
                    columnWidths: {
                      for (var i = 0; i < headers.length; i++)
                        i: pw.FlexColumnWidth((flex?[i] ?? 1).toDouble()),
                    },
                    border: pw.TableBorder.all(
                      color: PdfColors.grey400,
                      width: 0.5,
                    ),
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
                ImageSection() => pw.SizedBox(),
              },
          ],
        ],
      ),
    );
  }
  return doc.save();
}

/// Küçük fotoğraflar yan yana, satırda [_perRow] tane; her biri altında adı.
/// Her satır ayrı öğe ki sayfa sonunda bölünebilsin.
const _perRow = 4;

List<pw.Widget> _pdfImageRows(List<ReportImage> images) {
  const gap = 8.0, cellW = (531 - gap * (_perRow - 1)) / _perRow;
  const box = cellW - 10;
  return [
    for (var i = 0; i < images.length; i += _perRow)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: gap),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            for (var k = i; k < i + _perRow && k < images.length; k++) ...[
              if (k > i) pw.SizedBox(width: gap),
              pw.Container(
                width: cellW,
                padding: const pw.EdgeInsets.all(4),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey400, width: 0.5),
                ),
                child: pw.Column(
                  children: [
                    pw.SizedBox(
                      width: box,
                      height: box,
                      child: pw.Center(
                        child: pw.Image(
                          pw.MemoryImage(images[k].jpeg),
                          fit: pw.BoxFit.contain,
                        ),
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      images[k].name,
                      style: const pw.TextStyle(fontSize: 7),
                      maxLines: 1,
                      overflow: pw.TextOverflow.clip,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
  ];
}

// ---------------- Excel ----------------

const _xlsxBox = 105.0, _xlsxRowPx = 20.0;
const _xlsxWidths = <double>[18, 40, 16, 16, 16];
// Excel'de genişlik karakter sayısıdır; ≈ 7 px/karakter + 5 px.
final _xlsxColPx = [for (final w in _xlsxWidths) w * 7 + 5];

/// Excel sekme adı: en çok 31 karakter, : \\ / ? * [ ] ve tırnak yok,
/// ve diğer sekmelerden farklı.
String _sheetName(String name, Set<String> used) {
  var base = name
      .replaceAll(RegExp(r'''[:\\/?*\[\]<>&"']'''), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (base.isEmpty) base = 'Sayfa';
  String cut(String s, int n) => s.length <= n ? s : s.substring(0, n).trim();
  var out = cut(base, 31);
  for (var i = 2; used.contains(out.toLowerCase()); i++) {
    final suffix = ' ($i)';
    out = '${cut(base, 31 - suffix.length)}$suffix';
  }
  used.add(out.toLowerCase());
  return out;
}

/// Her rapor sayfası (ör. her cari) ayrı Excel sekmesi olur.
List<int> renderXlsx(Report r) {
  final used = <String>{};
  final sheets = <SheetSpec>[];
  final pics = <String, List<XlsxPicture>>{};
  for (final page in r.pages) {
    final name = _sheetName(page.name, used);
    final (rows, sheetPics) = _xlsxRows(r, page);
    sheets.add(SheetSpec(name, const [], rows, widths: _xlsxWidths));
    if (sheetPics.isNotEmpty) pics[name] = sheetPics;
  }
  final xlsx = buildXlsx(sheets);
  return embedXlsxPictures(xlsx, pics, colPx: _xlsxColPx, rowPx: _xlsxRowPx);
}

(List<List<Object?>>, List<XlsxPicture>) _xlsxRows(Report r, ReportPage page) {
  final pics = <XlsxPicture>[];
  final rows = <List<Object?>>[
    [companyName, r.title],
    if (page.heading != null) [page.heading],
    [],
  ];
  for (final s in page.sections) {
    rows.add([s.title.toUpperCase()]);
    switch (s) {
      case InfoSection(:final pairs):
        for (final (k, v) in pairs) {
          rows.add([k, v]);
        }
      case TableSection(:final headers, rows: final data):
        rows.add(headers);
        rows.addAll(data);
      case ImageSection(:final images):
        // Her sütuna bir küçük fotoğraf (ortalanmış), altında adı.
        final perRow = _xlsxColPx.length;
        for (var i = 0; i < images.length; i += perRow) {
          // buildXlsx ilk satırı başlıklara ayırdığı için +1.
          final top = rows.length + 1;
          var x = 0.0;
          final names = <String>[];
          for (var c = 0; c < perRow; c++) {
            final k = i + c;
            if (k < images.length) {
              final (w, h) = images[k].fit(_xlsxBox, _xlsxBox);
              final colW = _xlsxColPx[c];
              pics.add(
                XlsxPicture(top, images[k], w, h, x: x + (colW - w) / 2),
              );
              names.add(images[k].name);
            }
            x += _xlsxColPx[c];
          }
          // Fotoğrafların kapladığı satırları boş bırak, sonra adlar.
          final skip = (_xlsxBox / _xlsxRowPx).ceil();
          for (var j = 0; j < skip; j++) {
            rows.add([]);
          }
          rows.add(names);
        }
    }
    rows.add([]);
  }
  rows.add(['Oluşturma', _dt.format(DateTime.now())]);
  return (rows, pics);
}

// ---------------- Word (.docx) ----------------

List<int> renderDocx(Report r) {
  const esc = xmlEsc;
  final media = <List<int>>[];
  // Küçük satır içi resim: en fazla 3,6 x 3,6 cm.
  String picture(ReportImage im) {
    media.add(im.jpeg);
    final n = media.length;
    final (w, h) = im.fit(136, 136); // 96 dpi'de ≈ 3,6 cm
    final cx = emu(w), cy = emu(h);
    return '<w:p><w:pPr><w:jc w:val="center"/><w:spacing w:after="0"/></w:pPr>'
        '<w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">'
        '<wp:extent cx="$cx" cy="$cy"/><wp:docPr id="$n" name="Resim $n"/>'
        '<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>'
        '<a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">'
        '<pic:pic><pic:nvPicPr><pic:cNvPr id="$n" name="${esc(im.name)}"/><pic:cNvPicPr/></pic:nvPicPr>'
        '<pic:blipFill><a:blip r:embed="rIdResim$n"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>'
        '<pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>'
        '</a:graphicData></a:graphic></wp:inline></w:drawing></w:r></w:p>';
  }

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
  for (var pi = 0; pi < r.pages.length; pi++) {
    final page = r.pages[pi];
    // Her sayfa (ör. her cari) yeni sayfadan başlar.
    if (pi > 0) body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
    if (page.heading != null) {
      body.write(
        '<w:p><w:pPr><w:shd w:val="clear" w:color="auto" w:fill="EAD9C6"/>'
        '<w:spacing w:before="120" w:after="120"/></w:pPr>'
        '${run(page.heading!, bold: true, size: 32, color: '6F4E37')}</w:p>',
      );
    }
    for (final s in page.sections) {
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
        case ImageSection(:final images):
          // Kenarlıksız tablo: satırda 4 fotoğraf, her birinin altında adı.
          const per = 4, colW = 9906 ~/ per;
          String imgCell(ReportImage? im) =>
              '<w:tc><w:tcPr><w:tcW w:w="$colW" w:type="dxa"/></w:tcPr>'
              '${im == null ? para('', after: 0) : '${picture(im)}<w:p><w:pPr><w:jc w:val="center"/><w:spacing w:after="120"/></w:pPr>${run(im.name, size: 14, color: '666666')}</w:p>'}'
              '</w:tc>';
          body.write(
            '<w:tbl><w:tblPr><w:tblW w:w="5000" w:type="pct"/>'
            '<w:tblLayout w:type="fixed"/></w:tblPr>'
            '<w:tblGrid>${'<w:gridCol w:w="$colW"/>' * per}</w:tblGrid>'
            '${[
              for (var i = 0; i < images.length; i += per) '<w:tr>${[for (var k = i; k < i + per; k++) imgCell(k < images.length ? images[k] : null)].join()}</w:tr>',
            ].join()}</w:tbl>',
          );
      }
      body.write(para(''));
    }
  }

  final documentXml =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" '
      'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
      'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">'
      '<w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
      '<w:pgMar w:top="1000" w:right="1000" w:bottom="1000" w:left="1000" '
      'w:header="500" w:footer="500" w:gutter="0"/></w:sectPr></w:body></w:document>';
  const contentTypes =
      '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
      '<Default Extension="xml" ContentType="application/xml"/>'
      '<Default Extension="jpeg" ContentType="image/jpeg"/>'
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
  add(
    'word/_rels/document.xml.rels',
    '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '${[for (var i = 1; i <= media.length; i++) '<Relationship Id="rIdResim$i" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" Target="media/resim$i.jpeg"/>'].join()}'
        '</Relationships>',
  );
  for (var i = 0; i < media.length; i++) {
    archive.addFile(
      ArchiveFile('word/media/resim${i + 1}.jpeg', media[i].length, media[i]),
    );
  }
  return ZipEncoder().encode(archive)!;
}
