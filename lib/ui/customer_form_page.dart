import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../main.dart';
import 'common.dart';
import 'format.dart';
import 'job_form_page.dart';
import 'job_view_page.dart';
import 'output.dart';
import '../data/reports.dart';

/// Cari (müşteri) ekleme / düzenleme. Kaydedilen cariyi geri döndürür.
class CustomerFormPage extends StatefulWidget {
  const CustomerFormPage({
    super.key,
    this.customer,
    this.presetNo = '',
    this.presetName = '',
    this.presetPhone = '',
  });

  final Customer? customer;
  final String presetNo;
  final String presetName;
  final String presetPhone;

  @override
  State<CustomerFormPage> createState() => _CustomerFormPageState();
}

class _CustomerFormPageState extends State<CustomerFormPage> {
  late final bool _isNew = widget.customer == null;
  late final Customer _c = widget.customer?.copy() ?? Customer.create('');
  late final _no = TextEditingController(text: _c.no);
  late final _name = TextEditingController(
    text: _isNew ? widget.presetName : _c.name,
  );
  late final _phone = TextEditingController(
    text: _isNew ? widget.presetPhone : _c.phone,
  );
  late final _email = TextEditingController(text: _c.email);
  late final _address = TextEditingController(text: _c.address);
  late final _tax = TextEditingController(text: _c.taxNo);
  late final _notes = TextEditingController(text: _c.notes);
  final _formKey = GlobalKey<FormState>();
  List<Job> _jobs = [];
  String? _noError;

  @override
  void initState() {
    super.initState();
    if (_isNew) {
      if (widget.presetNo.isNotEmpty) {
        _no.text = widget.presetNo;
      } else {
        services.repo.nextCustomerNo().then((n) {
          if (mounted && _no.text.isEmpty) _no.text = n;
        });
      }
    } else {
      services.repo.jobsOfCustomer(_c.id).then((j) {
        if (mounted) setState(() => _jobs = j);
      });
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final existing = await services.repo.customerByNo(_no.text);
    if (existing != null && existing.id != _c.id) {
      setState(
        () => _noError = 'Bu numara "${existing.name}" carisinde kullanılıyor.',
      );
      return;
    }
    _c
      ..no = _no.text.trim()
      ..name = _name.text.trim()
      ..phone = _phone.text.trim()
      ..email = _email.text.trim()
      ..address = _address.text.trim()
      ..taxNo = _tax.text.trim()
      ..notes = _notes.text.trim();
    await services.db.save(_c.rec);
    // Bu cariye bağlı işlerde görünen adı/telefonu güncelle.
    for (final j in await services.repo.jobsOfCustomer(_c.id)) {
      if (j.customerName != _c.name ||
          j.phone != _c.phone ||
          j.customerNo != _c.no) {
        j.applyCustomer(_c);
        await services.db.save(j.rec);
      }
    }
    if (mounted) Navigator.of(context).pop(_c);
  }

  Future<void> _delete() async {
    final note = _jobs.isEmpty
        ? 'Cari çöp kutusuna taşınır, 30 gün içinde geri alınabilir.'
        : 'Bu cariye bağlı ${_jobs.length} iş var. İşler silinmez, '
              'müşteri adı işlerde kalır.';
    if (!await confirm(context, 'Cari silinsin mi?', note, yes: 'Sil')) return;
    await services.db.delete(_c.rec);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    InputDecoration dec(String l) =>
        InputDecoration(labelText: l, border: const OutlineInputBorder());
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Yeni cari' : 'Cari ${_c.no}'),
        actions: [
          if (!_isNew)
            OutputButton(
              label: 'Cari iş dökümü',
              report: () async =>
                  customerReport(_c, await services.repo.jobsOfCustomer(_c.id)),
            ),
          if (!_isNew)
            IconButton(
              tooltip: 'Sil',
              icon: const Icon(Icons.delete_outline),
              onPressed: _delete,
            ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              onPressed: _save,
              icon: const Icon(Icons.check),
              label: const Text('Kaydet'),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 150,
                      child: TextFormField(
                        controller: _no,
                        decoration: dec('Cari No *')
                            .copyWith(errorText: _noError),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Gerekli' : null,
                        onChanged: (_) => setState(() => _noError = null),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _name,
                        decoration: dec('Ad / Ünvan *'),
                        textCapitalization: TextCapitalization.words,
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Ad gerekli'
                            : null,
                      ),
                    ),
                  ],
                ),
                gap,
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _phone,
                        decoration: dec('Telefon'),
                        keyboardType: TextInputType.phone,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _email,
                        decoration: dec('E-posta'),
                        keyboardType: TextInputType.emailAddress,
                      ),
                    ),
                  ],
                ),
                gap,
                TextFormField(
                  controller: _address,
                  decoration: dec('Adres'),
                  maxLines: 2,
                  minLines: 1,
                ),
                gap,
                TextFormField(
                  controller: _tax,
                  decoration: dec('Vergi no / TC'),
                ),
                gap,
                TextFormField(
                  controller: _notes,
                  decoration: dec('Notlar'),
                  maxLines: 3,
                  minLines: 1,
                ),
                if (!_isNew) ...[
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Text(
                        'İşleri (${_jobs.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => JobFormPage(customer: _c),
                            ),
                          );
                          final j = await services.repo.jobsOfCustomer(_c.id);
                          if (mounted) setState(() => _jobs = j);
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Bu cariye yeni iş'),
                      ),
                    ],
                  ),
                  for (final j in _jobs)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        j.description.isEmpty ? '(tanımsız iş)' : j.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${fmtDate(j.receivedAt)} · ${fmtMoney(j.price, j.currency)}',
                      ),
                      trailing: StatusChip(j.status),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => JobViewPage(jobId: j.id),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
