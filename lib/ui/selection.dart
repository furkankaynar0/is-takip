import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/record.dart';
import '../data/reports.dart';
import '../main.dart';
import 'common.dart';
import 'output.dart';

/// İşlerin çıktı için gereken ayrıntılarını (revizyon, dosya, fotoğraf) yükler.
Future<List<JobDetail>> loadJobDetails(List<Job> jobs) async => [
  for (final j in jobs)
    await () async {
      final files = await services.db.filesOf(j.id);
      return JobDetail(
        j,
        await services.repo.revisionsOf(j.id),
        files,
        await loadReportImages(files),
      );
    }(),
];

/// Seçim varken sayfanın üst çubuğunun yerine geçen çubuk:
/// kaç kayıt seçildi, tümünü seç, çıktı al, seçilenleri sil.
AppBar selectionAppBar(
  BuildContext context, {
  required int selected,
  required int total,
  required String noun,
  required VoidCallback onClear,
  required VoidCallback onSelectAll,
  required VoidCallback onDelete,
  required Future<Report?> Function() report,
}) {
  final cs = Theme.of(context).colorScheme;
  final dark = Theme.of(context).brightness == Brightness.dark;
  final wide = isWide(context);
  final all = selected >= total;
  // Açık temada koyu turkuaz + beyaz; koyu temada turkuaz vurgu.
  final bg = dark ? cs.secondary : const Color(0xFF3D6F73);
  final fg = dark ? cs.onSecondary : Colors.white;
  final red = cs.error;
  return AppBar(
    backgroundColor: bg,
    foregroundColor: fg,
    iconTheme: IconThemeData(color: fg),
    actionsIconTheme: IconThemeData(color: fg),
    leading: IconButton(
      tooltip: 'Seçimi kapat',
      icon: const Icon(Icons.close),
      onPressed: onClear,
    ),
    titleSpacing: 0,
    title: Text('$selected $noun seçildi'),
    actions: [
      if (wide)
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: fg),
          onPressed: all ? onClear : onSelectAll,
          icon: Icon(all ? Icons.deselect : Icons.select_all),
          label: Text(all ? 'Seçimi temizle' : 'Tümünü seç ($total)'),
        )
      else
        IconButton(
          tooltip: all ? 'Seçimi temizle' : 'Tümünü seç ($total)',
          icon: Icon(all ? Icons.deselect : Icons.select_all),
          onPressed: all ? onClear : onSelectAll,
        ),
      OutputButton(label: 'Seçilenlerin çıktısı', report: report),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: wide
            ? FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: red,
                  foregroundColor: cs.onError,
                ),
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Seçilenleri sil'),
              )
            : IconButton.filled(
                tooltip: 'Seçilenleri sil',
                style: IconButton.styleFrom(
                  backgroundColor: red,
                  foregroundColor: cs.onError,
                ),
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
      ),
    ],
  );
}

/// Önce onay ister, sonra kayıtları çöp kutusuna taşır. Silindiyse true döner.
Future<bool> confirmDelete(
  BuildContext context,
  List<Rec> recs, {
  required String noun,
  String? note,
}) async {
  final n = recs.length;
  if (n == 0) return false;
  final ok = await confirm(
    context,
    '$n $noun silinsin mi?',
    note ??
        'Seçilenler çöp kutusuna taşınacak. 30 gün içinde çöp kutusundan '
            'geri alabilirsin.',
    yes: 'Sil',
  );
  if (!ok || !context.mounted) return false;
  for (final r in recs) {
    await services.db.delete(r);
  }
  if (context.mounted) {
    showSnack(context, '$n $noun çöp kutusuna taşındı.');
  }
  return true;
}
