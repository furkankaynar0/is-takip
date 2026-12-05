import 'package:material_ui/material_ui.dart';

import '../main.dart';
import 'common.dart';

/// Ayarlar: bu cihazı kullanan kişinin adı. Yeni iş kaydında ve revizyonlarda
/// "kaydeden" olarak otomatik yazılır.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final _name = TextEditingController(text: services.settings.userName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await services.settings.setUserName(_name.text.trim());
    if (!mounted) return;
    showSnack(context, 'Kaydedildi.');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Ayarlar')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              TextField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Adın',
                  border: OutlineInputBorder(),
                ),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 8),
              Text(
                'Her kişi kendi telefonunda/bilgisayarında kendi adını yazar. '
                'Bu cihazdan kaydedilen yeni işlerde ve revizyonlarda "Kaydeden" '
                'olarak otomatik görünür. Ad yalnız bu cihazda saklanır.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check),
                label: const Text('Kaydet'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
