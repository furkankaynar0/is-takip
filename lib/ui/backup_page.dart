import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../data/backup.dart';
import '../data/excel_export.dart';
import '../main.dart';
import 'common.dart';

/// Komple yedek alma ve geri yükleme.
class BackupPage extends StatefulWidget {
  const BackupPage({super.key});

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _busy = false;

  Future<void> _backup() async {
    setState(() => _busy = true);
    try {
      final bytes = await buildBackup(services.db);
      final path = await saveBytes('DMKTakip_yedek', 'zip', bytes);
      if (path != null && mounted) {
        showSnack(
          context,
          'Yedek alındı (${(bytes.length / 1024 / 1024).toStringAsFixed(1)} MB).',
        );
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Yedek alınamadı: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    if (!await confirm(
      context,
      'Yedek geri yüklensin mi?',
      'Yedekteki tüm kayıtlar ve dosyalar geri yüklenir. Aynı kaydın '
          'bugünkü hali varsa yedekteki haliyle değiştirilir ve bu değişiklik '
          'diğer cihazlara da gönderilir. Yedekte olmayan yeni kayıtlar '
          'silinmez.',
      yes: 'Dosya seç',
    )) {
      return;
    }
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'DMK Takip yedeği', extensions: ['zip']),
      ],
    );
    if (file == null) return;
    setState(() => _busy = true);
    try {
      final r = await restoreBackup(
        services.db,
        await file.readAsBytes(),
        services.fileDir,
      );
      if (mounted) {
        showSnack(
          context,
          'Geri yüklendi: ${r.records} kayıt, ${r.files} dosya.',
        );
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Geri yüklenemedi: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Yedek al / geri yükle')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_busy) const LinearProgressIndicator(),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Komple yedek al', style: t.titleMedium),
                      const SizedBox(height: 6),
                      const Text(
                        'İşler, cariler, revizyonlar, mesajlar, üyeler, çöp '
                        'kutusu ve bu cihazdaki tüm dosyalar tek bir .zip '
                        'dosyasına kaydedilir. Bu dosyayı bir flash belleğe, '
                        'Google Drive\'a ya da e-postana kaydet.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : _backup,
                        icon: const Icon(Icons.download),
                        label: const Text('Yedek al'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Yedekten geri yükle', style: t.titleMedium),
                      const SizedBox(height: 6),
                      const Text(
                        'Daha önce aldığın .zip yedeğini seç. Kayıtlar ve '
                        'dosyalar geri gelir ve buluta bağlıysan diğer '
                        'cihazlara da gönderilir.',
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _restore,
                        icon: const Icon(Icons.upload),
                        label: const Text('Yedek dosyası seç'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'İpucu: Buluta bağlıyken veriler zaten Supabase\'de saklanır. '
                'Yine de ayda bir yedek alıp ayrı bir yerde tutman önerilir.',
                style: t.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
