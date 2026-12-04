import 'package:material_ui/material_ui.dart';

import '../data/excel_export.dart';
import '../data/models.dart';
import '../data/sync_service.dart';
import '../main.dart';
import 'common.dart';
import 'format.dart';
import 'inline_edit.dart';
import 'job_form_page.dart';
import 'job_view_page.dart';

const _allFilter = 'Tümü';
const _openFilter = 'Açık işler';

class JobsPage extends StatefulWidget {
  const JobsPage({super.key});

  @override
  State<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends State<JobsPage> {
  List<Job> _jobs = [];
  bool _loading = true;
  String _search = '';
  String _statusFilter = _openFilter;
  String? _assigneeFilter;
  int _sortColumn = 4; // geliş tarihi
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
    final jobs = await services.repo.jobs();
    if (!mounted) return;
    setState(() {
      _jobs = jobs;
      _loading = false;
    });
  }

  List<String> get _assignees =>
      (_jobs
          .map((j) => j.assignee.trim())
          .where((a) => a.isNotEmpty)
          .toSet()
          .toList()
        ..sort());

  List<Job> get _visible {
    final q = _search.toLowerCase().trim();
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
      return j.customerNo.toLowerCase() == q ||
          j.customerName.toLowerCase().contains(q) ||
          j.phone.toLowerCase().contains(q) ||
          j.description.toLowerCase().contains(q) ||
          j.assignee.toLowerCase().contains(q);
    }).toList();

    int cmp(Job a, Job b) => switch (_sortColumn) {
      0 => compareNoStr(a.customerNo, b.customerNo),
      1 => a.customerName.toLowerCase().compareTo(b.customerName.toLowerCase()),
      2 => a.phone.compareTo(b.phone),
      3 => a.description.toLowerCase().compareTo(b.description.toLowerCase()),
      4 => a.receivedAt.compareTo(b.receivedAt),
      5 => (a.dueAt ?? DateTime(9999)).compareTo(b.dueAt ?? DateTime(9999)),
      6 =>
        JobStatus.all
            .indexOf(a.status)
            .compareTo(JobStatus.all.indexOf(b.status)),
      7 => (a.totalQty ?? 0).compareTo(b.totalQty ?? 0),
      8 => (a.price ?? 0).compareTo(b.price ?? 0),
      9 => a.assignee.toLowerCase().compareTo(b.assignee.toLowerCase()),
      10 => a.revisionCount.compareTo(b.revisionCount),
      _ => a.fileCount.compareTo(b.fileCount),
    };
    list.sort((a, b) => _sortAsc ? cmp(a, b) : cmp(b, a));
    return list;
  }

  Future<void> _openJob(Job? job) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            job == null ? const JobFormPage() : JobViewPage(jobId: job.id),
      ),
    );
  }

  Future<void> _export() async {
    final list = _visible;
    if (list.isEmpty) return showSnack(context, 'Dışa aktarılacak iş yok.');
    try {
      final path = await saveXlsx('isler', [jobsSheet(list)]);
      if (path != null && mounted) {
        showSnack(context, '${list.length} iş Excel dosyasına aktarıldı.');
      }
    } catch (e) {
      if (mounted) showSnack(context, 'Dışa aktarılamadı: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = isWide(context);
    final visible = _visible;
    return Scaffold(
      appBar: pageAppBar(context, 'İşler', onExport: _export),
      bottomNavigationBar: !_loading && visible.any((j) => j.price != null)
          ? _totalBar(visible)
          : null,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'job',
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
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _jobs.isEmpty
                            ? 'Henüz iş yok. "Yeni iş" ile ilk kaydı ekle.'
                            : 'Bu filtreye uyan iş yok.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : wide
                ? _table(visible)
                : _list(visible),
          ),
        ],
      ),
    );
  }

  Widget _filterBar(bool wide) {
    final assignees = _assignees;
    final search = SearchField(
      hint: 'Cari no, müşteri, telefon, iş veya sorumlu ara',
      onChanged: (v) => setState(() => _search = v),
    );
    final status = DropdownButton<String>(
      value: _statusFilter,
      underline: const SizedBox(),
      items: [
        _openFilter,
        _allFilter,
        ...JobStatus.all,
      ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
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
    final count = Text(
      '${_visible.length} iş',
      style: Theme.of(context).textTheme.bodySmall,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: wide
          ? Row(
              children: [
                Expanded(child: search),
                const SizedBox(width: 16),
                status,
                const SizedBox(width: 16),
                assignee,
                const SizedBox(width: 16),
                count,
              ],
            )
          : Column(
              children: [
                search,
                Row(
                  children: [
                    status,
                    const SizedBox(width: 12),
                    Flexible(child: assignee),
                    const Spacer(),
                    count,
                  ],
                ),
              ],
            ),
    );
  }

  bool get _syncOn => services.sync.state != SyncState.off;

  /// Altta, listedeki işlerin para birimine göre toplamı.
  Widget _totalBar(List<Job> jobs) {
    final totals = <String, double>{};
    for (final j in jobs) {
      if (j.price != null) {
        totals[j.currency] = (totals[j.currency] ?? 0) + j.price!;
      }
    }
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.secondaryContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Text(
                'Toplam (${jobs.length} iş)',
                style: TextStyle(color: cs.onSecondaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  [
                    for (final c in Currency.all)
                      if (totals.containsKey(c)) fmtMoney(totals[c], c),
                  ].join('   '),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: cs.onSecondaryContainer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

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
          title: Row(
            children: [
              if (j.customerNo.isNotEmpty) ...[
                NoBadge(j.customerNo),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  j.customerName.isEmpty ? '(isimsiz)' : j.customerName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              StatusChip(j.status),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (j.description.isNotEmpty)
                Text(
                  j.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              const SizedBox(height: 2),
              Wrap(
                spacing: 12,
                children: [
                  Text('Geliş ${fmtDate(j.receivedAt)}'),
                  if (j.dueAt != null)
                    Text(
                      'Teslim ${fmtDate(j.dueAt)}',
                      style: j.isOverdue
                          ? TextStyle(color: theme.colorScheme.error)
                          : null,
                    ),
                  if (j.assignee.isNotEmpty) Text('👤 ${j.assignee}'),
                  if (j.price != null)
                    Text(
                      [
                        if (j.totalQty != null) '${fmtQty(j.totalQty)} adet',
                        fmtMoney(j.price, j.currency),
                      ].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  if (j.revisionCount > 0) Text('Rev. ${j.revisionCount}'),
                  if (j.fileCount > 0) Text('📎 ${j.fileCount}'),
                ],
              ),
            ],
          ),
          trailing: j.dirty && _syncOn
              ? const Tooltip(
                  message: 'Henüz gönderilmedi',
                  child: Icon(Icons.cloud_upload_outlined, size: 18),
                )
              : null,
        );
      },
    );
  }

  Widget _table(List<Job> jobs) {
    void sort(int i, bool asc) => setState(() {
      _sortColumn = i;
      _sortAsc = asc;
    });

    DataColumn col(String label, {bool numeric = false}) =>
        DataColumn(label: Text(label), numeric: numeric, onSort: sort);

    Future<void> edit(Job job, JobField field) async {
      final changed = await editJobField(
        context,
        job.copy(),
        field,
        assignees: _assignees,
      );
      if (changed != null) await services.db.save(changed.rec);
    }

    DataCell cell(Job j, JobField? f, Widget child) => DataCell(
      child,
      onTap: () => _openJob(j),
      // Hızlı düzeltme: hücreye çift tıklayınca yalnız o bilgi değişir.
      onDoubleTap: f == null ? null : () => edit(j, f),
    );

    final theme = Theme.of(context);
    return GridScroll(
      child: styledTable(
        context,
        sortColumnIndex: _sortColumn,
        sortAscending: _sortAsc,
        columns: [
          col('Cari No'),
          col('Müşteri'),
          col('Telefon'),
          col('İş tanımı'),
          col('Geliş'),
          col('Teslim'),
          col('Durum'),
          col('Adet', numeric: true),
          col('Ücret', numeric: true),
          col('Sorumlu'),
          col('Rev.', numeric: true),
          col('Dosya', numeric: true),
          const DataColumn(label: Text('')),
        ],
        rows: [
          for (final j in jobs)
            DataRow(
              cells: [
                cell(j, null, Text(j.customerNo)),
                cell(j, null, Text(j.customerName)),
                cell(j, null, Text(j.phone)),
                cell(
                  j,
                  JobField.description,
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Text(
                      j.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                cell(j, JobField.receivedAt, Text(fmtDate(j.receivedAt))),
                cell(
                  j,
                  JobField.dueAt,
                  Text(
                    fmtDate(j.dueAt),
                    style: j.isOverdue
                        ? TextStyle(color: theme.colorScheme.error)
                        : null,
                  ),
                ),
                cell(j, JobField.status, StatusChip(j.status)),
                cell(j, null, Text(fmtQty(j.totalQty))),
                cell(j, null, Text(fmtMoney(j.price, j.currency))),
                cell(j, JobField.assignee, Text(j.assignee)),
                cell(
                  j,
                  null,
                  Text(j.revisionCount == 0 ? '' : '${j.revisionCount}'),
                ),
                cell(j, null, Text(j.fileCount == 0 ? '' : '${j.fileCount}')),
                DataCell(
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (j.dirty && _syncOn)
                        const Tooltip(
                          message: 'Henüz gönderilmedi',
                          child: Icon(Icons.cloud_upload_outlined, size: 16),
                        ),
                      IconButton(
                        tooltip: 'Aç',
                        icon: const Icon(Icons.open_in_new, size: 18),
                        onPressed: () => _openJob(j),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
