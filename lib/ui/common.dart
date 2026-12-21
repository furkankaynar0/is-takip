import 'package:material_ui/material_ui.dart';

import '../data/sync_service.dart';
import '../main.dart';
import 'brand.dart';
import 'calculator.dart';
import 'settings_page.dart';
import 'backup_page.dart';
import 'setup_page.dart';
import 'trash_page.dart';

void showSnack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Future<bool> confirm(
  BuildContext context,
  String title,
  String body, {
  String yes = 'Evet',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

/// Sayfaların üst çubuğu: logo, başlık, senkron, Excel ve menü.
AppBar pageAppBar(
  BuildContext context,
  String title, {
  VoidCallback? onExport,
  String exportTip = 'Excel\'e aktar (.xlsx)',
  List<Widget> extra = const [],
}) {
  return AppBar(
    title: Row(
      mainAxisSize: MainAxisSize.min,
      children: [const BrandMark(), const SizedBox(width: 10), Text(title)],
    ),
    actions: [
      const SyncIndicator(),
      ...extra,
      IconButton(
        tooltip: 'Hesap makinesi',
        icon: const Icon(Icons.calculate_outlined),
        onPressed: () => showCalculator(context),
      ),
      if (onExport != null)
        IconButton(
          tooltip: exportTip,
          icon: const Icon(Icons.table_view_outlined),
          onPressed: onExport,
        ),
      const SettingsMenu(),
    ],
  );
}

class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.hint, required this.onChanged});

  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search),
      hintText: hint,
      border: const OutlineInputBorder(),
      isDense: true,
    ),
    onChanged: onChanged,
  );
}

class SyncIndicator extends StatelessWidget {
  const SyncIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = services.sync;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final (icon, text) = switch (sync.state) {
          SyncState.off => (
            Icons.cloud_off_outlined,
            'Senkron kapalı (yalnız bu cihaz)',
          ),
          SyncState.idle => (
            Icons.cloud_done_outlined,
            sync.lastSyncAt == null
                ? 'Senkron hazır'
                : 'Senkron tamam (${TimeOfDay.fromDateTime(sync.lastSyncAt!).format(context)})',
          ),
          SyncState.syncing => (Icons.sync, 'Eşitleniyor...'),
          SyncState.offline => (
            Icons.wifi_off,
            'İnternet yok. Değişiklikler cihazda saklanıyor.',
          ),
          SyncState.error => (
            Icons.error_outline,
            'Senkron hatası: ${sync.lastError ?? ''}',
          ),
        };
        return IconButton(
          tooltip: text,
          icon: Icon(
            icon,
            color: sync.state == SyncState.error
                ? Theme.of(context).colorScheme.error
                : null,
          ),
          onPressed: () {
            if (sync.state != SyncState.off) sync.syncNow();
            showSnack(context, text);
          },
        );
      },
    );
  }
}

class SettingsMenu extends StatelessWidget {
  const SettingsMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final email = services.userEmail;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      onSelected: (v) async {
        switch (v) {
          case 'settings':
            await Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SettingsPage()));
          case 'trash':
            await Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const TrashPage()));
          case 'backup':
            await Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const BackupPage()));
          case 'theme':
            final mode = await pickThemeMode(
              context,
              services.settings.themeMode.value,
            );
            if (mode != null) await services.settings.setThemeMode(mode);
          case 'cloud':
            await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const SetupPage(fromSettings: true),
              ),
            );
          case 'logout':
            await services.signOut();
          case 'disconnect':
            await services.disconnectCloud();
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'settings',
          child: ListTile(
            leading: Icon(Icons.person_outline),
            title: Text('Ayarlar (adın)'),
          ),
        ),
        const PopupMenuItem(
          value: 'trash',
          child: ListTile(
            leading: Icon(Icons.delete_outline),
            title: Text('Çöp kutusu'),
          ),
        ),
        const PopupMenuItem(
          value: 'backup',
          child: ListTile(
            leading: Icon(Icons.settings_backup_restore),
            title: Text('Yedek al / geri yükle'),
          ),
        ),
        const PopupMenuItem(
          value: 'theme',
          child: ListTile(
            leading: Icon(Icons.palette_outlined),
            title: Text('Tema (açık / koyu)'),
          ),
        ),
        const PopupMenuItem(
          value: 'cloud',
          child: ListTile(
            leading: Icon(Icons.cloud_outlined),
            title: Text('Bulut ayarları'),
          ),
        ),
        if (email != null)
          const PopupMenuItem(value: 'logout', child: Text('Çıkış yap')),
        if (services.settings.isCloudConfigured)
          const PopupMenuItem(
            value: 'disconnect',
            child: Text('Buluttan ayrıl (yalnız bu cihaz)'),
          ),
      ],
    );
  }
}

/// Excel benzeri tablo kabı: iki yönde kaydırılır, ekranı doldurur.
class GridScroll extends StatelessWidget {
  const GridScroll({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Scrollbar(
        thumbVisibility: true,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 88),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Tablo görünümü için ortak stil.
DataTable styledTable(
  BuildContext context, {
  required List<DataColumn> columns,
  required List<DataRow> rows,
  int? sortColumnIndex,
  bool sortAscending = true,
  bool checkboxes = false,
  ValueSetter<bool?>? onSelectAll,
}) {
  final theme = Theme.of(context);
  return DataTable(
    sortColumnIndex: sortColumnIndex,
    sortAscending: sortAscending,
    headingRowColor: WidgetStatePropertyAll(
      theme.colorScheme.primaryContainer.withValues(alpha: 0.6),
    ),
    columnSpacing: 20,
    showCheckboxColumn: checkboxes,
    onSelectAll: onSelectAll,
    dataRowMinHeight: 40,
    dataRowMaxHeight: 56,
    border: TableBorder(
      horizontalInside: BorderSide(color: theme.dividerColor, width: 0.5),
      verticalInside: BorderSide(color: theme.dividerColor, width: 0.5),
    ),
    columns: columns,
    rows: rows,
  );
}

bool isWide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;
