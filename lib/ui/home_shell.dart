import 'package:material_ui/material_ui.dart';

import '../data/repo.dart';
import '../main.dart';
import 'customers_page.dart';
import 'jobs_page.dart';
import 'team_pages.dart';

/// Ana ekran: İşler, Cariler, Mesajlar ve Üyeler sayfaları arasında geçiş.
/// Bilgisayarda solda dikey menü, telefonda altta sekmeler.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  int _unread = 0;

  static const _messagesIndex = 2;
  static const _pages = [
    JobsPage(),
    CustomersPage(),
    MessagesPage(),
    MembersPage(),
  ];
  static const _items = [
    (Icons.assignment_outlined, Icons.assignment, 'İşler'),
    (Icons.people_outline, Icons.people, 'Cariler'),
    (Icons.chat_bubble_outline, Icons.chat_bubble, 'Mesajlar'),
    (Icons.badge_outlined, Icons.badge, 'Üyeler'),
  ];

  @override
  void initState() {
    super.initState();
    services.db.addListener(_countUnread);
    _countUnread();
  }

  @override
  void dispose() {
    services.db.removeListener(_countUnread);
    super.dispose();
  }

  Future<void> _countUnread() async {
    if (_index == _messagesIndex) {
      if (_unread != 0 && mounted) setState(() => _unread = 0);
      return;
    }
    final last = services.settings.lastRead;
    final me = services.userId;
    final n = (await services.repo.messages())
        .where((m) => m.authorId != me && m.sentAt.isAfter(last))
        .length;
    if (mounted && n != _unread) setState(() => _unread = n);
  }

  void _select(int i) {
    setState(() => _index = i);
    services.sync.setFastMode(i == _messagesIndex);
    _countUnread();
  }

  Widget _icon(int i, IconData icon) {
    final w = Icon(icon);
    if (i != _messagesIndex || _unread == 0) return w;
    return Badge(label: Text('$_unread'), child: w);
  }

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
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              destinations: [
                for (var i = 0; i < _items.length; i++)
                  NavigationRailDestination(
                    icon: _icon(i, _items[i].$1),
                    selectedIcon: Icon(_items[i].$2),
                    label: Text(_items[i].$3),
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
        onDestinationSelected: _select,
        destinations: [
          for (var i = 0; i < _items.length; i++)
            NavigationDestination(
              icon: _icon(i, _items[i].$1),
              selectedIcon: Icon(_items[i].$2),
              label: _items[i].$3,
            ),
        ],
      ),
    );
  }
}
