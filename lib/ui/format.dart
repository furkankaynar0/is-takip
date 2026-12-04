import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/job.dart';

final dateFmt = DateFormat('dd.MM.yyyy', 'tr_TR');
final moneyFmt = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

String fmtDate(DateTime? d) => d == null ? '' : dateFmt.format(d);
String fmtMoney(double? v) => v == null ? '' : moneyFmt.format(v);

/// "1.250,50" ya da "1250.5" gibi yazılan tutarı okur.
double? parseMoney(String text) {
  var t = text.trim().replaceAll('₺', '').replaceAll(' ', '');
  if (t.isEmpty) return null;
  if (t.contains(',')) {
    t = t.replaceAll('.', '').replaceAll(',', '.');
  }
  return double.tryParse(t);
}

Color statusColor(String status) => switch (status) {
      JobStatus.waiting => const Color(0xFFE6A100),
      JobStatus.inProgress => const Color(0xFF1F6FB2),
      JobStatus.done => const Color(0xFF2E9D52),
      JobStatus.delivered => const Color(0xFF6B7785),
      JobStatus.cancelled => const Color(0xFFC0392B),
      _ => Colors.grey,
    };

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    var c = statusColor(status);
    if (Theme.of(context).brightness == Brightness.dark) {
      c = Color.lerp(c, Colors.white, 0.35)!;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        border: Border.all(color: c.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(status,
          style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 12)),
    );
  }
}
