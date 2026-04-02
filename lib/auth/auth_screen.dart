import 'package:flutter/material.dart';
import '../services/appwrite_service.dart';

// ─────────────────────────────────────────
// AUTH SCREEN — Sign up / Log in
// Users only ever see their @username.
// Email is handled internally.
// ─────────────────────────────────────────
class AuthScreen extends StatefulWidget {
  final VoidCallback onAuthenticated;
  const AuthScreen({super.key, required this.onAuthenticated});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isLogin = false; // false = sign up, true = log in
  bool _loading = false;
  String? _error;

  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _usernameController.text.trim();
    final password = _passwordController.text.trim();

    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = 'Please fill in all fields.');
      return;
    }
    if (password.length < 8) {
      setState(() => _error = 'Password must be at least 8 characters.');
      return;
    }
    // Username validation: only letters, numbers, underscores
    final validUsername = RegExp(r'^[a-zA-Z0-9_]+$');
    if (!validUsername.hasMatch(username.replaceAll('@', ''))) {
      setState(() => _error = 'Username can only contain letters, numbers, and underscores.');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      if (_isLogin) {
        await AppwriteService().login(
          username: username,
          password: password,
        );
      } else {
        await AppwriteService().register(
          username: username,
          password: password,
        );
      }
      widget.onAuthenticated();
    } catch (e) {
      setState(() {
        _error = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white70 : Colors.black87;
    final hintColor = isDark ? Colors.white24 : Colors.black26;
    final borderColor = isDark ? Colors.white12 : Colors.black12;
    final bg = isDark ? const Color(0xFF0E0E0E) : const Color(0xFFF5F5F2);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 80),

              // Title
              Text(
                _isLogin ? 'Welcome\nback.' : 'Create your\nprivate space.',
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w200,
                  height: 1.3,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _isLogin
                    ? 'Sign in with your @username.'
                    : 'Pick a unique @username to get started.',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w300,
                  color: hintColor,
                ),
              ),

              const SizedBox(height: 56),

              // Username field
              _InputField(
                controller: _usernameController,
                label: '@username',
                isDark: isDark,
                textColor: textColor,
                hintColor: hintColor,
                borderColor: borderColor,
                prefix: Text('@',
                    style: TextStyle(
                        color: hintColor, fontWeight: FontWeight.w300)),
                keyboardType: TextInputType.text,
              ),
              const SizedBox(height: 28),

              // Password field
              _InputField(
                controller: _passwordController,
                label: 'Password',
                isDark: isDark,
                textColor: textColor,
                hintColor: hintColor,
                borderColor: borderColor,
                obscureText: _obscurePassword,
                suffix: GestureDetector(
                  onTap: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  child: Icon(
                    _obscurePassword
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 18,
                    color: hintColor,
                  ),
                ),
              ),

              // Error message
              if (_error != null) ...[
                const SizedBox(height: 20),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(
                        color: Colors.red.withOpacity(0.2), width: 0.8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded,
                          size: 15, color: Colors.red.withOpacity(0.7)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(_error!,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w300,
                                color: Colors.red.withOpacity(0.8))),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 40),

              // Submit button
              SizedBox(
                width: double.infinity,
                child: Material(
                  color: isDark
                      ? Colors.white.withOpacity(0.08)
                      : Colors.black.withOpacity(0.06),
                  borderRadius: BorderRadius.circular(4),
                  child: InkWell(
                    onTap: _loading ? null : _submit,
                    borderRadius: BorderRadius.circular(4),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      alignment: Alignment.center,
                      child: _loading
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                                color: isDark
                                    ? Colors.white38
                                    : Colors.black38,
                              ),
                            )
                          : Text(
                              _isLogin ? 'SIGN IN' : 'CREATE ACCOUNT',
                              style: TextStyle(
                                fontSize: 11,
                                letterSpacing: 3,
                                fontWeight: FontWeight.w400,
                                color: isDark
                                    ? Colors.white70
                                    : Colors.black54,
                              ),
                            ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Switch mode
              Center(
                child: GestureDetector(
                  onTap: () => setState(() {
                    _isLogin = !_isLogin;
                    _error = null;
                  }),
                  child: Text(
                    _isLogin
                        ? "Don't have an account?  Create one"
                        : 'Already have an account?  Sign in',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w300,
                      color: hintColor,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────
// REUSABLE INPUT FIELD
// ─────────────────────────────────────────
class _InputField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final bool isDark;
  final Color textColor;
  final Color hintColor;
  final Color borderColor;
  final bool obscureText;
  final Widget? prefix;
  final Widget? suffix;
  final TextInputType keyboardType;

  const _InputField({
    required this.controller,
    required this.label,
    required this.isDark,
    required this.textColor,
    required this.hintColor,
    required this.borderColor,
    this.obscureText = false,
    this.prefix,
    this.suffix,
    this.keyboardType = TextInputType.text,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 10,
                letterSpacing: 2,
                fontWeight: FontWeight.w400,
                color: hintColor)),
        const SizedBox(height: 10),
        Row(
          children: [
            if (prefix != null) ...[prefix!, const SizedBox(width: 6)],
            Expanded(
              child: TextField(
                controller: controller,
                obscureText: obscureText,
                keyboardType: keyboardType,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w300,
                    color: textColor),
                decoration: InputDecoration(
                  hintText: label,
                  hintStyle: TextStyle(
                      color: hintColor, fontWeight: FontWeight.w200),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                  suffixIcon: suffix != null
                      ? Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: suffix)
                      : null,
                  suffixIconConstraints:
                      const BoxConstraints(minWidth: 28, minHeight: 28),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Divider(height: 1, color: borderColor),
      ],
    );
  }
}
