import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/record.dart';
import '../main.dart';
import 'common.dart';
import 'format.dart';

const _keepDays = 30;

/// Çöp kutusu: silinen her şey 30 gün burada bekler, sonra kalıcı silinir.
class TrashPage extends StatefulWidget {
  const TrashPage({super.key});

  @override
  State<TrashPage> createState() => _TrashPageState();
}

class _Item {
  _Item({
    required this.kind,
    required this.title,
    required this.deletedAt,
    this.rec,
    this.file,
    this.icon = Icons.description_outlined,
  });
  final String kind;
  final String title;
  final DateTime deletedAt;
  final Rec? rec;
  final Attachment? file;
  final IconData icon;
}

class _TrashPageState extends State<TrashPage> {
  List<_Item> _items = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    services.db.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    services.db.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final items = <_Item>[];
    final names = <String, String>{};
    for (final r in await services.db.trashed()) {
      final (kind, title, icon) = switch (r.table) {
        Tables.jobs => (
          'İş',
          '${Job(r).customerName} · ${Job(r).description}',
          Icons.assignment_outlined,
        ),
        Tables.customers => ('Cari', Customer(r).label, Icons.person_outline),
        Tables.revisions => (
          'Revizyon',
          'R${Revision(r).no} · ${Revision(r).description}',
          Icons.history_edu_outlined,
        ),
        Tables.messages => (
          'Mesaj',
          '${Message(r).authorName}: ${Message(r).text}',
          Icons.chat_bubble_outline,
        ),
        Tables.members => ('Üye', Member(r).name, Icons.badge_outlined),
        Tables.materials => (
          'Malzeme',
          StockItem(r).name,
          Icons.inventory_2_outlined,
        ),
        _ => ('Kayıt', r.id, Icons.description_outlined),
      };
      items.add(
        _Item(
          kind: kind,
          title: title,
          deletedAt: r.updatedAt,
          rec: r,
          icon: icon,
        ),
      );
    }
    for (final f in await services.db.trashedFiles()) {
      var owner = names[f.ownerId];
      if (owner == null) {
        final o = await services.db.get(f.ownerId);
        owner = o == null ? '' : Job(o).customerName;
        names[f.ownerId] = owner;
      }
      items.add(
        _Item(
          kind: 'Dosya',
          title: owner.isEmpty ? f.name : '${f.name} ($owner)',
          deletedAt: f.deletedAt!,
          file: f,
          icon: Icons.attach_file,
        ),
      );
    }
    items.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _restore(_Item it) async {
    if (it.rec != null) {
      await services.db.restore(it.rec!);
    } else {
      await services.db.restoreFile(it.file!);
      final owner = await services.db.get(it.file!.ownerId);
      if (owner != null) {
        if (owner.deleted) owner.deleted = false; // dosyanın işi de geri gelsin
        await services.db.save(owner);
      }
    }
    if (mounted) showSnack(context, '${it.kind} geri alındı.');
  }

  Future<void> _purge(_Item it) async {
    if (!await confirm(
      context,
      'Kalıcı olarak silinsin mi?',
      'Bu işlem geri alınamaz. Tüm cihazlardan ve buluttan silinir.',
      yes: 'Kalıcı sil',
    )) {
      return;
    }
    await _purgeOne(it);
  }

  Future<void> _purgeOne(_Item it) async {
    if (it.rec != null) {
      await services.db.purge(it.rec!);
    } else {
      await services.db.removeFile(it.file!);
      final owner = await services.db.get(it.file!.ownerId);
      if (owner != null) await services.db.save(owner);
    }
  }

  Future<void> _emptyAll() async {
    if (!await confirm(
      context,
      'Çöp kutusu boşaltılsın mı?',
      '${_items.length} öğe kalıcı olarak silinir. Bu işlem geri alınamaz.',
      yes: 'Boşalt',
    )) {
      return;
    }
    for (final it in List.of(_items)) {
      await _purgeOne(it);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Çöp kutusu'),
        actions: [
          if (_items.isNotEmpty)
            TextButton.icon(
              onPressed: _emptyAll,
              style: TextButton.styleFrom(foregroundColor: Colors.white),
              icon: const Icon(Icons.delete_forever_outlined),
              label: const Text('Boşalt'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  color: cs.secondaryContainer,
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'Silinen işler, cariler, revizyonlar, mesajlar ve dosyalar '
                    'burada $_keepDays gün bekler, sonra kendiliğinden kalıcı '
                    'olarak silinir.',
                    style: TextStyle(color: cs.onSecondaryContainer),
                  ),
                ),
                Expanded(
                  child: _items.isEmpty
                      ? const Center(child: Text('Çöp kutusu boş.'))
                      : ListView.separated(
                          itemCount: _items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final it = _items[i];
                            final left =
                                _keepDays -
                                DateTime.now().difference(it.deletedAt).inDays;
                            return ListTile(
                              leading: Icon(it.icon),
                              title: Text(
                                it.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${it.kind} · ${fmtDate(it.deletedAt)} silindi · '
                                '${left <= 0 ? 'bugün' : '$left gün sonra'} kalıcı silinir',
                              ),
                              trailing: Wrap(
                                spacing: 4,
                                children: [
                                  TextButton.icon(
                                    onPressed: () => _restore(it),
                                    icon: const Icon(Icons.restore),
                                    label: const Text('Geri al'),
                                  ),
                                  IconButton(
                                    tooltip: 'Kalıcı sil',
                                    icon: Icon(
                                      Icons.delete_forever_outlined,
                                      color: cs.error,
                                    ),
                                    onPressed: () => _purge(it),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
