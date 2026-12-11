import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repo.dart';

final dateFmt = DateFormat('dd.MM.yyyy', 'tr_TR');
final moneyFmt = NumberFormat.currency(locale: 'tr_TR', symbol: '₺');

String fmtDate(DateTime? d) => d == null ? '' : dateFmt.format(d);
String fmtMoney(double? v, [String currency = Currency.tl]) => v == null
    ? ''
    : NumberFormat.currency(
        locale: 'tr_TR',
        symbol: Currency.symbol(currency),
      ).format(v);

/// Adet gösterimi: 3 ya da 2,5.
String fmtQty(double? v) => v == null
    ? ''
    : v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toString().replaceAll('.', ',');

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
  JobStatus.paymentPending => const Color(0xFFD9822B),
  JobStatus.processed => const Color(0xFF7B52AB),
  JobStatus.cancelled => const Color(0xFFC0392B),
  _ => Colors.grey,
};

/// Koyu temada canlı (neon) durum renkleri.
Color _neon(String status) => switch (status) {
  JobStatus.waiting => const Color(0xFFFFB020),
  JobStatus.inProgress => const Color(0xFF38BDF8),
  JobStatus.done => const Color(0xFF34D399),
  JobStatus.delivered => const Color(0xFF9CA3C0),
  JobStatus.paymentPending => const Color(0xFFFF9F43),
  JobStatus.processed => const Color(0xFFC4A1FF),
  JobStatus.cancelled => const Color(0xFFFB7185),
  _ => Colors.grey,
};

/// "Öncelikli" iş etiketi.
class PriorityChip extends StatelessWidget {
  const PriorityChip({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = dark ? const Color(0xFFFF5470) : const Color(0xFFC62828);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.priority_high,
            size: 13,
            color: dark ? Colors.black : Colors.white,
          ),
          Text(
            'Öncelikli',
            style: TextStyle(
              color: dark ? Colors.black : Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// Listedeki ücret yazısı: tek kalem ve adet 1'den çoksa "2 × ₺500 = ₺1.000",
/// değilse toplam.
String jobPriceLabel(Job j) {
  if (j.price == null) return '';
  final items = j.items;
  if (items.length == 1 &&
      items.first.unit != null &&
      (items.first.qty ?? 1) != 1) {
    final it = items.first;
    return '${fmtQty(it.qty)} × ${fmtMoney(it.unit, j.currency)} = '
        '${fmtMoney(j.price, j.currency)}';
  }
  return fmtMoney(j.price, j.currency);
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final c = dark ? _neon(status) : statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: dark ? 0.18 : 0.12),
        border: Border.all(color: c.withValues(alpha: dark ? 0.9 : 0.6)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status,
        style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 12),
      ),
    );
  }
}

int compareNoStr(String a, String b) => compareNo(a, b);

/// Cari numarası rozeti.
class NoBadge extends StatelessWidget {
  const NoBadge(this.no, {super.key});

  final String no;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: cs.secondaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        no,
        style: TextStyle(
          color: cs.onSecondaryContainer,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
