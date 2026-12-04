import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../data/job.dart';
import '../main.dart';
import 'format.dart';

const _uuid = Uuid();

/// Yeni iş ekleme ya da var olan işi düzenleme ekranı.
class JobFormPage extends StatefulWidget {
  const JobFormPage({super.key, this.job});

  final Job? job;

  @override
  State<JobFormPage> createState() => _JobFormPageState();
}

class _JobFormPageState extends State<JobFormPage> {
  late final bool _isNew = widget.job == null;
  late final Job _job = widget.job ??
      Job(
        id: _uuid.v4(),
        receivedAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

  late final _customer = TextEditingController(text: _job.customerName);
  late final _phone = TextEditingController(text: _job.phone);
  late final _desc = TextEditingController(text: _job.description);
  late final _price = TextEditingController(
      text: _job.price == null
          ? ''
          : _job.price!.toStringAsFixed(2).replaceAll('.', ','));
  late final _assignee = TextEditingController(text: _job.assignee);

  final _formKey = GlobalKey<FormState>();
  List<JobPhoto> _photos = [];
  final List<JobPhoto> _added = [];
  final List<JobPhoto> _removed = [];
  List<String> _assignees = [];
  bool _changed = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _loadPhotos();
    services.db.allJobs().then((jobs) {
      if (!mounted) return;
      setState(() {
        _assignees = jobs
            .map((j) => j.assignee.trim())
            .where((a) => a.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
      });
    });
    for (final c in [_customer, _phone, _desc, _price, _assignee]) {
      c.addListener(() => _changed = true);
    }
  }

  Future<void> _loadPhotos() async {
    final list = await services.db.photosOf(_job.id);
    if (!mounted) return;
    setState(() {
      _photos = [
        ...list.where((ph) => !_removed.any((r) => r.id == ph.id)),
        ..._added.where((a) => !list.any((ph) => ph.id == a.id)),
      ];
    });
  }

  Future<void> _addPhoto(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 75,
      );
      if (picked == null) return;
      final id = _uuid.v4();
      final dest = p.join(services.photoDir, '$id.jpg');
      await File(picked.path).copy(dest);
      final photo = JobPhoto(id: id, jobId: _job.id, localPath: dest);
      setState(() {
        _added.add(photo);
        _photos.add(photo);
        _changed = true;
      });
    } catch (e) {
      _snack('Fotoğraf eklenemedi: $e');
    }
  }

  void _removePhoto(JobPhoto photo) {
    setState(() {
      _photos.removeWhere((ph) => ph.id == photo.id);
      if (_added.any((a) => a.id == photo.id)) {
        _added.removeWhere((a) => a.id == photo.id);
        try {
          File(photo.localPath!).deleteSync();
        } catch (_) {}
      } else {
        _removed.add(photo);
      }
      _changed = true;
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    _job
      ..customerName = _customer.text.trim()
      ..phone = _phone.text.trim()
      ..description = _desc.text.trim()
      ..price = parseMoney(_price.text)
      ..assignee = _assignee.text.trim();
    for (final ph in _added) {
      await services.db.addPhoto(ph);
    }
    for (final ph in _removed) {
      await services.db.removePhoto(ph);
    }
    await services.db.saveJob(_job);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    final ok = await _ask('Bu iş silinsin mi?',
        'Silinen iş tüm cihazlardan kalkar.', 'Sil');
    if (!ok) return;
    await services.db.deleteJob(_job);
    if (mounted) Navigator.of(context).pop();
  }

  /// Kaydetmeden çıkarken eklenen fotoğraf dosyalarını temizler.
  void _discard() {
    for (final ph in _added) {
      try {
        File(ph.localPath!).deleteSync();
      } catch (_) {}
    }
  }

  Future<bool> _ask(String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Vazgeç')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
          ],
        ),
      ) ??
      false;

  void _snack(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _pickDate({required bool due}) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: (due ? _job.dueAt : _job.receivedAt) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null) return;
    setState(() {
      if (due) {
        _job.dueAt = picked;
      } else {
        _job.receivedAt = picked;
      }
      _changed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final canUseCamera = Platform.isAndroid || Platform.isIOS;
    const gap = SizedBox(height: 14);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_saving) return;
        if (!_changed ||
            await _ask('Değişiklikler kaydedilmedi',
                'Kaydetmeden çıkmak istiyor musun?', 'Çık')) {
          _discard();
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'Yeni iş' : 'İşi düzenle'),
          actions: [
            if (!_isNew)
              IconButton(
                tooltip: 'Sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: _delete,
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.check),
                label: const Text('Kaydet'),
              ),
            ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  TextFormField(
                    controller: _customer,
                    decoration: const InputDecoration(
                        labelText: 'Müşteri adı *',
                        border: OutlineInputBorder()),
                    textCapitalization: TextCapitalization.words,
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Müşteri adı gerekli'
                        : null,
                  ),
                  gap,
                  TextFormField(
                    controller: _phone,
                    decoration: InputDecoration(
                      labelText: 'Telefon',
                      border: const OutlineInputBorder(),
                      suffixIcon: _phone.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Kopyala',
                              icon: const Icon(Icons.copy, size: 18),
                              onPressed: () {
                                Clipboard.setData(
                                    ClipboardData(text: _phone.text));
                                _snack('Telefon kopyalandı');
                              },
                            ),
                    ),
                    keyboardType: TextInputType.phone,
                  ),
                  gap,
                  TextFormField(
                    controller: _desc,
                    decoration: const InputDecoration(
                        labelText: 'İş tanımı',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder()),
                    maxLines: 4,
                    minLines: 2,
                    textCapitalization: TextCapitalization.sentences,
                  ),
                  gap,
                  Row(children: [
                    Expanded(
                      child: _DateBox(
                        label: 'Geliş tarihi',
                        value: _job.receivedAt,
                        onTap: () => _pickDate(due: false),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _DateBox(
                        label: 'Teslim tarihi',
                        value: _job.dueAt,
                        onTap: () => _pickDate(due: true),
                        onClear: _job.dueAt == null
                            ? null
                            : () => setState(() {
                                  _job.dueAt = null;
                                  _changed = true;
                                }),
                      ),
                    ),
                  ]),
                  gap,
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _job.status,
                        decoration: const InputDecoration(
                            labelText: 'Durum', border: OutlineInputBorder()),
                        items: JobStatus.all
                            .map((s) => DropdownMenuItem(
                                value: s, child: StatusChip(s)))
                            .toList(),
                        onChanged: (v) => setState(() {
                          _job.status = v!;
                          _changed = true;
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        decoration: const InputDecoration(
                            labelText: 'Ücret',
                            suffixText: '₺',
                            border: OutlineInputBorder()),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
                        ],
                        validator: (v) => (v != null &&
                                v.trim().isNotEmpty &&
                                parseMoney(v) == null)
                            ? 'Geçerli bir tutar yaz'
                            : null,
                      ),
                    ),
                  ]),
                  gap,
                  TextFormField(
                    controller: _assignee,
                    decoration: const InputDecoration(
                        labelText: 'Sorumlu kişi',
                        border: OutlineInputBorder()),
                    textCapitalization: TextCapitalization.words,
                  ),
                  if (_assignees.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final a in _assignees)
                        ActionChip(
                          label: Text(a),
                          onPressed: () => _assignee.text = a,
                        ),
                    ]),
                  ],
                  const SizedBox(height: 20),
                  Row(children: [
                    Text('Fotoğraflar',
                        style: Theme.of(context).textTheme.titleMedium),
                    const Spacer(),
                    if (canUseCamera)
                      TextButton.icon(
                        onPressed: () => _addPhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Çek'),
                      ),
                    TextButton.icon(
                      onPressed: () => _addPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(canUseCamera ? 'Galeri' : 'Dosyadan ekle'),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  if (_photos.isEmpty)
                    const Text('Fotoğraf yok.')
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final ph in _photos)
                          _PhotoThumb(
                            photo: ph,
                            onRemove: () => _removePhoto(ph),
                          ),
                      ],
                    ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox(
      {required this.label, required this.value, required this.onTap, this.onClear});

  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: onClear == null
              ? const Icon(Icons.calendar_today, size: 18)
              : IconButton(
                  tooltip: 'Temizle',
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: onClear),
        ),
        child: Text(value == null ? 'Seç' : fmtDate(value)),
      ),
    );
  }
}

class _PhotoThumb extends StatelessWidget {
  const _PhotoThumb({required this.photo, required this.onRemove});

  final JobPhoto photo;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final path = photo.localPath;
    final exists = path != null && File(path).existsSync();
    return Stack(children: [
      InkWell(
        onTap: exists
            ? () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => Scaffold(
                      appBar: AppBar(),
                      backgroundColor: Colors.black,
                      body: Center(
                          child: InteractiveViewer(
                              child: Image.file(File(path)))),
                    )))
            : null,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Container(
            width: 110,
            height: 110,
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
    ]);
  }
}
