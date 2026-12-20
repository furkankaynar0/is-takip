import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;

import '../data/models.dart';
import '../data/record.dart';
import '../main.dart';
import 'common.dart';
import 'customer_form_page.dart';
import 'customer_picker.dart';
import 'format.dart';
import 'output.dart';
import '../data/reports.dart';

/// Yeni iş ekleme ya da var olan işi düzenleme ekranı: Bilgiler, Revizyonlar
/// ve Dosyalar sekmeleri.
class JobFormPage extends StatefulWidget {
  const JobFormPage({super.key, this.job, this.customer});

  final Job? job;

  /// Cari sayfasından "yeni iş" ile gelindiyse.
  final Customer? customer;

  @override
  State<JobFormPage> createState() => _JobFormPageState();
}

class _JobFormPageState extends State<JobFormPage> {
  late bool _isNew = widget.job == null;
  late final Job _job = widget.job ?? Job.create();

  late final _customerNo = TextEditingController(text: _job.customerNo);
  late final _customer = TextEditingController(text: _job.customerName);
  late final _desc = TextEditingController(text: _job.description);
  late String _currency = _job.currency;
  late final List<_ItemRow> _items = [
    for (final it in _job.items) _ItemRow(it, _markChanged),
    if (_job.items.isEmpty) _ItemRow(PriceItem(qty: 1), _markChanged),
  ];
  late final List<_PayRow> _pays = [
    for (final x in _job.payments) _PayRow(x, _markChanged),
  ];
  late bool _priority = _job.priority;
  late final _assignee = TextEditingController(text: _job.assignee);

