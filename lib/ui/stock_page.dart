import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/excel_export.dart';
import '../data/models.dart';
import '../main.dart';
import 'common.dart';
import 'format.dart';
import 'job_form_page.dart' show DateBox;

String fmtQty(double v) => v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toStringAsFixed(2).replaceAll('.', ',');

/// Malzeme yönetimi: stok kartları, giriş/çıkış hareketleri.
class StockPage extends StatefulWidget {
  const StockPage({super.key});

  @override
  State<StockPage> createState() => _StockPageState();
}

class _StockPageState extends State<StockPage> {
  List<StockItem> _all = [];
  String _q = '';
  bool _lowOnly = false;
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
    final list = await services.repo.stockItems();
    if (!mounted) return;
    setState(() {
      _all = list;
      _loading = false;
    });
  }

  List<StockItem> get _visible {
    final q = _q.trim().toLowerCase();
    return _all.where((m) {
      if (_lowOnly && !m.isLow) return false;
      if (q.isEmpty) return true;
      return m.code.toLowerCase().contains(q) || m.name.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _open(StockItem? m) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => StockFormPage(item: m?.copy())));

  Future<void> _move(StockItem m, bool incoming) async {
    final saved = await showMoveDialog(context, m, incoming);
    if (saved && mounted) {
      showSnack(context, incoming ? 'Giriş kaydedildi.' : 'Çıkış kaydedildi.');
    }
  }

  Future<void> _export() async {
    if (_all.isEmpty) return showSnack(context, 'Dışa aktarılacak malzeme yok.');
    final byId = {for (final m in _all) m.id: m};
    final moves = <(MaterialMove, StockItem?)>[];
    for (final m in _all) {
      for (final mv in await services.repo.movesOf(m.id)) {
        moves.add((mv, byId[mv.materialId]));
      }
    }
    moves.sort((a, b) => b.$1.date.compareTo(a.$1.date));
    final path =
        await saveXlsx('malzemeler', [stockSheet(_visible), movesSheet(moves)]);
    if (path != null && mounted) showSnack(context, 'Malzemeler Excel\'e aktarıldı.');
  }

  @override
  Widget build(BuildContext context) {
    final list = _visible;
    final wide = isWide(context);
    final cs = Theme.of(context).colorScheme;
    final lowCount = _all.where((m) => m.isLow).length;
    return Scaffold(
      appBar: pageAppBar(context, 'Malzemeler', onExport: _export),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'stock',
        onPressed: () => _open(null),
        icon: const Icon(Icons.add),
        label: const Text('Yeni malzeme'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Row(children: [
            Expanded(
              child: SearchField(
                  hint: 'Kod veya malzeme adı ara',
                  onChanged: (v) => setState(() => _q = v)),
            ),
            const SizedBox(width: 12),
            FilterChip(
              label: Text('Azalanlar ($lowCount)'),
              selected: _lowOnly,
              onSelected: (v) => setState(() => _lowOnly = v),
            ),
          ]),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
                  ? Center(
                      child: Text(_all.isEmpty
                          ? 'Henüz malzeme yok. "Yeni malzeme" ile ekle.'
                          : 'Aramaya uyan malzeme yok.'))
                  : wide
                      ? GridScroll(
                          child: styledTable(context, columns: const [
                            DataColumn(label: Text('Kod')),
                            DataColumn(label: Text('Malzeme')),
                            DataColumn(label: Text('Stok'), numeric: true),
                            DataColumn(label: Text('Birim')),
                            DataColumn(label: Text('Asgari'), numeric: true),
                            DataColumn(label: Text('Birim fiyat'), numeric: true),
                            DataColumn(label: Text('Hareket')),
                          ], rows: [
                            for (final m in list)
                              DataRow(onSelectChanged: (_) => _open(m), cells: [
                                DataCell(Text(m.code)),
                                DataCell(Text(m.name)),
                                DataCell(Text(fmtQty(m.stock),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: m.isLow ? cs.error : null))),
                                DataCell(Text(m.unit)),
                                DataCell(Text(m.minStock == null
                                    ? ''
                                    : fmtQty(m.minStock!))),
                                DataCell(Text(fmtMoney(m.price))),
                                DataCell(Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                          tooltip: 'Giriş',
                                          icon: const Icon(
                                              Icons.add_circle_outline),
                                          onPressed: () => _move(m, true)),
                                      IconButton(
                                          tooltip: 'Çıkış',
                                          icon: const Icon(
                                              Icons.remove_circle_outline),
                                          onPressed: () => _move(m, false)),
                                    ])),
                              ]),
                          ]),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.only(bottom: 88),
                          itemCount: list.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final m = list[i];
                            return ListTile(
                              onTap: () => _open(m),
                              title: Text(m.name),
                              subtitle: Text([
                                if (m.code.isNotEmpty) m.code,
                                if (m.price != null) fmtMoney(m.price),
                              ].join(' · ')),
                              trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('${fmtQty(m.stock)} ${m.unit}',
                                        style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: m.isLow ? cs.error : null)),
                                    IconButton(
                                        tooltip: 'Giriş',
                                        icon: const Icon(Icons.add_circle_outline),
                                        onPressed: () => _move(m, true)),
                                    IconButton(
                                        tooltip: 'Çıkış',
                                        icon: const Icon(
                                            Icons.remove_circle_outline),
                                        onPressed: () => _move(m, false)),
                                  ]),
                            );
                          },
                        ),
        ),
      ]),
    );
  }
}

