import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'theme/siftor_theme.dart';
import 'widgets/siftor_splash_intro.dart';

const String _keyTheme = 'siftor_theme_v1';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(SiftorApp(initialThemeMode: await _loadThemeMode()));
}

/// The app needs the saved theme before the first frame. If it loads later, a
/// light theme starts with a dark flash.
Future<ThemeMode> _loadThemeMode() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyTheme) == 'light'
        ? ThemeMode.light
        : ThemeMode.dark;
  } catch (_) {
    // The app must start, even if it cannot read the preferences.
    return ThemeMode.dark;
  }
}

class SiftorApp extends StatefulWidget {
  const SiftorApp({
    super.key,
    required this.initialThemeMode,
    this.showSplash = true,
  });

  final ThemeMode initialThemeMode;
  final bool showSplash;

  @override
  State<SiftorApp> createState() => _SiftorAppState();
}

class _SiftorAppState extends State<SiftorApp> {
  late ThemeMode _themeMode = widget.initialThemeMode;
  late bool _showSplash = widget.showSplash;

  Future<void> _toggleTheme() async {
    final next =
        _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    setState(() => _themeMode = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _keyTheme,
      next == ThemeMode.dark ? 'dark' : 'light',
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Siftor',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: buildSiftorTheme(Brightness.light),
      darkTheme: buildSiftorTheme(Brightness.dark),
      builder: (context, child) {
        final content = Stack(
          fit: StackFit.expand,
          children: [
            child ?? const SizedBox.shrink(),
            if (_showSplash)
              SiftorSplashIntro(
                onFinished: () {
                  if (mounted) {
                    setState(() => _showSplash = false);
                  }
                },
              ),
          ],
        );
        if (!kIsWeb) return content;
        return _WebPhoneFrame(
          isDarkMode: _themeMode == ThemeMode.dark,
          child: content,
        );
      },
      home: SiftorHomeScreen(
        isDarkMode: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

class _WebPhoneFrame extends StatelessWidget {
  const _WebPhoneFrame({
    required this.isDarkMode,
    required this.child,
  });

  final bool isDarkMode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final backdrop =
        isDarkMode ? const Color(0xFF12100E) : const Color(0xFFE6E1D6);
    final frameBorder =
        isDarkMode ? const Color(0xFF38332D) : const Color(0xFFD0C9BA);

    return ColoredBox(
      color: backdrop,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: 390,
              maxHeight: 844,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                border: Border.all(color: frameBorder, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: isDarkMode ? 0.55 : 0.14,
                    ),
                    blurRadius: 42,
                    offset: const Offset(0, 18),
                    spreadRadius: -8,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(31),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