  final _formKey = GlobalKey<FormState>();
  Customer? _linked;
  String? _noMessage;
  Timer? _lookupTimer;
  List<String> _assignees = [];
  List<Revision> _revisions = [];
  List<Attachment> _files = [];
  bool _changed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.customer != null) _applyCustomer(widget.customer!);
    _loadExtras();
    services.db.addListener(_loadExtras);
    if (_job.customerNo.isNotEmpty) _lookup(initial: true);
    services.repo.jobs().then((jobs) {
      if (!mounted) return;
      setState(() {
        _assignees =
            jobs
                .map((j) => j.assignee.trim())
                .where((a) => a.isNotEmpty)
                .toSet()
                .toList()
              ..sort();
      });
    });
    for (final c in [_customer, _desc, _assignee]) {
      c.addListener(() => _changed = true);
    }
  }

  void _markChanged() => setState(() => _changed = true);

  @override
  void dispose() {
    for (final r in _items) {
      r.dispose();
    }
    for (final r in _pays) {
      r.dispose();
    }
    services.db.removeListener(_loadExtras);
    _lookupTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadExtras() async {
    final revs = await services.repo.revisionsOf(_job.id);
    final files = await services.db.filesOf(_job.id);
    if (!mounted) return;
    setState(() {
      _revisions = revs;
      _files = files;
    });
  }

  // ---------------- Cari ----------------

  void _applyCustomer(Customer c) {
    _linked = c;
    _customerNo.text = c.no;
    _customer.text = c.name;
    _noMessage = null;
    _changed = true;
  }

  void _onNoChanged(String _) {
    _changed = true;
    _lookupTimer?.cancel();
    _lookupTimer = Timer(const Duration(milliseconds: 400), _lookup);
  }

  Future<void> _lookup({bool initial = false}) async {
    final no = _customerNo.text.trim();
    if (no.isEmpty) {
      setState(() {
        _linked = null;
        _noMessage = null;
      });
      return;
    }
    final c = await services.repo.customerByNo(no);
    if (!mounted) return;
    setState(() {
      if (c != null) {
        if (initial) {
          _linked = c;
        } else {
          _applyCustomer(c);
          _customerNo.text = no; // yazılanı koru
        }
      } else {
        _linked = null;
        _noMessage = 'Bu numarada cari yok.';
      }
    });
  }

  Future<void> _pickCustomer() async {
    final c = await pickCustomer(context);
    if (c != null) setState(() => _applyCustomer(c));
  }

  Future<void> _newCustomer() async {
    final c = await Navigator.of(context).push<Customer>(
      MaterialPageRoute(
        builder: (_) => CustomerFormPage(
          presetNo: _customerNo.text.trim(),
          presetName: _customer.text.trim(),
        ),
      ),
    );
    if (c != null) setState(() => _applyCustomer(c));
  }

  // ---------------- Kaydetme ----------------

  void _applyFields() {
    _job
      ..customerNo = _customerNo.text.trim()
      ..customerName = _customer.text.trim()
      ..customerId = _linked?.id ?? ''
      ..description = _desc.text.trim()
      ..currency = _currency
      ..items = [for (final r in _items) r.value]
      ..payments = [for (final r in _pays) r.value]
      ..priority = _priority
      ..assignee = _assignee.text.trim();
  }

  /// İşi kaydeder. [stay] doğruysa ekran açık kalır (sekme işlemleri için).
  Future<bool> _save({bool stay = false}) async {
    if (!_formKey.currentState!.validate()) {
      if (stay)
        showSnack(context, 'Önce Bilgiler sekmesinde müşteri adını gir.');
      return false;
    }
    setState(() => _saving = true);
    _applyFields();
    if (_isNew && _job.createdBy.isEmpty) _job.createdBy = services.authorName;
    await services.db.save(_job.rec);
    if (!mounted) return true;
    setState(() {
      _saving = false;
      _isNew = false;
      _changed = false;
    });
    if (!stay) Navigator.of(context).pop();
    return true;
  }

  Future<void> _delete() async {
    final ok = await confirm(
      context,
      'Bu iş silinsin mi?',
      'İş çöp kutusuna taşınır, 30 gün içinde geri alınabilir.',
      yes: 'Sil',
    );
    if (!ok) return;
    await services.db.delete(_job.rec);
    if (mounted) Navigator.of(context).pop();
  }

  // ---------------- Revizyonlar ----------------

  Future<void> _editRevision(Revision? rev) async {
    if (_isNew || _changed) {
      if (!await _save(stay: true)) return;
    }
    if (!mounted) return;
    final nextNo = _revisions.isEmpty ? 1 : _revisions.first.no + 1;
    final r = rev ?? Revision.create(_job.id, nextNo);
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _RevisionDialog(rev: r, isNew: rev == null),
    );
    if (result == 'save') {
      if (r.author.isEmpty) r.author = services.authorName;
      await services.db.save(r.rec);
    } else if (result == 'delete') {
      await services.db.delete(r.rec);
    }
  }

  // ---------------- Dosyalar ----------------

  Future<void> _addFiles(
    Future<List<(String path, String name)>> Function() pick,
  ) async {
    if (_isNew || _changed) {
      if (!await _save(stay: true)) return;
    }
    try {
      final picked = await pick();
      if (picked.isEmpty) return;
      for (final (path, name) in picked) {
        final size = await File(path).length();
        if (size > 50 * 1024 * 1024) {
          if (mounted) showSnack(context, '$name 50 MB\'den büyük, eklenmedi.');
          continue;
        }
        final id = newId();
        final dest = p.join(services.fileDir, id, safeFileName(name));
        await Directory(p.dirname(dest)).create(recursive: true);
        await File(path).copy(dest);
        await services.db.addFile(
          Attachment(id: id, ownerId: _job.id, name: name, localPath: dest),
        );
      }
      await services.db.save(_job.rec); // buluta gönderilsin
      if (mounted) showSnack(context, '${picked.length} dosya eklendi.');
    } catch (e) {
      if (mounted) showSnack(context, 'Dosya eklenemedi: $e');
    }
  }

  Future<List<(String, String)>> _pickImage(ImageSource source) async {
    final x = await ImagePicker().pickImage(
      source: source,
      maxWidth: 2000,
      maxHeight: 2000,
      imageQuality: 80,
    );
    if (x == null) return [];
    var name = x.name;
    if (source == ImageSource.camera || name.isEmpty) {
      final now = DateTime.now();
      name =
          'foto_${now.year}${_two(now.month)}${_two(now.day)}_'
          '${_two(now.hour)}${_two(now.minute)}${_two(now.second)}.jpg';
    }
    return [(x.path, name)];
  }

  Future<List<(String, String)>> _pickAnyFiles() async {
    final files = await openFiles();
    return [for (final f in files) (f.path, f.name)];
  }

  static String _two(int n) => n.toString().padLeft(2, '0');

  Future<void> _removeFile(Attachment f) async {
    final ok = await confirm(
      context,
      'Dosya silinsin mi?',
      '"${f.name}" çöp kutusuna taşınır, 30 gün içinde geri alınabilir.',
      yes: 'Sil',
    );
    if (!ok) return;
    await services.db.trashFile(f);
    await services.db.save(_job.rec);
  }

  Future<Report?> _report() async {
    if (_changed || _isNew) {
      if (!await _save(stay: true)) return null;
    }
    _applyFields();
    return jobReport(
      _job,
      _revisions,
      _files,
      images: await loadReportImages(_files),
    );
  }

  Future<void> _openFile(Attachment f) => openAttachment(context, f);

  // ---------------- Ekran ----------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (!_changed ||
            await confirm(
              context,
              'Değişiklikler kaydedilmedi',
              'Kaydetmeden çıkmak istiyor musun?',
              yes: 'Çık',
            )) {
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text(_isNew ? 'Yeni iş' : 'İş'),
            actions: [
              OutputButton(report: _report),
              if (!_isNew)
                IconButton(
                  tooltip: 'Sil',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _delete,
                ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilledButton.tonalIcon(
                  onPressed: _saving ? null : () => _save(),
                  icon: const Icon(Icons.check),
                  label: const Text('Kaydet'),
                ),
              ),
            ],
            bottom: TabBar(
              tabs: [
                const Tab(text: 'Bilgiler'),
                Tab(text: 'Revizyonlar (${_revisions.length})'),
                Tab(text: 'Dosyalar (${_files.length})'),
              ],
            ),
          ),
          body: Form(
            key: _formKey,
            child: TabBarView(
              children: [_infoTab(), _revisionsTab(), _filesTab()],
            ),
          ),
        ),
      ),
    );
  }

  Widget _centered(Widget child) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: child,
    ),
  );

  Widget _infoTab() {
    const gap = SizedBox(height: 14);
    final cs = Theme.of(context).colorScheme;
    return _centered(
      ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 150,
                child: TextField(
                  controller: _customerNo,
                  decoration: InputDecoration(
                    labelText: 'Cari No',
                    border: const OutlineInputBorder(),
                    suffixIcon: _linked != null
                        ? Icon(Icons.check_circle, color: cs.primary, size: 20)
                        : null,
                  ),
                  keyboardType: TextInputType.text,
                  onChanged: _onNoChanged,
                  onSubmitted: (_) => _lookup(),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _pickCustomer,
                      icon: const Icon(Icons.list_alt, size: 18),
                      label: const Text('Cari seç'),
                    ),
                    TextButton.icon(
                      onPressed: _newCustomer,
                      icon: const Icon(Icons.person_add_alt, size: 18),
                      label: const Text('Yeni cari'),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_noMessage != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_noMessage!, style: TextStyle(color: cs.error)),
            ),
          gap,
          TextFormField(
            controller: _customer,
            decoration: const InputDecoration(
              labelText: 'Müşteri adı *',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.words,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Müşteri adı gerekli' : null,
          ),
          gap,
          TextFormField(
            controller: _desc,
            decoration: const InputDecoration(
              labelText: 'İş tanımı',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
            maxLines: 4,
            minLines: 2,
            textCapitalization: TextCapitalization.sentences,
          ),
          gap,
          _priceSection(),
          gap,
          Row(
            children: [
              Expanded(
                child: DateBox(
                  label: 'Geliş tarihi',
                  value: _job.receivedAt,
                  onPicked: (d) => setState(() {
                    _job.receivedAt = d!;
                    _changed = true;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DateBox(
                  label: 'Teslim tarihi',
                  value: _job.dueAt,
                  clearable: true,
                  onPicked: (d) => setState(() {
                    _job.dueAt = d;
                    _changed = true;
                  }),
                ),
              ),
            ],
          ),
          gap,
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Öncelikli iş'),
            secondary: const Icon(Icons.priority_high),
            value: _priority,
            onChanged: (v) => setState(() {
              _priority = v;
              _changed = true;
            }),
          ),
          gap,
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _job.status,
                  decoration: const InputDecoration(
                    labelText: 'Durum',
                    border: OutlineInputBorder(),
                  ),
                  items: JobStatus.all
                      .map(
                        (s) => DropdownMenuItem(value: s, child: StatusChip(s)),
                      )
                      .toList(),
                  onChanged: (v) => setState(() {
                    _job.status = v!;
                    _changed = true;
                  }),
                ),
              ),
            ],
          ),
          gap,
          TextFormField(
            controller: _assignee,
            decoration: const InputDecoration(
              labelText: 'Sorumlu kişi',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.words,
          ),
          if (_assignees.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final a in _assignees)
                  ActionChip(
                    label: Text(a),
                    onPressed: () => _assignee.text = a,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ---------------- Ücret kalemleri ----------------

  Widget _priceSection() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final sym = Currency.symbol(_currency);
    double total = 0;
    var any = false;
    for (final r in _items) {
      final t = r.value.total;
      if (t != null) {
        total += t;
        any = true;
      }
    }
    var paid = 0.0;
    for (final x in _pays) {
      paid += x.value.amount ?? 0;
    }
    return InputDecorator(
      decoration: const InputDecoration(
        labelText: 'Ücret',
        border: OutlineInputBorder(),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<String>(
            segments: [
              for (final c in Currency.all)
                ButtonSegment(
                  value: c,
                  label: Text('${Currency.label(c)} ${Currency.symbol(c)}'),
                ),
            ],
            selected: {_currency},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() {
              _currency = v.first;
              _changed = true;
            }),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _items.length; i++) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _items[i].name,
                    decoration: InputDecoration(
                      labelText: 'Kalem ${i + 1} (ör. Kalıp, İşçilik)',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    textCapitalization: TextCapitalization.sentences,
                  ),
                ),
                IconButton(
                  tooltip: 'Kalemi sil',
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () => setState(() {
                    _items.removeAt(i).dispose();
                    _changed = true;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: 80,
                  child: TextField(
                    controller: _items[i].qty,
                    decoration: const InputDecoration(
                      labelText: 'Adet',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('×'),
                ),
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _items[i].unit,
                    decoration: InputDecoration(
                      labelText: 'Birim ücret',
                      suffixText: sym,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,

                  child: Text(
                    '= ${fmtMoney(_items[i].value.total, _currency)}',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() {
                _items.add(_ItemRow(PriceItem(qty: 1), _markChanged));
                _changed = true;
              }),
              icon: const Icon(Icons.add),
              label: const Text('Kalem ekle'),
            ),
          ),
          const Divider(height: 24),
          Text('Alınan para', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          for (var i = 0; i < _pays.length; i++) ...[
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextField(
                    controller: _pays[i].note,
                    decoration: const InputDecoration(
                      labelText: 'Not (peşinat, havale...)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _pays[i].amount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Tutar',
                      suffixText: sym,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Sil',
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _pays.removeAt(i).dispose();
                    _changed = true;
                  }),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() {
                _pays.add(_PayRow(Payment(), _markChanged));
                _changed = true;
              }),
              icon: const Icon(Icons.add),
              label: const Text('Ödeme ekle'),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              children: [
                if (paid > 0) ...[
                  _sumRow('Toplam', any ? fmtMoney(total, _currency) : '-', cs),
                  _sumRow('Alınan', '- ${fmtMoney(paid, _currency)}', cs),
                ],
                _sumRow(
                  paid > 0 ? 'KALAN' : 'TOPLAM',
                  any ? fmtMoney(total - paid, _currency) : '-',
                  cs,
                  big: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sumRow(
    String label,
    String value,
    ColorScheme cs, {
    bool big = false,
  }) {
    final st = TextStyle(
      fontWeight: big ? FontWeight.bold : FontWeight.w500,
      fontSize: big ? 18 : 14,
      color: cs.onPrimaryContainer,
    );
    return Row(
      children: [
        Text(label, style: st),
        const Spacer(),
        Text(value, style: st),
      ],
    );
  }

  Widget _revisionsTab() {
    final theme = Theme.of(context);
    return _centered(
      ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Müşterinin istediği değişiklikler burada ayrı ayrı kayıt altına '
                  'alınır.',
                  style: theme.textTheme.bodySmall,
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => _editRevision(null),
                icon: const Icon(Icons.add),
                label: const Text('Revizyon ekle'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_revisions.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Henüz revizyon yok.')),
            ),
          for (final r in _revisions)
            Card(
              child: ListTile(
                onTap: () => _editRevision(r),
                leading: CircleAvatar(
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Text(
                    'R${r.no}',
                    style: TextStyle(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(
                  r.description.isEmpty ? '(açıklama yok)' : r.description,
                ),
                subtitle: Text(
                  [
                    fmtDate(r.date),
                    if (r.author.isNotEmpty) r.author,
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.edit_outlined, size: 18),
              ),
            ),
        ],
      ),
    );
  }

  Widget _filesTab() {
    final mobile = Platform.isAndroid || Platform.isIOS;
    final images = _files.where((f) => f.isImage).toList();
    final docs = _files.where((f) => !f.isImage).toList();
    return _centered(
      ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (mobile)
                FilledButton.tonalIcon(
                  onPressed: () =>
                      _addFiles(() => _pickImage(ImageSource.camera)),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Fotoğraf çek'),
                ),
              if (mobile)
                FilledButton.tonalIcon(
                  onPressed: () =>
                      _addFiles(() => _pickImage(ImageSource.gallery)),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Galeriden'),
                ),
              FilledButton.tonalIcon(
                onPressed: () => _addFiles(_pickAnyFiles),
                icon: const Icon(Icons.attach_file),
                label: const Text('Dosya ekle'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Eklenen dosyalar buluta yedeklenir ve diğer cihazlara iner '
            '(dosya başına en fazla 50 MB).',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (_files.isEmpty) const Center(child: Text('Dosya yok.')),
          if (images.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in images)
                  FileThumb(
                    file: f,
                    onTap: () => _openFile(f),
                    onRemove: () => _removeFile(f),
                  ),
              ],
            ),
          if (docs.isNotEmpty) const SizedBox(height: 12),
          for (final f in docs)
            Card(
              child: ListTile(
                onTap: () => _openFile(f),
                leading: Icon(_iconFor(f.name)),
                title: Text(f.name, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  f.localPath == null
                      ? 'Bulutta, internet gelince inecek'
                      : f.remotePath == null
                      ? 'Henüz yedeklenmedi'
                      : 'Yedeklendi',
                ),
                trailing: IconButton(
                  tooltip: 'Sil',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _removeFile(f),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static IconData _iconFor(String name) => fileIcon(name);
}

IconData fileIcon(String name) {
  {
    final n = name.toLowerCase();
    if (n.endsWith('.pdf')) return Icons.picture_as_pdf_outlined;
    if (n.endsWith('.xlsx') || n.endsWith('.xls') || n.endsWith('.csv')) {
      return Icons.table_chart_outlined;
    }
    if (n.endsWith('.doc') || n.endsWith('.docx') || n.endsWith('.txt')) {
      return Icons.description_outlined;
    }
    if (n.endsWith('.dwg') ||
        n.endsWith('.dxf') ||
        n.endsWith('.step') ||
        n.endsWith('.stp') ||
        n.endsWith('.igs')) {
      return Icons.architecture_outlined;
    }
    return Icons.insert_drive_file_outlined;
  }
}

/// Tarih kutusu: dokununca takvim açılır.
class DateBox extends StatelessWidget {
  const DateBox({
    super.key,
    required this.label,
    required this.value,
    required this.onPicked,
    this.clearable = false,
  });

  final String label;
  final DateTime? value;
  final ValueChanged<DateTime?> onPicked;
  final bool clearable;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: value ?? DateTime.now(),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (d != null) onPicked(d);
      },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: clearable && value != null
              ? IconButton(
                  tooltip: 'Temizle',
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () => onPicked(null),
                )
              : const Icon(Icons.calendar_today, size: 18),
        ),
        child: Text(value == null ? 'Seç' : fmtDate(value)),
      ),
    );
  }
}

class _RevisionDialog extends StatefulWidget {
  const _RevisionDialog({required this.rev, required this.isNew});

  final Revision rev;
  final bool isNew;

  @override
  State<_RevisionDialog> createState() => _RevisionDialogState();
}

class _RevisionDialogState extends State<_RevisionDialog> {
  late final _no = TextEditingController(text: '${widget.rev.no}');
  late final _desc = TextEditingController(text: widget.rev.description);
  late DateTime _date = widget.rev.date;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.isNew ? 'Yeni revizyon' : 'Revizyon R${widget.rev.no}',
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                SizedBox(
                  width: 110,
                  child: TextField(
                    controller: _no,
                    decoration: const InputDecoration(
                      labelText: 'Rev. no',
                      prefixText: 'R',
                      border: OutlineInputBorder(),
                    ),
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DateBox(
                    label: 'Tarih',
                    value: _date,
                    onPicked: (d) => setState(() => _date = d ?? _date),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _desc,
              autofocus: widget.isNew,
              decoration: const InputDecoration(
                labelText: 'Ne değişti?',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
              maxLines: 5,
              minLines: 3,
              textCapitalization: TextCapitalization.sentences,
            ),
            if (widget.rev.author.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Kaydeden: ${widget.rev.author}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (!widget.isNew)
          TextButton(
            onPressed: () => Navigator.pop(context, 'delete'),
            child: Text(
              'Sil',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            widget.rev
              ..no = int.tryParse(_no.text) ?? widget.rev.no
              ..date = _date
              ..description = _desc.text.trim();
            Navigator.pop(context, 'save');
          },
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

class FileThumb extends StatelessWidget {
  const FileThumb({required this.file, required this.onTap, this.onRemove});

  final Attachment file;
  final VoidCallback onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final path = file.localPath;
    final exists = path != null && File(path).existsSync();
    return Stack(
      children: [
        InkWell(
          onTap: onTap,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Container(
              width: 120,
              height: 120,
              color: Colors.black12,
              child: exists
                  ? Image.file(File(path), fit: BoxFit.cover, cacheWidth: 300)
                  : const Center(
                      child: Tooltip(
                        message: 'Bulutta, internet gelince inecek',
                        child: Icon(Icons.cloud_download_outlined),
                      ),
                    ),
            ),
          ),
        ),
        if (onRemove != null)
          Positioned(
            right: 2,
            top: 2,
            child: Material(
              color: Colors.black54,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onRemove,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 16, color: Colors.white),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Eki açar: resimse uygulama içinde, değilse telefondaki/bilgisayardaki
/// uygun programla.
Future<void> openAttachment(BuildContext context, Attachment f) async {
  final path = f.localPath;
  if (path == null || !File(path).existsSync()) {
    showSnack(context, 'Dosya henüz bu cihaza inmedi. İnternet gelince iner.');
    return;
  }
  if (f.isImage) {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(f.name)),
          backgroundColor: Colors.black,
          body: Center(child: InteractiveViewer(child: Image.file(File(path)))),
        ),
      ),
    );
    return;
  }
  final r = await OpenFilex.open(path);
  if (r.type != ResultType.done && context.mounted) {
    showSnack(context, 'Bu dosyayı açacak uygulama bulunamadı.');
  }
}

/// Formdaki bir ücret kaleminin yazı kutuları.
class _ItemRow {
  _ItemRow(PriceItem it, VoidCallback onChange)
    : name = TextEditingController(text: it.name),
      qty = TextEditingController(text: fmtQty(it.qty)),
      unit = TextEditingController(
        text: it.unit == null
            ? ''
            : it.unit!.toStringAsFixed(2).replaceAll('.', ','),
      ) {
    for (final c in [name, qty, unit]) {
      c.addListener(onChange);
    }
  }

  final TextEditingController name, qty, unit;

  PriceItem get value => PriceItem(
    name: name.text.trim(),
    qty: parseMoney(qty.text),
    unit: parseMoney(unit.text),
  );

  void dispose() {
    name.dispose();
    qty.dispose();
    unit.dispose();
  }
}

/// Formdaki bir alınan para satırının yazı kutuları.
class _PayRow {
  _PayRow(Payment p, VoidCallback onChange)
    : note = TextEditingController(text: p.note),
      amount = TextEditingController(
        text: p.amount == null
            ? ''
            : p.amount!.toStringAsFixed(2).replaceAll('.', ','),
      ) {
    for (final c in [note, amount]) {
      c.addListener(onChange);
    }
  }

  final TextEditingController note, amount;

  Payment get value =>
      Payment(note: note.text.trim(), amount: parseMoney(amount.text));

  void dispose() {
    note.dispose();
    amount.dispose();
  }
}
