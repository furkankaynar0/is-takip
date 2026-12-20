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
import 'output.dart';
import 'selection.dart';
import '../data/reports.dart';

const _allFilter = 'Tümü';
const _openFilter = 'Açık işler';
const _priorityFilter = 'Öncelikli';

/// [status] verilirse o durumdaki işlerin sekmesi (Tamamlandı, Teslim, Ödeme,
/// İşlendi). Verilmezse "İşler" sekmesi: kendi sekmesi olmayan durumlar.
class JobsPage extends StatefulWidget {
  const JobsPage({super.key, this.status, this.title = 'İşler'});

  final String? status;
  final String title;

  @override
  State<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends State<JobsPage> {
  List<Job> _jobs = [];
  bool _loading = true;
  String _search = '';
  String _statusFilter = _allFilter;
  String? _assigneeFilter;
  int _sortColumn = 3; // geliş tarihi
  bool _sortAsc = false;

  /// Seçili işlerin kimlikleri (toplu silme ve çıktı için).
  final Set<String> _sel = {};
  bool get _selecting => _sel.isNotEmpty;

  void _toggle(Job j) => setState(() {
    if (!_sel.remove(j.id)) _sel.add(j.id);
  });

  Future<Report?> _report(List<Job> jobs) async {
    if (jobs.isEmpty) {
      showSnack(context, 'Çıktı alınacak iş yok.');
      return null;
    }
    return jobsReport(widget.title, await loadJobDetails(jobs));
  }

  Future<void> _deleteSelected(List<Job> selected) async {
    final ok = await confirmDelete(context, [
      for (final j in selected) j.rec,
    ], noun: 'iş');
    if (ok && mounted) setState(_sel.clear);
  }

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
      if (widget.status != null) {
        if (j.status != widget.status) return false;
      } else if (JobStatus.tabbed.contains(j.status)) {
        return false;
      }
      if (_statusFilter == _openFilter &&
          (j.status == JobStatus.delivered ||
              j.status == JobStatus.cancelled)) {
        return false;
      }
      if (_statusFilter == _priorityFilter && !j.priority) return false;
      if (_statusFilter != _openFilter &&
          _statusFilter != _priorityFilter &&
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
          j.description.toLowerCase().contains(q) ||
          j.createdBy.toLowerCase().contains(q) ||
          j.assignee.toLowerCase().contains(q);
    }).toList();

