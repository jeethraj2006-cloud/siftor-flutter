import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screens/home_screen.dart';
import 'theme/siftor_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SiftorApp());
}

class SiftorApp extends StatefulWidget {
  const SiftorApp({super.key});

  @override
  State<SiftorApp> createState() => _SiftorAppState();
}

class _SiftorAppState extends State<SiftorApp> {
  static const String _keyTheme = 'siftor_theme_v1';
  ThemeMode _themeMode = ThemeMode.dark;

  @override
  void initState() {
    super.initState();
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_keyTheme);
    if (!mounted) return;
    if (saved == 'light') {
      setState(() => _themeMode = ThemeMode.light);
    } else if (saved == 'dark') {
      setState(() => _themeMode = ThemeMode.dark);
    }
  }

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
      home: SiftorHomeScreen(
        isDarkMode: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}
