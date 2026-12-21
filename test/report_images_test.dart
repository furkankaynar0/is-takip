import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:is_takip/data/models.dart';
import 'package:is_takip/data/record.dart';
import 'package:is_takip/data/reports.dart';

void main() {
  test('fotoğraflar PDF, Word ve Excel çıktısına gömülür', () async {
    await initializeDateFormatting('tr_TR');
    final dir = Directory.systemTemp.createTempSync('rapor');
    // Şeffaf, yatay bir PNG ve dikey bir JPEG.
    final png = img.Image(width: 800, height: 400, numChannels: 4);
    img.fillCircle(
      png,
      x: 400,
      y: 200,
      radius: 150,
      color: img.ColorRgba8(230, 90, 20, 255),
    );
    File('${dir.path}/yatay.png').writeAsBytesSync(img.encodePng(png));
    final jpg = img.Image(width: 300, height: 900);
    img.fill(jpg, color: img.ColorRgb8(20, 160, 160));
    File('${dir.path}/dikey.jpg').writeAsBytesSync(img.encodeJpg(jpg));

    for (var i = 0; i < 4; i++) {
      final e = img.Image(width: 600, height: 400 + i * 150);
      img.fill(e, color: img.ColorRgb8(60 * i, 100, 200 - 40 * i));
      File('${dir.path}/ek$i.jpg').writeAsBytesSync(img.encodeJpg(e));
    }
    final photo = Platform.environment['TEST_PHOTO'];
    final files = [
      if (photo != null)
        Attachment(
          id: 'p',
          ownerId: 'j',
          name: 'scaled_710046.jpg',
          localPath: photo,
        ),
      Attachment(
        id: 'a',
        ownerId: 'j',
        name: 'yatay.png',
        localPath: '${dir.path}/yatay.png',
      ),
      Attachment(
        id: 'b',
        ownerId: 'j',
        name: 'dikey.jpg',
        localPath: '${dir.path}/dikey.jpg',
      ),
      for (var i = 0; i < 4; i++)
        Attachment(
          id: 'e$i',
          ownerId: 'j',
          name: 'ek$i.jpg',
          localPath: '${dir.path}/ek$i.jpg',
        ),
      Attachment(id: 'c', ownerId: 'j', name: 'inmemis.jpg'),
      Attachment(
        id: 'd',
        ownerId: 'j',
        name: 'teklif.pdf',
        localPath: '${dir.path}/yok.pdf',
      ),
    ];
    final images = await loadReportImages(files);
    expect(images.map((e) => e.fileId), [
      if (photo != null) 'p',
      'a',
      'b',
      for (var i = 0; i < 4; i++) 'e$i',
    ]);

    final j = Job.create()
      ..customerNo = '00030'
      ..customerName = 'CEYMAK'
      ..description = 'Zımba 12cm sabah teslim olacak';
    final r = jobReport(j, const [], files, images: images);
    final font = File('assets/fonts/DejaVuSans.ttf').readAsBytesSync();
    final bold = File('assets/fonts/DejaVuSans-Bold.ttf').readAsBytesSync();
    final out = Platform.environment['OUT_DIR'] ?? dir.path;
    File('$out/is.pdf')
        .writeAsBytesSync(await renderPdf(r, font: font, bold: bold));
    final docx = renderDocx(r);
    File('$out/is.docx').writeAsBytesSync(docx);
    final xlsx = renderXlsx(r);
    File('$out/is.xlsx').writeAsBytesSync(xlsx);

    final d = ZipDecoder().decodeBytes(docx);
    expect(
      d.files.where((f) => f.name.startsWith('word/media/')).length,
      images.length,
    );
    final x = ZipDecoder().decodeBytes(xlsx);
    expect(
      x.files.where((f) => f.name.startsWith('xl/media/')).length,
      images.length,
    );
    expect(x.findFile('xl/drawings/dmk_cizim1.xml'), isNotNull);

    // İki cari: her biri kendi sayfasında / sekmesinde, kendi fotoğraflarıyla.
    final k = Job.create()
      ..customerNo = '00031'
      ..customerName = 'KARMAK'
      ..description = 'Pres kalıbı';
    final many = jobsReport('İşler', [
      JobDetail(j, const [], files, images),
      JobDetail(k, const [], const [], images.take(2).toList()),
    ]);
    File('$out/cariler.pdf')
        .writeAsBytesSync(await renderPdf(many, font: font, bold: bold));
    File('$out/cariler.docx').writeAsBytesSync(renderDocx(many));
    final mx = renderXlsx(many);
    File('$out/cariler.xlsx').writeAsBytesSync(mx);
    final mz = ZipDecoder().decodeBytes(mx);
    expect(mz.findFile('xl/drawings/dmk_cizim1.xml'), isNotNull);
    expect(mz.findFile('xl/drawings/dmk_cizim2.xml'), isNotNull);
    expect(
      mz.files.where((f) => f.name.startsWith('xl/media/')).length,
      images.length + 2,
    );
  });
}