    final cmps = <int Function(Job, Job)>[
      (a, b) => compareNoStr(a.customerNo, b.customerNo),
      (a, b) =>
          a.customerName.toLowerCase().compareTo(b.customerName.toLowerCase()),
      (a, b) =>
          a.description.toLowerCase().compareTo(b.description.toLowerCase()),
      (a, b) => a.receivedAt.compareTo(b.receivedAt),
      (a, b) =>
          (a.dueAt ?? DateTime(9999)).compareTo(b.dueAt ?? DateTime(9999)),
      (a, b) => JobStatus.all
          .indexOf(a.status)
          .compareTo(JobStatus.all.indexOf(b.status)),
      (a, b) => (a.totalQty ?? 0).compareTo(b.totalQty ?? 0),
      (a, b) => (a.price ?? 0).compareTo(b.price ?? 0),
      (a, b) => (a.balance ?? 0).compareTo(b.balance ?? 0),
      (a, b) => a.assignee.toLowerCase().compareTo(b.assignee.toLowerCase()),
      (a, b) => a.createdBy.toLowerCase().compareTo(b.createdBy.toLowerCase()),
      (a, b) => a.revisionCount.compareTo(b.revisionCount),
      (a, b) => a.fileCount.compareTo(b.fileCount),
    ];
    int cmp(Job a, Job b) => cmps[_sortColumn.clamp(0, cmps.length - 1)](a, b);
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
      final path = await saveXlsx(
        widget.status != null ? 'isler_${widget.title}' : 'isler',
        [jobsSheet(list)],
      );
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
    // Görünmeyen (filtrelenmiş/silinmiş) işler seçimde kalmasın.
    final visibleIds = {for (final j in visible) j.id};
    _sel.retainWhere(visibleIds.contains);
    final selected = [
      for (final j in visible)
        if (_sel.contains(j.id)) j,
    ];
    final scaffold = Scaffold(
      appBar: _selecting
          ? selectionAppBar(
              context,
              selected: selected.length,
              total: visible.length,
              noun: 'iş',
              onClear: () => setState(_sel.clear),
              onSelectAll: () => setState(() => _sel.addAll(visibleIds)),
              onDelete: () => _deleteSelected(selected),
              report: () => _report(selected),
            )
          : pageAppBar(
              context,
              widget.title,
              onExport: _export,
              extra: [
                OutputButton(
                  label: 'Çıktı al (PDF / Excel / Word)',
                  report: () => _report(visible),
                ),
              ],
            ),
      floatingActionButton: widget.status != null || _selecting
          ? null
          : FloatingActionButton.extended(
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
                        widget.status != null
                            ? 'Burada henüz iş yok. Bir işin durumunu '
                                  '"${widget.status}" yapınca burada görünür.'
                            : _jobs.isEmpty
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
    // Telefonda geri tuşu önce seçimi kapatır.
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_sel.clear);
      },
      child: scaffold,
    );
  }

  Widget _filterBar(bool wide) {
    final assignees = _assignees;
    final search = SearchField(
      hint: 'Cari no, müşteri, iş veya sorumlu ara',
      onChanged: (v) => setState(() => _search = v),
    );
    final status = DropdownButton<String>(
      value: _statusFilter,
      underline: const SizedBox(),
      items: [
        _openFilter,
        _allFilter,
        _priorityFilter,
        ...JobStatus.all.where((x) => !JobStatus.tabbed.contains(x)),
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
                if (widget.status == null) ...[
                  status,
                  const SizedBox(width: 16),
                ],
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
                    if (widget.status == null) ...[
                      status,
                      const SizedBox(width: 12),
                    ],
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

  Widget _list(List<Job> jobs) {
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: jobs.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final j = jobs[i];
        final theme = Theme.of(context);
        return ListTile(
          // Basılı tutunca seçim başlar; seçim varken dokunmak seçer.
          onTap: () => _selecting ? _toggle(j) : _openJob(j),
          onLongPress: () => _toggle(j),
          selected: _sel.contains(j.id),
          selectedTileColor: theme.colorScheme.secondaryContainer.withValues(
            alpha: 0.5,
          ),
          leading: _selecting
              ? Checkbox(
                  value: _sel.contains(j.id),
                  onChanged: (_) => _toggle(j),
                )
              : null,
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
              if (j.priority) ...[
                const PriorityChip(),
                const SizedBox(width: 6),
              ],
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
                  if (j.createdBy.isNotEmpty) Text('✎ ${j.createdBy}'),
                  if (j.price != null)
                    Text(
                      [
                        if (j.totalQty != null &&
                            !(j.items.length == 1 &&
                                (j.items.first.qty ?? 1) != 1))
                          '${fmtQty(j.totalQty)} adet',
                        jobPriceLabel(j),
                      ].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  if (j.paid > 0)
                    Text(
                      'Kalan ${fmtMoney(j.balance, j.currency)}',
                      style: TextStyle(color: theme.colorScheme.primary),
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
        checkboxes: true,
        onSelectAll: (v) => setState(() {
          if (v ?? false) {
            _sel.addAll(jobs.map((j) => j.id));
          } else {
            _sel.clear();
          }
        }),
        columns: [
          col('Cari No'),
          col('Müşteri'),
          col('İş tanımı'),
          col('Geliş'),
          col('Teslim'),
          col('Durum'),
          col('Adet', numeric: true),
          col('Ücret', numeric: true),
          col('Kalan', numeric: true),
          col('Sorumlu'),
          col('Kaydeden'),
          col('Rev.', numeric: true),
          col('Dosya', numeric: true),
          const DataColumn(label: Text('')),
        ],
        rows: [
          for (final j in jobs)
            DataRow(
              selected: _sel.contains(j.id),
              onSelectChanged: (_) => _toggle(j),
              cells: [
                cell(j, null, Text(j.customerNo)),
                cell(j, null, Text(j.customerName)),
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
                cell(
                  j,
                  JobField.status,
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (j.priority) ...[
                        const PriorityChip(),
                        const SizedBox(width: 6),
                      ],
                      StatusChip(j.status),
                    ],
                  ),
                ),
                cell(j, null, Text(fmtQty(j.totalQty))),
                cell(j, null, Text(jobPriceLabel(j))),
                cell(
                  j,
                  null,
                  Text(j.paid > 0 ? fmtMoney(j.balance, j.currency) : ''),
                ),
                cell(j, JobField.assignee, Text(j.assignee)),
                cell(j, null, Text(j.createdBy)),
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
