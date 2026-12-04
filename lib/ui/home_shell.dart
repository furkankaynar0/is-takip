import 'package:material_ui/material_ui.dart';

import 'customers_page.dart';
import 'jobs_page.dart';
import 'stock_page.dart';

/// Ana ekran: İşler, Cariler ve Malzemeler sayfaları arasında geçiş.
/// Bilgisayarda solda dikey menü, telefonda altta sekmeler.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const _pages = [JobsPage(), CustomersPage(), StockPage()];
  static const _items = [
    (Icons.assignment_outlined, Icons.assignment, 'İşler'),
    (Icons.people_outline, Icons.people, 'Cariler'),
    (Icons.inventory_2_outlined, Icons.inventory_2, 'Malzemeler'),
  ];

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final body = IndexedStack(index: _index, children: _pages);
    if (wide) {
      return Scaffold(
        body: Row(children: [
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            labelType: NavigationRailLabelType.all,
            destinations: [
              for (final (icon, sel, label) in _items)
                NavigationRailDestination(
                    icon: Icon(icon),
                    selectedIcon: Icon(sel),
                    label: Text(label)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ]),
      );
    }
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final (icon, sel, label) in _items)
            NavigationDestination(
                icon: Icon(icon), selectedIcon: Icon(sel), label: label),
        ],
      ),
    );
  }
}
