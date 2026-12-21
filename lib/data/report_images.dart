import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:image/image.dart' as img;

import 'record.dart';

/// Çıktılara (PDF, Word, Excel) gömülecek bir fotoğraf. Her biçimde aynı
/// çalışsın diye JPEG'e çevrilmiş ve küçültülmüş hâlidir.
class ReportImage {
  ReportImage(this.fileId, this.name, this.jpeg, this.width, this.height);
  final String fileId;
  final String name;
  final Uint8List jpeg;
  final int width;
  final int height;

  /// En fazla [maxW] x [maxH] kutusuna oranı bozmadan sığan boyut.
  (double, double) fit(double maxW, double maxH) {
    final s = math.min(maxW / width, maxH / height);
    return (width * s, height * s);
  }
}

/// Fotoğrafları çıktıda bu kadar pikselden büyük tutmaya gerek yok;
/// dosya boyutu küçük kalır.
const _maxSide = 800;

/// Cihazda inmiş olan resim eklerini okur, çevirir ve küçültür. Okunamayan
/// (henüz inmemiş ya da desteklenmeyen biçimdeki) resimler atlanır; onlar
/// çıktıda yine dosya adıyla listelenir.
Future<List<ReportImage>> loadReportImages(List<Attachment> files) async {
  final out = <ReportImage>[];
  for (final f in files) {
    if (!f.isImage) continue;
    final path = f.localPath;
    if (path == null || !File(path).existsSync()) continue;
    try {
      // Büyük fotoğrafları çözmek zaman alır; ekran donmasın diye arka planda.
      final r = await Isolate.run(() => _prepare(path));
      if (r != null) out.add(ReportImage(f.id, f.name, r.$1, r.$2, r.$3));
    } catch (_) {
      // Bozuk ya da desteklenmeyen dosya: adıyla listelenir.
    }
  }
  return out;
}

(Uint8List, int, int)? _prepare(String path) {
  final bytes = File(path).readAsBytesSync();
  var im = img.decodeImage(bytes);
  if (im == null) return null;
  im = img.bakeOrientation(im); // telefon fotoğrafları yan durmasın
  if (im.width > _maxSide || im.height > _maxSide) {
    im = im.width >= im.height
        ? img.copyResize(im, width: _maxSide)
        : img.copyResize(im, height: _maxSide);
  }
  if (im.hasAlpha) {
    // JPEG'de şeffaflık yok; beyaz zemin üstüne koy.
    final bg = img.Image(width: im.width, height: im.height);
    img.fill(bg, color: img.ColorRgb8(255, 255, 255));
    im = img.compositeImage(bg, im);
  }
  return (img.encodeJpg(im, quality: 85), im.width, im.height);
}

