import 'package:material_ui/material_ui.dart';

import '../data/excel_export.dart';
import '../data/job.dart';
import '../data/sync_service.dart';
import '../main.dart';
import 'brand.dart';
import 'format.dart';
import 'inline_edit.dart';
import 'job_form_page.dart';
import 'setup_page.dart';

const _allFilter = 'Tümü';
const _openFilter = 'Açık işler';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<Job> _jobs = [];
  bool _loading = true;
  String _search = '';
  String _statusFilter = _openFilter;
  String? _assigneeFilter;
  int _sortColumn = 3; // geliş tarihi
  bool _sortAsc = false;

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
    final jobs = await services.db.allJobs();
    if (!mounted) return;
    setState(() {
      _jobs = jobs;
      _loading = false;
    });
  }

  List<String> get _assignees {
    final set = _jobs
        .map((j) => j.assignee.trim())
        .where((a) => a.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    return set;
  }

  List<Job> get _visible {
    final q = _search.toLowerCase();
    final list = _jobs.where((j) {
      if (_statusFilter == _openFilter &&
          (j.status == JobStatus.delivered ||
              j.status == JobStatus.cancelled)) {
        return false;
      }
      if (_statusFilter != _openFilter &&
          _statusFilter != _allFilter &&
          j.status != _statusFilter) {
        return false;
      }
      if (_assigneeFilter != null && j.assignee.trim() != _assigneeFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return j.customerName.toLowerCase().contains(q) ||
          j.phone.toLowerCase().contains(q) ||
          j.description.toLowerCase().contains(q) ||
          j.assignee.toLowerCase().contains(q);
    }).toList();

    int cmp(Job a, Job b) => switch (_sortColumn) {
          0 => a.customerName.toLowerCase().compareTo(b.customerName.toLowerCase()),
          1 => a.phone.compareTo(b.phone),
          2 => a.description.toLowerCase().compareTo(b.description.toLowerCase()),
          3 => a.receivedAt.compareTo(b.receivedAt),
          4 => (a.dueAt ?? DateTime(9999)).compareTo(b.dueAt ?? DateTime(9999)),
          5 => JobStatus.all.indexOf(a.status).compareTo(JobStatus.all.indexOf(b.status)),
          6 => (a.price ?? 0).compareTo(b.price ?? 0),
          7 => a.assignee.toLowerCase().compareTo(b.assignee.toLowerCase()),
          _ => a.photoCount.compareTo(b.photoCount),
        };
    list.sort((a, b) => _sortAsc ? cmp(a, b) : cmp(b, a));
    return list;
  }

  Future<void> _openJob(Job? job) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => JobFormPage(job: job?.copy())));
  }

  Future<void> _export() async {
    final list = _visible;
    if (list.isEmpty) {
      _snack('Dışa aktarılacak iş yok.');
      return;
    }
    try {
      final path = await exportJobs(list);
      if (path != null && mounted) {
        _snack('${list.length} iş Excel dosyasına aktarıldı.');
      }
    } catch (e) {
      _snack('Dışa aktarılamadı: $e');
    }
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Row(mainAxisSize: MainAxisSize.min, children: [
          BrandMark(),
          SizedBox(width: 10),
          Text('İş Takip'),
        ]),
        actions: [
          const _SyncIndicator(),
          IconButton(
            tooltip: 'Excel\'e aktar (.xlsx)',
            icon: const Icon(Icons.table_view_outlined),
            onPressed: _export,
          ),
          _SettingsMenu(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openJob(null),
        icon: const Icon(Icons.add),
        label: const Text('Yeni iş'),
      ),
      body: Column(
        children: [
          _filterBar(wide),
          const Divider(height: 1),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : visible.isEmpty
                    ? _empty()
                    : wide
                        ? _table(visible)
                        : _list(visible),
          ),
        ],
      ),
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _jobs.isEmpty
                ? 'Henüz iş yok. "Yeni iş" ile ilk kaydı ekle.'
                : 'Bu filtreye uyan iş yok.',
            textAlign: TextAlign.center,
          ),
        ),
      );

  Widget _filterBar(bool wide) {
    final assignees = _assignees;
    final search = TextField(
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.search),
        hintText: 'Müşteri, telefon, iş veya sorumlu ara',
        border: OutlineInputBorder(),
        isDense: true,
      ),
      onChanged: (v) => setState(() => _search = v),
    );
    final status = DropdownButton<String>(
      value: _statusFilter,
      underline: const SizedBox(),
      items: [_openFilter, _allFilter, ...JobStatus.all]
          .map((s) => DropdownMenuItem(value: s, child: Text(s)))
          .toList(),
      onChanged: (v) => setState(() => _statusFilter = v!),
    );
    final assignee = DropdownButton<String?>(
      value: assignees.contains(_assigneeFilter) ? _assigneeFilter : null,
      underline: const SizedBox(),
      hint: const Text('Herkes'),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('Herkes')),
        ...assignees.map((a) => DropdownMenuItem(value: a, child: Text(a))),
      ],
      onChanged: (v) => setState(() => _assigneeFilter = v),
    );
    final count = Text('${_visible.length} iş',
        style: Theme.of(context).textTheme.bodySmall);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: wide
          ? Row(children: [
              Expanded(child: search),
              const SizedBox(width: 16),
              status,
              const SizedBox(width: 16),
              assignee,
              const SizedBox(width: 16),
              count,
            ])
          : Column(children: [
              search,
              Row(children: [
                status,
                const SizedBox(width: 12),
                Flexible(child: assignee),
                const Spacer(),
                count,
              ]),
            ]),
    );
  }

  // ---------- Telefon: kart listesi ----------
  Widget _list(List<Job> jobs) {
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: jobs.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final j = jobs[i];
        final theme = Theme.of(context);
        return ListTile(
          onTap: () => _openJob(j),
          title: Row(children: [
            Expanded(
              child: Text(
                j.customerName.isEmpty ? '(isimsiz)' : j.customerName,
                style: const TextStyle(fontWeight: FontWeight.w600),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            StatusChip(j.status),
          ]),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (j.description.isNotEmpty)
                Text(j.description,
                    maxLines: 2, overflow: TextOverflow.ellipsis),
              const SizedBox(height: 2),
              Wrap(spacing: 12, children: [
                Text('Geliş ${fmtDate(j.receivedAt)}'),
                if (j.dueAt != null)
                  Text('Teslim ${fmtDate(j.dueAt)}',
                      style: j.isOverdue
                          ? TextStyle(color: theme.colorScheme.error)
                          : null),
                if (j.assignee.isNotEmpty) Text('👤 ${j.assignee}'),
                if (j.price != null) Text(fmtMoney(j.price)),
                if (j.photoCount > 0) Text('📷 ${j.photoCount}'),
              ]),
            ],
          ),
          trailing: j.dirty && services.sync.state != SyncState.off
              ? const Tooltip(
                  message: 'Henüz gönderilmedi',
                  child: Icon(Icons.cloud_upload_outlined, size: 18))
              : null,
        );
      },
    );
  }

  // ---------- Bilgisayar: Excel benzeri tablo ----------
  Widget _table(List<Job> jobs) {
    void sort(int i, bool asc) => setState(() {
          _sortColumn = i;
          _sortAsc = asc;
        });

    DataColumn col(String label, {bool numeric = false}) =>
        DataColumn(label: Text(label), numeric: numeric, onSort: sort);

    Future<void> edit(Job job, JobField field) async {
      final changed = await editJobField(context, job.copy(), field,
          assignees: _assignees);
      if (changed != null) await services.db.saveJob(changed);
    }

    DataCell cell(Job j, JobField f, Widget child) => DataCell(
          child,
          onTap: () => edit(j, f),
        );

    final theme = Theme.of(context);
    return LayoutBuilder(builder: (context, constraints) {
      return Scrollbar(
        thumbVisibility: true,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 88),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: constraints.maxWidth),
              child: DataTable(
                sortColumnIndex: _sortColumn,
                sortAscending: _sortAsc,
                headingRowColor: WidgetStatePropertyAll(
                    theme.colorScheme.primaryContainer.withValues(alpha: 0.5)),
                columnSpacing: 20,
                dataRowMinHeight: 40,
                dataRowMaxHeight: 56,
                border: TableBorder(
                  horizontalInside:
                      BorderSide(color: theme.dividerColor, width: 0.5),
                  verticalInside:
                      BorderSide(color: theme.dividerColor, width: 0.5),
                ),
                columns: [
                  col('Müşteri'),
                  col('Telefon'),
                  col('İş tanımı'),
                  col('Geliş'),
                  col('Teslim'),
                  col('Durum'),
                  col('Ücret', numeric: true),
                  col('Sorumlu'),
                  col('Foto', numeric: true),
                  const DataColumn(label: Text('')),
                ],
                rows: [
                  for (final j in jobs)
                    DataRow(cells: [
                      cell(j, JobField.customerName, Text(j.customerName)),
                      cell(j, JobField.phone, Text(j.phone)),
                      cell(
                          j,
                          JobField.description,
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 320),
                            child: Text(j.description,
                                maxLines: 2, overflow: TextOverflow.ellipsis),
                          )),
                      cell(j, JobField.receivedAt, Text(fmtDate(j.receivedAt))),
                      cell(
                          j,
                          JobField.dueAt,
                          Text(fmtDate(j.dueAt),
                              style: j.isOverdue
                                  ? TextStyle(color: theme.colorScheme.error)
                                  : null)),
                      cell(j, JobField.status, StatusChip(j.status)),
                      cell(j, JobField.price, Text(fmtMoney(j.price))),
                      cell(j, JobField.assignee, Text(j.assignee)),
                      DataCell(Text(j.photoCount == 0 ? '' : '${j.photoCount}'),
                          onTap: () => _openJob(j)),
                      DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                        if (j.dirty && services.sync.state != SyncState.off)
                          const Tooltip(
                              message: 'Henüz gönderilmedi',
                              child:
                                  Icon(Icons.cloud_upload_outlined, size: 16)),
                        IconButton(
                          tooltip: 'Aç',
                          icon: const Icon(Icons.open_in_new, size: 18),
                          onPressed: () => _openJob(j),
                        ),
                      ])),
                    ]),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _SyncIndicator extends StatelessWidget {
  const _SyncIndicator();

  @override
  Widget build(BuildContext context) {
    final sync = services.sync;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final (icon, text) = switch (sync.state) {
          SyncState.off => (Icons.cloud_off_outlined, 'Senkron kapalı (yalnız bu cihaz)'),
          SyncState.idle => (
              Icons.cloud_done_outlined,
              sync.lastSyncAt == null
                  ? 'Senkron hazır'
                  : 'Senkron tamam (${TimeOfDay.fromDateTime(sync.lastSyncAt!).format(context)})'
            ),
          SyncState.syncing => (Icons.sync, 'Eşitleniyor...'),
          SyncState.offline => (Icons.wifi_off, 'İnternet yok. Değişiklikler cihazda saklanıyor.'),
          SyncState.error => (Icons.error_outline, 'Senkron hatası: ${sync.lastError ?? ''}'),
        };
        return IconButton(
          tooltip: text,
          icon: Icon(icon,
              color: sync.state == SyncState.error
                  ? Theme.of(context).colorScheme.error
                  : null),
          onPressed: () {
            if (sync.state != SyncState.off) sync.syncNow();
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(text)));
          },
        );
      },
    );
  }
}

class _SettingsMenu extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final email = services.userEmail;
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      onSelected: (v) async {
        switch (v) {
          case 'cloud':
            await Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const SetupPage(fromSettings: true)));
          case 'theme':
            final mode = await pickThemeMode(
                context, services.settings.themeMode.value);
            if (mode != null) await services.settings.setThemeMode(mode);
          case 'logout':
            await services.signOut();
          case 'disconnect':
            await services.disconnectCloud();
        }
      },
      itemBuilder: (_) => [
        if (email != null)
          PopupMenuItem(enabled: false, child: Text('Giriş: $email')),
        const PopupMenuItem(value: 'theme', child: Text('Tema (açık / koyu)')),
        const PopupMenuItem(value: 'cloud', child: Text('Bulut ayarları')),
        if (email != null)
          const PopupMenuItem(value: 'logout', child: Text('Çıkış yap')),
        if (services.settings.isCloudConfigured)
          const PopupMenuItem(
              value: 'disconnect', child: Text('Buluttan ayrıl (yalnız bu cihaz)')),
      ],
    );
  }
}
