import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../main.dart';
import 'format.dart';

/// Cari listesinden arayıp seçme penceresi.
Future<Customer?> pickCustomer(BuildContext context) async {
  final all = await services.repo.customers();
  if (!context.mounted) return null;
  return showDialog<Customer>(
    context: context,
    builder: (_) => _PickerDialog(all: all),
  );
}

class _PickerDialog extends StatefulWidget {
  const _PickerDialog({required this.all});
  final List<Customer> all;

  @override
  State<_PickerDialog> createState() => _PickerDialogState();
}

class _PickerDialogState extends State<_PickerDialog> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final list = widget.all.where((c) {
      if (q.isEmpty) return true;
      return normalizeNo(c.no) == normalizeNo(q) ||
          c.no.toLowerCase().startsWith(q) ||
          c.name.toLowerCase().contains(q) ||
          c.phone.contains(q);
    }).toList();
    return AlertDialog(
      title: const Text('Cari seç'),
      content: SizedBox(
        width: 480,
        height: 460,
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Cari no, ad veya telefon',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _q = v),
              onSubmitted: (_) {
                if (list.length == 1) Navigator.pop(context, list.first);
              },
            ),
            const SizedBox(height: 8),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('Cari bulunamadı.'))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final c = list[i];
                        return ListTile(
                          leading: NoBadge(c.no),
                          title: Text(c.name),
                          subtitle: c.phone.isEmpty ? null : Text(c.phone),
                          onTap: () => Navigator.pop(context, c),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
      ],
    );
  }
}