/// Stok girişi/çıkışı kaydı penceresi. Kaydedildiyse true.
Future<bool> showMoveDialog(
    BuildContext context, StockItem item, bool incoming) async {
  final jobs = await services.repo.jobs();
  if (!context.mounted) return false;
  final r = await showDialog<bool>(
    context: context,
    builder: (_) => _MoveDialog(item: item, incoming: incoming, jobs: jobs),
  );
  return r ?? false;
}

class _MoveDialog extends StatefulWidget {
  const _MoveDialog(
      {required this.item, required this.incoming, required this.jobs});
  final StockItem item;
  final bool incoming;
  final List<Job> jobs;

  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  final _qty = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  Job? _job;
  String? _error;

  Future<void> _save() async {
    final q = parseMoney(_qty.text);
    if (q == null || q <= 0) {
      setState(() => _error = 'Miktar gir');
      return;
    }
    final mv = MaterialMove.create(widget.item.id, widget.incoming ? q : -q)
      ..date = _date
      ..note = _note.text.trim()
      ..author = services.authorName;
    if (_job != null) {
      mv
        ..jobId = _job!.id
        ..jobLabel = [
          if (_job!.customerNo.isNotEmpty) _job!.customerNo,
          _job!.customerName,
          if (_job!.description.isNotEmpty) _job!.description,
        ].join(' - ');
    }
    await services.db.save(mv.rec);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.jobs
        .where((j) => !JobStatus.closed.contains(j.status) || j == _job)
        .toList();
    return AlertDialog(
      title: Text('${widget.incoming ? 'Giriş' : 'Çıkış'}: ${widget.item.name}'),
      content: SizedBox(
        width: 440,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Mevcut stok: ${fmtQty(widget.item.stock)} ${widget.item.unit}'),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _qty,
                autofocus: true,
                decoration: InputDecoration(
                  labelText: 'Miktar',
                  suffixText: widget.item.unit,
                  errorText: _error,
                  border: const OutlineInputBorder(),
                ),
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DateBox(
                  label: 'Tarih',
                  value: _date,
                  onPicked: (d) => setState(() => _date = d ?? _date)),
            ),
          ]),
          const SizedBox(height: 12),
          if (!widget.incoming)
            DropdownButtonFormField<Job?>(
              initialValue: _job,
              isExpanded: true,
              decoration: const InputDecoration(
                  labelText: 'Hangi iş için? (isteğe bağlı)',
                  border: OutlineInputBorder()),
              items: [
                const DropdownMenuItem<Job?>(value: null, child: Text('—')),
                for (final j in open)
                  DropdownMenuItem<Job?>(
                    value: j,
                    child: Text(
                      [
                        if (j.customerNo.isNotEmpty) j.customerNo,
                        j.customerName,
                        if (j.description.isNotEmpty) j.description,
                      ].join(' - '),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: (v) => setState(() => _job = v),
            ),
          if (!widget.incoming) const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: InputDecoration(
              labelText: widget.incoming
                  ? 'Açıklama (tedarikçi, fatura no...)'
                  : 'Açıklama',
              border: const OutlineInputBorder(),
            ),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Vazgeç')),
        FilledButton(onPressed: _save, child: const Text('Kaydet')),
      ],
    );
  }
}

/// Malzeme kartı: bilgiler ve hareket geçmişi.
class StockFormPage extends StatefulWidget {
  const StockFormPage({super.key, this.item});
  final StockItem? item;

  @override
  State<StockFormPage> createState() => _StockFormPageState();
}

