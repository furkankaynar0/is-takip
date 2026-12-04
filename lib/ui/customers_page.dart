import 'package:material_ui/material_ui.dart';

import 'package:file_selector/file_selector.dart';

import '../data/customer_import.dart';
import '../data/excel_export.dart';
import '../data/models.dart';
import '../data/repo.dart';
import '../main.dart';
import 'common.dart';
import 'customer_form_page.dart';
import 'format.dart';

/// Cari listesi. Arama kutusuna numara yazınca o cari en üstte gelir;
/// Enter'a basınca doğrudan açılır.
class CustomersPage extends StatefulWidget {
  const CustomersPage({super.key});

  @override
  State<CustomersPage> createState() => _CustomersPageState();
}

class _CustomersPageState extends State<CustomersPage> {
  List<Customer> _all = [];
  Map<String, int> _jobCounts = {};
  String _q = '';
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
    final list = await services.repo.customers();
    final counts = <String, int>{};
    for (final j in await services.repo.jobs()) {
      if (j.customerId.isNotEmpty) {
        counts[j.customerId] = (counts[j.customerId] ?? 0) + 1;
      }
    }
    if (!mounted) return;
    setState(() {
      _all = list;
      _jobCounts = counts;
      _loading = false;
    });
  }

  List<Customer> get _visible {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return _all;
    final exact = <Customer>[], rest = <Customer>[];
    for (final c in _all) {
      if (normalizeNo(c.no) == normalizeNo(q)) {
        exact.add(c);
      } else if (c.no.toLowerCase().startsWith(q) ||
          c.name.toLowerCase().contains(q) ||
          c.phone.contains(q) ||
          c.taxNo.contains(q)) {
        rest.add(c);
      }
    }
    return [...exact, ...rest];
  }

  Future<void> _open(Customer? c) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => CustomerFormPage(customer: c)));

  Future<void> _export() async {
    if (_all.isEmpty) return showSnack(context, 'Dışa aktarılacak cari yok.');
    final path = await saveXlsx('cariler', [customersSheet(_visible)]);
    if (path != null && mounted)
      showSnack(context, 'Cariler Excel\'e aktarıldı.');
  }

  Future<void> _backup() async {
    if (_all.isEmpty) return showSnack(context, 'Yedeklenecek cari yok.');
    final path = await saveXlsx('cari_yedek', [customersSheet(_all)]);
    if (path != null && mounted) {
      showSnack(context, '${_all.length} cari yedeklendi.');
    }
  }

  Future<void> _import() async {
    final ok = await confirm(
      context,
      'Excel\'den cari içe aktar',
      'İlk satırı başlık olan bir Excel dosyası seç. "Cari No" ve '
          '"Ad / Ünvan" sütunları gerekli; Telefon, E-posta, Adres, '
          'Vergi No, Notlar isteğe bağlı. Aynı numaralı cari varsa '
          'güncellenir. Cari yedeği dosyası da bu biçimdedir.',
      yes: 'Dosya seç',
    );
    if (!ok) return;
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Excel', extensions: ['xlsx']),
      ],
    );
    if (file == null) return;
    try {
      final r = await importCustomersXlsx(
        services.db,
        services.repo,
        await file.readAsBytes(),
      );
      if (mounted) {
        showSnack(
          context,
          '${r.added} cari eklendi, ${r.updated} güncellendi${r.skipped > 0 ? ', ${r.skipped} satır atlandı' : ''}.',
        );
      }
    } catch (e) {
      if (mounted) showSnack(context, 'İçe aktarılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    final wide = isWide(context);
    return Scaffold(
      appBar: pageAppBar(
        context,
        'Cariler',
        onExport: _export,
        extra: [
          PopupMenuButton<String>(
            tooltip: 'Yedekle / içe aktar',
            icon: const Icon(Icons.import_export),
            onSelected: (v) => v == 'backup' ? _backup() : _import(),
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'backup',
                child: ListTile(
                  leading: Icon(Icons.backup_outlined),
                  title: Text('Carileri yedekle (Excel)'),
                ),
              ),
              PopupMenuItem(
                value: 'import',
                child: ListTile(
                  leading: Icon(Icons.upload_file),
                  title: Text('Excel\'den içe aktar'),
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'customer',
        onPressed: () => _open(null),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Yeni cari'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText:
                          'Cari no yaz (Enter ile aç), ad, telefon, vergi no',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _q = v),
                    onSubmitted: (_) {
                      final l = _visible;
                      if (l.isNotEmpty) _open(l.first);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${list.length} cari',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : list.isEmpty
                ? Center(
                    child: Text(
                      _all.isEmpty
                          ? 'Henüz cari yok. "Yeni cari" ile ekle.'
                          : 'Aramaya uyan cari yok.',
                    ),
                  )
                : wide
                ? GridScroll(
                    child: styledTable(
                      context,
                      columns: const [
                        DataColumn(label: Text('Cari No')),
                        DataColumn(label: Text('Ad / Ünvan')),
                        DataColumn(label: Text('Telefon')),
                        DataColumn(label: Text('E-posta')),
                        DataColumn(label: Text('Adres')),
                        DataColumn(label: Text('İş'), numeric: true),
                      ],
                      rows: [
                        for (final c in list)
                          DataRow(
                            onSelectChanged: (_) => _open(c),
                            cells: [
                              DataCell(NoBadge(c.no)),
                              DataCell(Text(c.name)),
                              DataCell(Text(c.phone)),
                              DataCell(Text(c.email)),
                              DataCell(
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 300,
                                  ),
                                  child: Text(
                                    c.address,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                              DataCell(Text('${_jobCounts[c.id] ?? 0}')),
                            ],
                          ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 88),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final c = list[i];
                      return ListTile(
                        leading: NoBadge(c.no),
                        title: Text(c.name),
                        subtitle: Text(
                          [
                            if (c.phone.isNotEmpty) c.phone,
                            '${_jobCounts[c.id] ?? 0} iş',
                          ].join(' · '),
                        ),
                        onTap: () => _open(c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
