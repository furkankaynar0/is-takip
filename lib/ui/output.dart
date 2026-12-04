import 'package:flutter/services.dart' show rootBundle;
import 'package:material_ui/material_ui.dart';

import '../data/excel_export.dart';
import '../data/reports.dart';
import 'common.dart';

/// "Çıktı al" düğmesi: PDF, Excel ya da Word seçtirir ve kaydeder/paylaşır.
class OutputButton extends StatelessWidget {
  const OutputButton({
    super.key,
    required this.report,
    this.label = 'Çıktı al',
  });

  /// Raporu hazırlar (null dönerse işlem iptal).
  final Future<Report?> Function() report;
  final String label;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<ReportFormat>(
      tooltip: label,
      icon: const Icon(Icons.print_outlined),
      onSelected: (f) => exportReport(context, report, f),
      itemBuilder: (_) => [
        for (final f in ReportFormat.values)
          PopupMenuItem(
            value: f,
            child: Row(
              children: [
                Icon(switch (f) {
                  ReportFormat.pdf => Icons.picture_as_pdf_outlined,
                  ReportFormat.xlsx => Icons.table_chart_outlined,
                  ReportFormat.docx => Icons.description_outlined,
                }),
                const SizedBox(width: 12),
                Text('${f.label} olarak çıktı'),
              ],
            ),
          ),
      ],
    );
  }
}

Future<void> exportReport(
  BuildContext context,
  Future<Report?> Function() build,
  ReportFormat f,
) async {
  try {
    final r = await build();
    if (r == null) return;
    final List<int> bytes;
    switch (f) {
      case ReportFormat.pdf:
        final font = (await rootBundle.load('assets/fonts/DejaVuSans.ttf'))
            .buffer
            .asUint8List();
        final bold = (await rootBundle.load('assets/fonts/DejaVuSans-Bold.ttf'))
            .buffer
            .asUint8List();
        final logo = (await rootBundle.load('assets/logo/mark.png')).buffer
            .asUint8List();
        bytes = await renderPdf(r, font: font, bold: bold, logo: logo);
      case ReportFormat.xlsx:
        bytes = renderXlsx(r);
      case ReportFormat.docx:
        bytes = renderDocx(r);
    }
    final path = await saveBytes(r.fileBase, f.ext, bytes);
    if (path != null && context.mounted) {
      showSnack(context, '${f.label} çıktısı hazır.');
    }
  } catch (e) {
    if (context.mounted) showSnack(context, 'Çıktı alınamadı: $e');
  }
}
