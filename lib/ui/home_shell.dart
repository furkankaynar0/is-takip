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
    (Icons.people_outline, Icons.people, 'Cariler'),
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final it in _items)
            NavigationDestination(
              icon: Icon(it.$1),
              selectedIcon: Icon(it.$2),
              label: it.$3,
            ),
        ],
      ),
    );
  }
}
