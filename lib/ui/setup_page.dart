import 'package:material_ui/material_ui.dart';

import '../main.dart';
import 'brand.dart';

/// İlk açılış: bulut bilgilerini gir ya da yalnız bu cihazda kullan.
/// Ayarlar ekranından da açılır.
class SetupPage extends StatefulWidget {
  const SetupPage({super.key, this.fromSettings = false});

  final bool fromSettings;

  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  final _url = TextEditingController(text: services.settings.supabaseUrl);
  final _key = TextEditingController(text: services.settings.supabaseKey);
  bool _busy = false;
  String? _error;

  Future<void> _connect() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await services.connectCloud(_url.text, _key.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err == null && widget.fromSettings) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bulut bağlantısı')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Center(child: BrandLogo(width: 200)),
                const SizedBox(height: 12),
                Text(
                  'Telefon ve bilgisayarın aynı işleri görmesi için Supabase '
                  'bilgilerini gir. Bu bilgiler kurulum rehberinin 1. '
                  'bölümünde nasıl bulunacağı anlatılıyor.',
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 20),
                TextField(
                  controller: _url,
                  decoration: const InputDecoration(
                    labelText: 'Project URL',
                    hintText: 'https://xxxxxxxx.supabase.co',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _key,
                  decoration: const InputDecoration(
                    labelText: 'Publishable key',
                    hintText: 'sb_publishable_...',
                    border: OutlineInputBorder(),
                  ),
                  autocorrect: false,
                  maxLines: 2,
                  minLines: 1,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _busy ? null : _connect,
                  icon: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.link),
                  label: const Text('Bağlan'),
                ),
                if (!widget.fromSettings) ...[
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _busy ? null : services.chooseLocalOnly,
                    child: const Text(
                      'Şimdilik bulut olmadan, yalnız bu cihazda kullan',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
