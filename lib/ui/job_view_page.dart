import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/record.dart';
import '../data/reports.dart';
import '../main.dart';
import 'format.dart';
import 'job_form_page.dart';
import 'output.dart';

/// Var olan bir işe tıklayınca açılan sade görünüm. Değiştirmek için sağ
/// üstteki "Düzenle" düğmesiyle düzenleme ekranına geçilir.
class JobViewPage extends StatefulWidget {
  const JobViewPage({super.key, required this.jobId});

  final String jobId;

  @override
  State<JobViewPage> createState() => _JobViewPageState();
}

class _JobViewPageState extends State<JobViewPage> {
  Job? _job;
  List<Revision> _revisions = [];
  List<Attachment> _files = [];
  bool _gone = false;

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
    final rec = await services.db.get(widget.jobId);
    if (!mounted) return;
    if (rec == null || rec.deleted) {
      // Silindiyse (bu cihazda ya da başka cihazda) ekranı kapat.
      if (_job != null && !_gone) {
        _gone = true;
        Navigator.of(context).maybePop();
      }
      return;
    }
    final revs = await services.repo.revisionsOf(widget.jobId);
    final files = await services.db.filesOf(widget.jobId);
    if (!mounted) return;
    setState(() {
      _job = Job(rec);
      _revisions = revs;
      _files = files;
    });
  }

  Future<void> _edit() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => JobFormPage(job: _job!.copy())));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('İş'),
        actions: [
          if (job != null)
            OutputButton(
              report: () async => jobReport(
                job,
                _revisions,
                _files,
                images: await loadReportImages(_files),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              onPressed: job == null ? null : _edit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Düzenle'),
            ),
          ),
        ],
      ),
      body: job == null
          ? const Center(child: CircularProgressIndicator())
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _field(
                      'Cari No',
                      Row(
                        children: [
                          if (job.customerNo.isNotEmpty) ...[
                            NoBadge(job.customerNo),
                            const SizedBox(width: 10),
                          ],
                          Expanded(
                            child: Text(
                              job.customerName.isEmpty ? '-' : job.customerName,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _field(
                      'İş tanımı',
                      Text(
                        job.description.isEmpty ? '-' : job.description,
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                    if (job.priority)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: PriorityChip(),
                        ),
                      ),
                    if (job.items.isNotEmpty) _priceBox(job),
                    if (job.createdBy.isNotEmpty)
                      _field(
                        'Kaydeden',
                        Text(job.createdBy, style: theme.textTheme.bodyLarge),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: _field(
                            'Geliş tarihi',
                            Text(
                              fmtDate(job.receivedAt),
                              style: theme.textTheme.bodyLarge,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _field(
                            'Teslim tarihi',
                            Text(
                              job.dueAt == null ? '-' : fmtDate(job.dueAt),
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: job.isOverdue ? cs.error : null,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _header('Revizyonlar', _revisions.length),
                    if (_revisions.isEmpty) _empty('Revizyon yok.'),
                    for (final r in _revisions)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: cs.primaryContainer,
                            child: Text(
                              'R${r.no}',
                              style: TextStyle(
                                color: cs.onPrimaryContainer,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          title: Text(
                            r.description.isEmpty
                                ? '(açıklama yok)'
                                : r.description,
                          ),
                          subtitle: Text(
                            [
                              fmtDate(r.date),
                              if (r.author.isNotEmpty) r.author,
                            ].join(' · '),
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    _header('Dosyalar', _files.length),
                    if (_files.isEmpty) _empty('Dosya yok.'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in _files.where((f) => f.isImage))
                          FileThumb(
                            file: f,
                            onTap: () => openAttachment(context, f),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final f in _files.where((f) => !f.isImage))
                      Card(
                        child: ListTile(
                          onTap: () => openAttachment(context, f),
                          leading: Icon(fileIcon(f.name)),
                          title: Text(f.name, overflow: TextOverflow.ellipsis),
                          subtitle: f.localPath == null
                              ? const Text('Bulutta, internet gelince inecek')
                              : null,
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _field(String label, Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: InputDecorator(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      child: child,
    ),
  );

  Widget _priceBox(Job job) {
    final cs = Theme.of(context).colorScheme;
    final cur = job.currency;
    return _field(
      'Ücret (${Currency.label(cur)})',
      Column(
        children: [
          for (final it in job.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Expanded(child: Text(it.name.isEmpty ? '-' : it.name)),
                  Text('${fmtQty(it.qty ?? 1)} × ${fmtMoney(it.unit, cur)}'),
                  SizedBox(
                    width: 110,
                    child: Text(
                      fmtMoney(it.total, cur),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ],
              ),
            ),
          const Divider(height: 12),
          if (job.paid > 0) ...[
            Row(
              children: [
                const Text('Toplam'),
                const Spacer(),
                Text(fmtMoney(job.price, cur)),
              ],
            ),
            for (final x in job.payments)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Alınan${x.note.isEmpty ? '' : ' (${x.note})'}',
                      ),
                    ),
                    Text('- ${fmtMoney(x.amount, cur)}'),
                  ],
                ),
              ),
            const SizedBox(height: 6),
          ],
          Row(
            children: [
              Text(
                job.paid > 0 ? 'KALAN' : 'TOPLAM',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Text(
                fmtMoney(job.paid > 0 ? job.balance : job.price, cur),
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  color: cs.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _header(String title, int n) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
    child: Text(
      '$title ($n)',
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );

  Widget _empty(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
    child: Text(t, style: Theme.of(context).textTheme.bodySmall),
  );
}
