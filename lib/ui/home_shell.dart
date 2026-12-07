import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../main.dart';
import 'customers_page.dart';
import 'jobs_page.dart';

/// Ana ekran: İşler, İşlenenler ve Cariler sayfaları arasında geçiş.
/// Bilgisayarda solda dikey menü, telefonda altta sekmeler.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Uygulama arka plandan dönünce hemen eşitle (arka planda zamanlayıcılar
  /// durabiliyor; diğer cihazdaki değişiklikler hemen gelsin).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) services.sync.syncNow();
  }

  static const _pages = [
    JobsPage(),
    JobsPage(status: JobStatus.done, title: 'Tamamlandı'),
    JobsPage(status: JobStatus.delivered, title: 'Teslim'),
    JobsPage(status: JobStatus.paymentPending, title: 'Ödeme'),
    JobsPage(status: JobStatus.processed, title: 'İşlendi'),
    CustomersPage(),
  ];
  static const _items = [
    (Icons.assignment_outlined, Icons.assignment, 'İşler'),
    (Icons.check_circle_outline, Icons.check_circle, 'Tamamlandı'),
    (Icons.local_shipping_outlined, Icons.local_shipping, 'Teslim'),
    (Icons.payments_outlined, Icons.payments, 'Ödeme'),
    (Icons.inventory_2_outlined, Icons.inventory_2, 'İşlendi'),
    (Icons.people_outline, Icons.people, 'Cari'),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final body = IndexedStack(index: _index, children: _pages);
    if (wide) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (i) => setState(() => _index = i),
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (final it in _items)
                  NavigationRailDestination(
                    icon: Icon(it.$1),
                    selectedIcon: Icon(it.$2),
                    label: Text(it.$3),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: body),
          ],
        ),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: _BottomBar(
        index: _index,
        onTap: (i) => setState(() => _index = i),
        items: _items,
      ),
    );
  }
}

/// Alt sekme çubuğu. Etiketler hiçbir zaman ikiye bölünmez, gerekirse küçülür.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.index,
    required this.onTap,
    required this.items,
  });

  final int index;
  final ValueChanged<int> onTap;
  final List<(IconData, IconData, String)> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final bg = dark ? Colors.black : cs.surfaceContainer;
    return Material(
      color: bg,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => onTap(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 44,
                          height: 28,
                          decoration: BoxDecoration(
                            color: i == index
                                ? cs.primary.withValues(alpha: 0.22)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            i == index ? items[i].$2 : items[i].$1,
                            size: 22,
                            color: i == index
                                ? cs.primary
                                : cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              items[i].$3,
                              maxLines: 1,
                              softWrap: false,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: i == index
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: i == index
                                    ? cs.primary
                                    : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
