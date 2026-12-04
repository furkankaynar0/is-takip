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
            // Canlı siyah tema: saf siyah zemin, DMK turuncusu ve turkuaz vurgu.
            primary: const Color(0xFFFF7A1F),
            onPrimary: const Color(0xFF1A0A00),
            primaryContainer: const Color(0xFF3A1C08),
            onPrimaryContainer: const Color(0xFFFFD9BF),
            secondary: const Color(0xFF22D3EE),
            onSecondary: const Color(0xFF00232B),
            secondaryContainer: const Color(0xFF07303A),
            onSecondaryContainer: const Color(0xFFBDF3FF),
            tertiary: const Color(0xFFA78BFA),
            surface: Colors.black,
            onSurface: const Color(0xFFF5F5F7),
            onSurfaceVariant: const Color(0xFFA6A6B3),
            surfaceContainerLowest: Colors.black,
            surfaceContainerLow: const Color(0xFF0A0A0D),
            surfaceContainer: const Color(0xFF111116),
            surfaceContainerHigh: const Color(0xFF191920),
            surfaceContainerHighest: const Color(0xFF22222B),
            outline: const Color(0xFF5E5E6C),
            outlineVariant: const Color(0xFF2A2A34),
          );
    final orange = scheme.primary;
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: light ? const Color(0xFF6F4E37) : Colors.black,
        foregroundColor: light ? Colors.white : const Color(0xFFF5F5F7),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        // Koyu temada altta ince turuncu çizgi.
        shape: light
            ? null
            : Border(
                bottom: BorderSide(
                  color: orange.withValues(alpha: 0.7),
                  width: 1.5,
                ),
              ),
      ),
      dividerColor: scheme.outlineVariant,
      tabBarTheme: TabBarThemeData(
        labelColor: light ? Colors.white : orange,
        unselectedLabelColor: light ? Colors.white70 : const Color(0xFF8E8E9C),
        indicatorColor: light ? const Color(0xFFEAD9C6) : orange,
        dividerColor: Colors.transparent,
      ),
      cardTheme: light
          ? null
          : CardThemeData(
              color: scheme.surfaceContainer,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.outlineVariant),
              ),
            ),
      navigationBarTheme: light
          ? null
          : NavigationBarThemeData(
              backgroundColor: Colors.black,
              surfaceTintColor: Colors.transparent,
              indicatorColor: orange.withValues(alpha: 0.22),
              iconTheme: WidgetStateProperty.resolveWith(
                (st) => IconThemeData(
                  color: st.contains(WidgetState.selected)
                      ? orange
                      : const Color(0xFF8E8E9C),
                ),
              ),
              labelTextStyle: WidgetStateProperty.resolveWith(
                (st) => TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: st.contains(WidgetState.selected)
                      ? orange
                      : const Color(0xFF8E8E9C),
                ),
              ),
            ),
      navigationRailTheme: light
          ? null
          : NavigationRailThemeData(
              backgroundColor: Colors.black,
              indicatorColor: orange.withValues(alpha: 0.22),
              selectedIconTheme: IconThemeData(color: orange),
              unselectedIconTheme: const IconThemeData(
                color: Color(0xFF8E8E9C),
              ),
              selectedLabelTextStyle: TextStyle(
                color: orange,
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
              unselectedLabelTextStyle: const TextStyle(
                color: Color(0xFF8E8E9C),
                fontSize: 12,
              ),
            ),
      floatingActionButtonTheme: light
          ? null
          : FloatingActionButtonThemeData(
              backgroundColor: orange,
              foregroundColor: scheme.onPrimary,
              elevation: 6,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
      filledButtonTheme: light
          ? null
          : FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: orange,
                foregroundColor: scheme.onPrimary,
              ),
            ),
      inputDecorationTheme: light
          ? null
          : InputDecorationTheme(
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: scheme.outline),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: orange, width: 2),
              ),
              errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: scheme.error),
              ),
              focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: scheme.error, width: 2),
              ),
            ),
      dialogTheme: light
          ? null
          : DialogThemeData(
              backgroundColor: scheme.surfaceContainerHigh,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: scheme.outlineVariant),
              ),
            ),
      popupMenuTheme: light
          ? null
          : PopupMenuThemeData(
              color: scheme.surfaceContainerHigh,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: scheme.outlineVariant),
              ),
            ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: light ? null : scheme.surfaceContainerHighest,
        contentTextStyle: light ? null : TextStyle(color: scheme.onSurface),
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
