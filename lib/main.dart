import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import 'data/services.dart';
import 'ui/home_shell.dart';
import 'ui/login_page.dart';
import 'ui/setup_page.dart';

late final Services services;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Intl.defaultLocale = 'tr_TR';
  await initializeDateFormatting('tr_TR');
  services = await Services.init();
  runApp(const IsTakipApp());
}

class IsTakipApp extends StatelessWidget {
  const IsTakipApp({super.key});

  /// Açık tema kahve tonlarında, koyu tema siyah zemin üstünde kahve.
  static ThemeData _theme(Brightness b) {
    final light = b == Brightness.light;
    final base = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6F4E37),
      brightness: b,
      dynamicSchemeVariant: DynamicSchemeVariant.fidelity,
    );
    final scheme = light
        ? base.copyWith(
            primary: const Color(0xFF6F4E37),
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFEAD9C6),
            onPrimaryContainer: const Color(0xFF3B2A1E),
            secondary: const Color(0xFFA47551),
            secondaryContainer: const Color(0xFFF1E3D3),
            onSecondaryContainer: const Color(0xFF4A3426),
            surface: const Color(0xFFFAF6F1),
            onSurface: const Color(0xFF2B211A),
            surfaceContainerLowest: Colors.white,
            surfaceContainerLow: const Color(0xFFF6EFE7),
            surfaceContainer: const Color(0xFFF1E8DE),
            surfaceContainerHigh: const Color(0xFFECE1D5),
            surfaceContainerHighest: const Color(0xFFE6D9CB),
            outline: const Color(0xFF8C7A6B),
            outlineVariant: const Color(0xFFD8C8B8),
          )
        : base.copyWith(
            primary: const Color(0xFFC8A27C),
            onPrimary: const Color(0xFF2B1B10),
            primaryContainer: const Color(0xFF4A3426),
            onPrimaryContainer: const Color(0xFFF1E3D3),
            secondary: const Color(0xFFB08968),
            secondaryContainer: const Color(0xFF3A2A1F),
            onSecondaryContainer: const Color(0xFFEAD9C6),
            surface: Colors.black,
            onSurface: const Color(0xFFEDE6DF),
            surfaceContainerLowest: Colors.black,
            surfaceContainerLow: const Color(0xFF0E0C0B),
            surfaceContainer: const Color(0xFF151210),
            surfaceContainerHigh: const Color(0xFF1C1815),
            surfaceContainerHighest: const Color(0xFF26201C),
            outline: const Color(0xFF8C7A6B),
            outlineVariant: const Color(0xFF3A322C),
          );
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: light ? const Color(0xFF6F4E37) : Colors.black,
        foregroundColor: light ? Colors.white : const Color(0xFFEDE6DF),
        surfaceTintColor: Colors.transparent,
      ),
      dividerColor: scheme.outlineVariant,
      tabBarTheme: TabBarThemeData(
        labelColor: light ? Colors.white : scheme.primary,
        unselectedLabelColor:
            light ? Colors.white70 : const Color(0xFF9C8F84),
        indicatorColor: light ? const Color(0xFFEAD9C6) : scheme.primary,
        dividerColor: Colors.transparent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: services.settings.themeMode,
      builder: (context, mode, _) => _app(mode),
    );
  }

  Widget _app(ThemeMode mode) {
    return MaterialApp(
      title: 'DMK Takip',
      debugShowCheckedModeBanner: false,
      locale: const Locale('tr', 'TR'),
      supportedLocales: const [Locale('tr', 'TR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ],
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: mode,
      home: ListenableBuilder(
        listenable: services,
        builder: (context, _) {
          if (services.needsSetup) return const SetupPage();
          if (services.needsLogin) return const LoginPage();
          return const HomeShell();
        },
      ),
    );
  }
}
