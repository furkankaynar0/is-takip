import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/job.dart';
import 'format.dart';

enum JobField {
  customerName('Müşteri'),
  phone('Telefon'),
  description('İş tanımı'),
  receivedAt('Geliş tarihi'),
  dueAt('Teslim tarihi'),
  status('Durum'),
  price('Ücret'),
  assignee('Sorumlu');

  const JobField(this.label);
  final String label;
}

/// Tablodaki bir hücreye tıklanınca o alanı düzenler. Değiştiyse işi,
/// vazgeçildiyse null döndürür.
Future<Job?> editJobField(BuildContext context, Job job, JobField field,
    {List<String> assignees = const []}) async {
  switch (field) {
    case JobField.receivedAt:
    case JobField.dueAt:
      final current = field == JobField.receivedAt ? job.receivedAt : job.dueAt;
      final picked = await showDatePicker(
        context: context,
        initialDate: current ?? DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        helpText: field.label,
      );
      if (picked == null) return null;
      if (field == JobField.receivedAt) {
        job.receivedAt = picked;
      } else {
        job.dueAt = picked;
      }
      return job;

    case JobField.status:
      final s = await showDialog<String>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Durum'),
          children: [
            for (final st in JobStatus.all)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, st),
                child: Row(children: [
                  StatusChip(st),
                  if (st == job.status) ...[
                    const SizedBox(width: 8),
                    const Icon(Icons.check, size: 18),
                  ],
                ]),
              ),
          ],
        ),
      );
      if (s == null || s == job.status) return null;
      return job..status = s;

    case JobField.customerName:
    case JobField.phone:
    case JobField.description:
    case JobField.price:
    case JobField.assignee:
      final initial = switch (field) {
        JobField.customerName => job.customerName,
        JobField.phone => job.phone,
        JobField.description => job.description,
        JobField.price => job.price == null
            ? ''
            : job.price!.toStringAsFixed(2).replaceAll('.', ','),
        _ => job.assignee,
      };
      final text = await showDialog<String>(
        context: context,
        builder: (ctx) => _TextEditDialog(
          field: field,
          initial: initial,
          suggestions: field == JobField.assignee ? assignees : const [],
        ),
      );
      if (text == null || text == initial) return null;
      switch (field) {
        case JobField.customerName:
          job.customerName = text.trim();
        case JobField.phone:
          job.phone = text.trim();
        case JobField.description:
          job.description = text.trim();
        case JobField.price:
          job.price = parseMoney(text);
        default:
          job.assignee = text.trim();
      }
      return job;
  }
}

class _TextEditDialog extends StatefulWidget {
  const _TextEditDialog(
      {required this.field, required this.initial, required this.suggestions});

  final JobField field;
  final String initial;
  final List<String> suggestions;

  @override
  State<_TextEditDialog> createState() => _TextEditDialogState();
}

class _TextEditDialogState extends State<_TextEditDialog> {
  late final _c = TextEditingController(text: widget.initial)
    ..selection =
        TextSelection(baseOffset: 0, extentOffset: widget.initial.length);
  String? _error;

  void _save() {
    if (widget.field == JobField.price &&
        _c.text.trim().isNotEmpty &&
        parseMoney(_c.text) == null) {
      setState(() => _error = 'Geçerli bir tutar yaz (ör. 1250,50)');
      return;
    }
    Navigator.pop(context, _c.text);
  }

  @override
  Widget build(BuildContext context) {
    final multiline = widget.field == JobField.description;
    return AlertDialog(
      title: Text(widget.field.label),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: _c,
            autofocus: true,
            maxLines: multiline ? 5 : 1,
            keyboardType: switch (widget.field) {
              JobField.phone => TextInputType.phone,
              JobField.price =>
                const TextInputType.numberWithOptions(decimal: true),
              _ => multiline ? TextInputType.multiline : TextInputType.text,
            },
            inputFormatters: widget.field == JobField.price
                ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
                : null,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              errorText: _error,
              suffixText: widget.field == JobField.price ? '₺' : null,
            ),
            onSubmitted: multiline ? null : (_) => _save(),
          ),
          if (widget.suggestions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final s in widget.suggestions)
                  ActionChip(
                      label: Text(s),
                      onPressed: () => Navigator.pop(context, s)),
              ],
            ),
          ],
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Vazgeç')),
        FilledButton(onPressed: _save, child: const Text('Kaydet')),
      ],
    );
  }
}