String xmlEsc(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// 1 piksel = 9525 EMU (Office ölçü birimi).
int emu(double px) => (px * 9525).round();

/// Excel'deki bir fotoğrafın yeri: sol üst köşesinin satırı (0'dan), soldan
/// uzaklığı ve boyutu (piksel).
class XlsxPicture {
  XlsxPicture(this.row, this.image, this.width, this.height, {this.x = 0});
  final int row;
  final double x;
  final ReportImage image;
  final double width;
  final double height;
}

/// [px] uzunluğun, verilen hücre boyutlarıyla hangi hücrede ve hücre içinde
/// kaç pikselde bittiği. Liste bitince son boyut tekrar edilir.
(int, double) _cellAt(double px, List<double> sizes) {
  var i = 0;
  var left = px;
  while (true) {
    final s = sizes[math.min(i, sizes.length - 1)];
    if (left < s) return (i, left);
    left -= s;
    i++;
  }
}

/// Hazır .xlsx dosyasının sekmelerine fotoğrafları ekler: [pics] sekme
/// adından o sekmenin fotoğraflarına. (excel paketi resim desteklemediği için
/// çizim parçaları elle eklenir.)
/// [colPx]: sütun genişlikleri (piksel), [rowPx]: satır yüksekliği (piksel).
List<int> embedXlsxPictures(
  List<int> xlsx,
  Map<String, List<XlsxPicture>> pics, {
  required List<double> colPx,
  double rowPx = 20,
}) {
  if (pics.values.every((l) => l.isEmpty)) return xlsx;
  final src = ZipDecoder().decodeBytes(xlsx);
  final changed = <String, String>{};
  String? read(String name) {
    if (changed.containsKey(name)) return changed[name];
    final f = src.findFile(name);
    return f == null ? null : utf8.decode(f.content as List<int>);
  }

  // Sekme adı → sekme dosyası.
  String unesc(String s) => s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
  final wb = read('xl/workbook.xml') ?? '';
  final wbRels = read('xl/_rels/workbook.xml.rels') ?? '';
  final targets = <String, String>{};
  for (final m in RegExp(r'<Relationship\b[^>]*>').allMatches(wbRels)) {
    final tag = m[0]!;
    final id = RegExp(r'\bId="([^"]+)"').firstMatch(tag)?[1];
    final t = RegExp(r'\bTarget="([^"]+)"').firstMatch(tag)?[1];
    if (id != null && t != null) {
      targets[id] = t.startsWith('/') ? t.substring(1) : 'xl/$t';
    }
  }
  final sheetPaths = <String, String>{};
  for (final m in RegExp(r'<sheet\b[^>]*>').allMatches(wb)) {
    final tag = m[0]!;
    final name = RegExp(r'\bname="([^"]*)"').firstMatch(tag)?[1];
    final rid = RegExp(r'\br:id="([^"]+)"').firstMatch(tag)?[1];
    final path = targets[rid];
    if (name != null && path != null) sheetPaths[unesc(name)] = path;
  }

  const relNs =
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  var types = read('[Content_Types].xml')!;
  if (!RegExp(r'Extension="jpeg"', caseSensitive: false).hasMatch(types)) {
    types = types.replaceFirst(
      '</Types>',
      '<Default Extension="jpeg" ContentType="image/jpeg"/></Types>',
    );
  }
  final media = <ReportImage>[];
  var drawingNo = 0;
  for (final entry in pics.entries) {
    if (entry.value.isEmpty) continue;
    final sheetPath =
        sheetPaths[entry.key] ??
        (sheetPaths.length == 1 ? sheetPaths.values.first : null);
    if (sheetPath == null || read(sheetPath) == null) continue;
    drawingNo++;
    final dn = drawingNo;
    final sheetDir = sheetPath.substring(0, sheetPath.lastIndexOf('/'));
    final sheetFile = sheetPath.substring(sheetPath.lastIndexOf('/') + 1);
    final sheetRelsPath = '$sheetDir/_rels/$sheetFile.rels';

    // Sayfaya <drawing> ekle (şemadaki sırasına uygun yere).
    var sheet = read(sheetPath)!;
    final root = RegExp(r'<worksheet\b[^>]*>').firstMatch(sheet)!;
    if (!root[0]!.contains('xmlns:r=')) {
      sheet = sheet.replaceRange(
        root.start,
        root.end,
        root[0]!.replaceFirst('<worksheet', '<worksheet xmlns:r="$relNs"'),
      );
    }
    // Satır yüksekliğini sabitle ki fotoğrafın kapladığı satır sayısı her
    // programda aynı olsun (15 pt = 20 px).
    if (!sheet.contains('<sheetFormatPr')) {
      final pt = rowPx * 0.75;
      final i = sheet.contains('<cols>')
          ? sheet.indexOf('<cols>')
          : sheet.indexOf('<sheetData');
      sheet = sheet.replaceRange(
        i,
        i,
        '<sheetFormatPr defaultRowHeight="$pt" customHeight="1"/>',
      );
    }
    const drawingRid = 'rIdDmkResim';
    var at = sheet.indexOf('</worksheet>');
    for (final tag in [
      '<legacyDrawing',
      '<legacyDrawingHF',
      '<picture',
      '<oleObjects',
      '<controls',
      '<webPublishItems',
      '<tableParts',
      '<extLst',
    ]) {
      final i = sheet.indexOf(tag);
      if (i >= 0 && i < at) at = i;
    }
    sheet = sheet.replaceRange(at, at, '<drawing r:id="$drawingRid"/>');
    changed[sheetPath] = sheet;

    final drawingRel =
        '<Relationship Id="$drawingRid" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" '
        'Target="../drawings/dmk_cizim$dn.xml"/>';
    // excel paketinin şablonu var olmayan bir çizime bağlantı bırakıyor;
    // Excel onarım uyarısı vermesin diye o bağlantı silinir.
    final sheetRels = read(sheetRelsPath)?.replaceAllMapped(
      RegExp(r'<Relationship\b[^>]*Target="\.\./drawings/([^"]+)"[^>]*/>'),
      (m) => src.findFile('xl/drawings/${m[1]}') == null ? '' : m[0]!,
    );
    changed[sheetRelsPath] = sheetRels == null
        ? '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
              '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
              '$drawingRel</Relationships>'
        : sheetRels.replaceFirst(
            '</Relationships>',
            '$drawingRel</Relationships>',
          );

    // Çizim: her fotoğraf bir hücreye bağlı, sabit boyutlu.
    final anchors = StringBuffer();
    final rels = StringBuffer();
    final list = entry.value;
    for (var i = 0; i < list.length; i++) {
      final p = list[i];
      media.add(p.image);
      final n = i + 1, m = media.length;
      final cx = emu(p.width), cy = emu(p.height);
      // İki hücreli bağlantı (Excel'in kendi yazdığı biçim): sağ alt köşe de
      // hücre + kayma olarak verilir. Sütun genişliği ve satır yüksekliği
      // piksel olarak varsayılır (Excel varsayılanı satır = 20 px).
      final (fromCol, fromColOff) = _cellAt(p.x, colPx);
      final (toCol, toColOff) = _cellAt(p.x + p.width, colPx);
      final (toRow, toRowOff) = _cellAt(p.height, List.filled(1, rowPx));
      anchors.write(
        '<xdr:twoCellAnchor editAs="oneCell">'
        '<xdr:from><xdr:col>$fromCol</xdr:col><xdr:colOff>${emu(fromColOff)}</xdr:colOff>'
        '<xdr:row>${p.row}</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from>'
        '<xdr:to><xdr:col>$toCol</xdr:col><xdr:colOff>${emu(toColOff)}</xdr:colOff>'
        '<xdr:row>${p.row + toRow}</xdr:row><xdr:rowOff>${emu(toRowOff)}</xdr:rowOff></xdr:to>'
        '<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="${n + 1}" name="${xmlEsc(p.image.name)}"/>'
        '<xdr:cNvPicPr><a:picLocks noChangeAspect="1"/></xdr:cNvPicPr></xdr:nvPicPr>'
        '<xdr:blipFill><a:blip r:embed="rIdResim$n"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill>'
        '<xdr:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm>'
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic>'
        '<xdr:clientData/></xdr:twoCellAnchor>',
      );
      rels.write(
        '<Relationship Id="rIdResim$n" '
        'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/image" '
        'Target="../media/dmk_resim$m.jpeg"/>',
      );
    }
    changed['xl/drawings/dmk_cizim$dn.xml'] =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<xdr:wsDr xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:r="$relNs">$anchors</xdr:wsDr>';
    changed['xl/drawings/_rels/dmk_cizim$dn.xml.rels'] =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '$rels</Relationships>';
    types = types.replaceFirst(
      '</Types>',
      '<Override PartName="/xl/drawings/dmk_cizim$dn.xml" '
          'ContentType="application/vnd.openxmlformats-officedocument.drawing+xml"/></Types>',
    );
  }
  if (media.isEmpty) return xlsx;
  // Var olmayan parçaların tür kayıtlarını da kaldır.
  types = types.replaceAllMapped(
    RegExp(r'<Override\b[^>]*PartName="/(xl/drawings/[^"]+)"[^>]*/>'),
    (m) =>
        src.findFile(m[1]!) == null && !changed.containsKey(m[1]) ? '' : m[0]!,
  );
  changed['[Content_Types].xml'] = types;

  final out = Archive();
  void addBytes(String name, List<int> data) =>
      out.addFile(ArchiveFile(name, data.length, data));
  // [Content_Types].xml önce gelsin (bazı programlar bunu bekler).
  addBytes(
    '[Content_Types].xml',
    utf8.encode(changed.remove('[Content_Types].xml')!),
  );
  for (final f in src.files) {
    if (!f.isFile || f.name == '[Content_Types].xml') continue;
    if (changed.containsKey(f.name)) continue;
    addBytes(f.name, f.content as List<int>);
  }
  for (final e in changed.entries) {
    addBytes(e.key, utf8.encode(e.value));
  }
  for (var i = 0; i < media.length; i++) {
    addBytes('xl/media/dmk_resim${i + 1}.jpeg', media[i].jpeg);
  }
  return ZipEncoder().encode(out)!;
}