class _StockFormPageState extends State<StockFormPage> {
  late final StockItem _m = widget.item ?? StockItem.create();
  late bool _isNew = widget.item == null;
  late final _code = TextEditingController(text: _m.code);
  late final _name = TextEditingController(text: _m.name);
  late final _unit = TextEditingController(text: _m.unit);
  late final _min = TextEditingController(
      text: _m.minStock == null ? '' : fmtQty(_m.minStock!));
  late final _price = TextEditingController(
      text: _m.price == null
          ? ''
          : _m.price!.toStringAsFixed(2).replaceAll('.', ','));
  late final _notes = TextEditingController(text: _m.notes);
  final _formKey = GlobalKey<FormState>();
  List<MaterialMove> _moves = [];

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
    if (_isNew) return;
    final moves = await services.repo.movesOf(_m.id);
    if (!mounted) return;
    setState(() {
      _moves = moves;
      _m.stock = moves.fold(0.0, (s, e) => s + e.qty);
    });
  }

  Future<bool> _save({bool stay = false}) async {
    if (!_formKey.currentState!.validate()) return false;
    _m
      ..code = _code.text.trim()
      ..name = _name.text.trim()
      ..unit = _unit.text.trim()
      ..minStock = parseMoney(_min.text)
      ..price = parseMoney(_price.text)
      ..notes = _notes.text.trim();
    await services.db.save(_m.rec);
    if (!mounted) return true;
    if (stay) {
      setState(() => _isNew = false);
    } else {
      Navigator.of(context).pop();
    }
    return true;
  }

  Future<void> _move(bool incoming) async {
    if (_isNew && !await _save(stay: true)) return;
    if (!mounted) return;
    await showMoveDialog(context, _m, incoming);
  }

  Future<void> _deleteMove(MaterialMove mv) async {
    if (!await confirm(context, 'Hareket silinsin mi?',
        '${fmtDate(mv.date)} tarihli ${fmtQty(mv.qty.abs())} ${_m.unit} kaydı silinir.',
        yes: 'Sil')) {
      return;
    }
    await services.db.delete(mv.rec);
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Malzeme silinsin mi?',
        'Malzeme kartı tüm cihazlardan silinir.',
        yes: 'Sil')) {
      return;
    }
    await services.db.delete(_m.rec);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    InputDecoration dec(String l, {String? suffix}) => InputDecoration(
        labelText: l, suffixText: suffix, border: const OutlineInputBorder());
    final cs = Theme.of(context).colorScheme;
    final numFmt = [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))];
    return Scaffold(
      appBar: AppBar(
        title: Text(_isNew ? 'Yeni malzeme' : _m.name),
        actions: [
          if (!_isNew)
            IconButton(
                tooltip: 'Sil',
                icon: const Icon(Icons.delete_outline),
                onPressed: _delete),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
                onPressed: () => _save(),
                icon: const Icon(Icons.check),
                label: const Text('Kaydet')),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Row(children: [
                SizedBox(
                    width: 150,
                    child: TextFormField(
                        controller: _code, decoration: dec('Kod'))),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _name,
                    decoration: dec('Malzeme adı *'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Ad gerekli' : null,
                  ),
                ),
              ]),
              gap,
              Row(children: [
                Expanded(
                    child: TextFormField(
                        controller: _unit,
                        decoration: dec('Birim (Adet, Kg, m...)'))),
                const SizedBox(width: 12),
                Expanded(
                    child: TextFormField(
                        controller: _min,
                        decoration: dec('Asgari stok'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: numFmt)),
                const SizedBox(width: 12),
                Expanded(
                    child: TextFormField(
                        controller: _price,
                        decoration: dec('Birim fiyat', suffix: '₺'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: numFmt)),
              ]),
              gap,
              TextFormField(
                  controller: _notes,
                  decoration: dec('Notlar'),
                  maxLines: 2,
                  minLines: 1),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Mevcut stok'),
                            Text('${fmtQty(_m.stock)} ${_unit.text}',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(
                                        color: _m.isLow ? cs.error : null,
                                        fontWeight: FontWeight.bold)),
                          ]),
                    ),
                    FilledButton.tonalIcon(
                        onPressed: () => _move(true),
                        icon: const Icon(Icons.add),
                        label: const Text('Giriş')),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                        onPressed: () => _move(false),
                        icon: const Icon(Icons.remove),
                        label: const Text('Çıkış')),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              Text('Hareketler', style: Theme.of(context).textTheme.titleMedium),
              if (_moves.isEmpty)
                const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Henüz hareket yok.')),
              for (final mv in _moves)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    mv.qty >= 0 ? Icons.south_west : Icons.north_east,
                    color: mv.qty >= 0 ? const Color(0xFF2E9D52) : cs.error,
                  ),
                  title: Text(
                      '${mv.qty >= 0 ? 'Giriş' : 'Çıkış'}  ${fmtQty(mv.qty.abs())} ${_m.unit}'),
                  subtitle: Text([
                    fmtDate(mv.date),
                    if (mv.jobLabel.isNotEmpty) mv.jobLabel,
                    if (mv.note.isNotEmpty) mv.note,
                    if (mv.author.isNotEmpty) mv.author,
                  ].join(' · ')),
                  trailing: IconButton(
                      tooltip: 'Sil',
                      icon: const Icon(Icons.delete_outline, size: 20),
                      onPressed: () => _deleteMove(mv)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
