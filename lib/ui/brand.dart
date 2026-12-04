import 'package:material_ui/material_ui.dart';

/// Firma logosu (koyu temada açık yazılı sürümü).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.width = 220});

  final double width;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Image.asset(
      dark ? 'assets/logo/logo_full_dark.png' : 'assets/logo/logo_full.png',
      width: width,
      filterQuality: FilterQuality.medium,
    );
  }
}

/// Üst çubuktaki küçük "DMK" işareti.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.height = 30});

  final double height;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/logo/mark.png',
    height: height,
    filterQuality: FilterQuality.medium,
  );
}

/// Tema seçimi penceresi.
Future<ThemeMode?> pickThemeMode(BuildContext context, ThemeMode current) {
  const options = [
    (ThemeMode.system, 'Cihaza göre', Icons.brightness_auto_outlined),
    (ThemeMode.light, 'Açık', Icons.light_mode_outlined),
    (ThemeMode.dark, 'Koyu', Icons.dark_mode_outlined),
  ];
  return showDialog<ThemeMode>(
    context: context,
    builder: (ctx) => SimpleDialog(
      title: const Text('Tema'),
      children: [
        for (final (mode, label, icon) in options)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(ctx, mode),
            child: Row(
              children: [
                Icon(icon),
                const SizedBox(width: 12),
                Expanded(child: Text(label)),
                if (mode == current) const Icon(Icons.check),
              ],
            ),
          ),
      ],
    ),
  );
}
