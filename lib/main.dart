import 'package:flutter/material.dart';
import 'lock_screen.dart';
import 'dashboard_screen.dart';
import 'auth/auth_screen.dart';
import 'services/appwrite_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  AppwriteService().init(); // ← boot Appwrite once
  runApp(const PrivateVaultApp());
}

class PrivateVaultApp extends StatefulWidget {
  const PrivateVaultApp({super.key});

  @override
  State<PrivateVaultApp> createState() => _PrivateVaultAppState();
}

class _PrivateVaultAppState extends State<PrivateVaultApp> {
  ThemeMode _themeMode = ThemeMode.dark;

  void toggleTheme() {
    setState(() {
      _themeMode = _themeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true, brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF5F5F2),
        primaryColor: const Color(0xFFD2B48C), cardColor: Colors.white,
        textTheme: const TextTheme(bodyMedium: TextStyle(color: Color(0xFF4A4A4A), fontWeight: FontWeight.w300)),
      ),
      darkTheme: ThemeData(
        useMaterial3: true, brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0E0E0E),
        primaryColor: const Color(0xFFE5E5E0), cardColor: const Color(0xFF1A1A1A),
        textTheme: const TextTheme(bodyMedium: TextStyle(color: Color(0xFFE5E5E0), fontWeight: FontWeight.w300)),
      ),
      home: MainNavigationHandler(toggleTheme: toggleTheme),
    );
  }
}

// ─────────────────────────────────────────
// ROOT NAVIGATION
// Flow: PIN lock → Auth (if not logged in) → Dashboard
// ─────────────────────────────────────────
class MainNavigationHandler extends StatefulWidget {
  final VoidCallback toggleTheme;
  const MainNavigationHandler({super.key, required this.toggleTheme});

  @override
  State<MainNavigationHandler> createState() => _MainNavigationHandlerState();
}

class _MainNavigationHandlerState extends State<MainNavigationHandler> {
  bool _isLocked = true;
  bool _isAuthenticated = false;
  bool _checkingAuth = false;

  void _onPinUnlocked() async {
    setState(() => _checkingAuth = true);
    final user = await AppwriteService().getCurrentUser();
    setState(() {
      _isLocked = false;
      _isAuthenticated = user != null;
      _checkingAuth = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isLocked) {
      return LockScreen(
        key: const ValueKey('lock'),
        onUnlocked: _onPinUnlocked,
      );
    }

    if (_checkingAuth) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return Scaffold(
        body: Center(child: CircularProgressIndicator(
          strokeWidth: 1.5, color: isDark ? Colors.white24 : Colors.black26)),
      );
    }

    if (!_isAuthenticated) {
      return AuthScreen(
        key: const ValueKey('auth'),
        onAuthenticated: () => setState(() => _isAuthenticated = true),
      );
    }

    return DashboardScreen(
      key: const ValueKey('dash'),
      toggleTheme: widget.toggleTheme,
      onLock: () => setState(() {
        _isLocked = true;
        _isAuthenticated = false;
      }),
    );
  }
}
