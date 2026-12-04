import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/repo.dart';
import '../main.dart';
import 'common.dart';
import 'format.dart';
import 'setup_page.dart';

/// Bulut olmadan çalışırken ekip özellikleri kullanılamaz.
class _NeedsCloud extends StatelessWidget {
  const _NeedsCloud();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, size: 48),
          const SizedBox(height: 12),
          const Text(
            'Üyeler ve mesajlaşma için bulut bağlantısı ve giriş gerekli.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const SetupPage(fromSettings: true),
              ),
            ),
            child: const Text('Buluta bağlan'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------- Mesajlar

class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key});

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage> {
  List<Message> _messages = [];
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    services.db.addListener(_load);
    services.addListener(_rebuild);
    _load();
  }

  @override
  void dispose() {
    services.db.removeListener(_load);
    services.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() => setState(() {});

  Future<void> _load() async {
    final list = await services.repo.messages();
    if (!mounted) return;
    final grew = list.length != _messages.length;
    setState(() => _messages = list);
    if (grew) _toBottom();
    if (list.isNotEmpty) await services.settings.setLastRead(list.last.sentAt);
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    }
  });

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    final m = Message.create(text, services.userId ?? '', services.authorName);
    await services.db.save(m.rec);
  }

  Future<void> _delete(Message m) async {
    if (!await confirm(
      context,
      'Mesaj silinsin mi?',
      'Mesaj herkesten kalkar, 30 gün çöp kutusunda bekler.',
      yes: 'Sil',
    )) {
      return;
    }
    await services.db.delete(m.rec);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final myId = services.userId;
    final timeFmt = DateFormat('HH:mm');
    final cloud = services.session != null;
    return Scaffold(
      appBar: pageAppBar(context, 'Mesajlar'),
      body: !cloud
          ? const _NeedsCloud()
          : Column(
              children: [
                Expanded(
                  child: _messages.isEmpty
                      ? const Center(
                          child: Text('Henüz mesaj yok. İlk mesajı sen yaz.'),
                        )
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.all(12),
                          itemCount: _messages.length,
                          itemBuilder: (_, i) {
                            final m = _messages[i];
                            final mine = m.authorId == myId;
                            final newDay =
                                i == 0 ||
                                !DateUtils.isSameDay(
                                  _messages[i - 1].sentAt,
                                  m.sentAt,
                                );
                            final showName =
                                !mine &&
                                (i == 0 ||
                                    newDay ||
                                    _messages[i - 1].authorId != m.authorId);
                            return Column(
                              children: [
                                if (newDay)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: Text(
                                      fmtDate(m.sentAt),
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ),
                                Align(
                                  alignment: mine
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: GestureDetector(
                                    onLongPress: mine ? () => _delete(m) : null,
                                    onSecondaryTap: mine
                                        ? () => _delete(m)
                                        : null,
                                    child: Container(
                                      constraints: const BoxConstraints(
                                        maxWidth: 480,
                                      ),
                                      margin: const EdgeInsets.symmetric(
                                        vertical: 2,
                                      ),
                                      padding: const EdgeInsets.fromLTRB(
                                        12,
                                        8,
                                        12,
                                        6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: mine
                                            ? cs.primaryContainer
                                            : cs.surfaceContainerHighest,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (showName)
                                            Text(
                                              m.authorName,
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                                color: cs.primary,
                                              ),
                                            ),
                                          Text(m.text),
                                          const SizedBox(height: 2),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                timeFmt.format(m.sentAt),
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall,
                                              ),
                                              if (mine && m.dirty) ...[
                                                const SizedBox(width: 4),
                                                const Icon(
                                                  Icons.schedule,
                                                  size: 12,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                ),
                const Divider(height: 1),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _input,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: const InputDecoration(
                              hintText: 'Mesaj yaz',
                              border: OutlineInputBorder(),
                              isDense: true,
                            ),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          tooltip: 'Gönder',
                          onPressed: _send,
                          icon: const Icon(Icons.send),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------- Üyeler

class MembersPage extends StatefulWidget {
  const MembersPage({super.key});

  @override
  State<MembersPage> createState() => _MembersPageState();
}

class _MembersPageState extends State<MembersPage> {
  List<Member> _members = [];

  @override
  void initState() {
    super.initState();
    services.db.addListener(_load);
    services.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    services.db.removeListener(_load);
    services.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final list = await services.repo.members();
    if (mounted) setState(() => _members = list);
  }

  Future<void> _editMe() async {
    final me = services.me;
    if (me == null) return;
    final m = me.copy();
    final name = TextEditingController(text: m.name);
    final role = TextEditingController(text: m.role);
    final phone = TextEditingController(text: m.phone);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bilgilerim'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(
                  labelText: 'Ad soyad',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: role,
                decoration: const InputDecoration(
                  labelText: 'Görev (ör. Usta, Muhasebe)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Telefon',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    m
      ..name = name.text.trim().isEmpty ? m.name : name.text.trim()
      ..role = role.text.trim()
      ..phone = phone.text.trim();
    await services.saveMe(m);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final cloud = services.session != null;
    return Scaffold(
      appBar: pageAppBar(context, 'Üyeler'),
      body: !cloud
          ? const _NeedsCloud()
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  color: cs.secondaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      'Yeni üye eklemek için Supabase panelinde Authentication → '
                      'Users → Add user ile hesap aç (rehber, 2. bölüm). Kişi '
                      'uygulamaya ilk girişinde bu listede görünür.',
                      style: TextStyle(color: cs.onSecondaryContainer),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                for (final m in _members)
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: cs.primaryContainer,
                        child: Text(
                          m.name.isEmpty ? '?' : m.name[0].toUpperCase(),
                          style: TextStyle(
                            color: cs.onPrimaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Flexible(child: Text(m.name)),
                          if (m.id == services.userId) ...[
                            const SizedBox(width: 8),
                            const NoBadge('Sen'),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        [
                          if (m.role.isNotEmpty) m.role,
                          m.email,
                          if (m.phone.isNotEmpty) m.phone,
                          if (m.lastSeen != null)
                            'Son giriş ${fmtDate(m.lastSeen)}',
                        ].join(' · '),
                      ),
                      trailing: m.id == services.userId
                          ? IconButton(
                              tooltip: 'Bilgilerimi düzenle',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: _editMe,
                            )
                          : null,
                    ),
                  ),
              ],
            ),
    );
  }
}
