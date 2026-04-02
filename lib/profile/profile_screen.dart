import 'package:flutter/material.dart';
import '../services/appwrite_service.dart';

class ProfileScreen extends StatefulWidget {
  final VoidCallback onLogout;
  const ProfileScreen({super.key, required this.onLogout});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _svc = AppwriteService();
  AppUser? _user;
  bool _loading = true;

  @override
  void initState() { super.initState(); _loadUser(); }

  Future<void> _loadUser() async {
    final authUser = await _svc.getCurrentUser();
    if (authUser == null) return;
    final user = await _svc.getUserById(authUser.$id);
    if (mounted) setState(() { _user = user; _loading = false; });
  }

  void _confirmLogout() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Sign out?', style: TextStyle(fontSize: 18,
                fontWeight: FontWeight.w300,
                color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 8),
            Text('You will need your PIN and password to sign back in.',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w300,
                    color: isDark ? Colors.white38 : Colors.black38)),
            const SizedBox(height: 32),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => Navigator.pop(ctx),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.04),
                  ),
                  child: Center(child: Text('CANCEL', style: TextStyle(fontSize: 11,
                      letterSpacing: 2, fontWeight: FontWeight.w400,
                      color: isDark ? Colors.white38 : Colors.black38))),
                ),
              )),
              const SizedBox(width: 12),
              Expanded(child: GestureDetector(
                onTap: () async {
                  // Close the sheet first
                  Navigator.pop(ctx);
                  // Sign out
                  await _svc.logout();
                  // Pop back to dashboard, then trigger lock
                  if (mounted) {
                    // Pop ALL screens back to root
                    Navigator.of(context).popUntil((route) => route.isFirst);
                    // Then trigger the lock callback which resets auth state
                    widget.onLogout();
                  }
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    color: Colors.red.withOpacity(0.12),
                    border: Border.all(color: Colors.red.withOpacity(0.2), width: 0.8),
                  ),
                  child: Center(child: Text('SIGN OUT', style: TextStyle(fontSize: 11,
                      letterSpacing: 2, fontWeight: FontWeight.w400,
                      color: Colors.red.withOpacity(0.8)))),
                ),
              )),
            ]),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, size: 18,
              color: isDark ? Colors.white54 : Colors.black45),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('PROFILE', style: TextStyle(fontSize: 11, letterSpacing: 4,
            fontWeight: FontWeight.w300,
            color: isDark ? Colors.white54 : Colors.black45)),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(strokeWidth: 1.5,
              color: isDark ? Colors.white24 : Colors.black26))
          : Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 32),
                Center(child: Column(children: [
                  Container(
                    width: 80, height: 80,
                    decoration: BoxDecoration(shape: BoxShape.circle,
                        color: isDark ? Colors.white.withOpacity(0.07) : Colors.black.withOpacity(0.05)),
                    child: Center(child: Text(_user?.initials ?? '?',
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w300,
                            color: isDark ? Colors.white54 : Colors.black45))),
                  ),
                  const SizedBox(height: 16),
                  Text('@${_user?.username ?? ''}',
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w300,
                          color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 4),
                  Text('Private Space member', style: TextStyle(fontSize: 12,
                      fontWeight: FontWeight.w300,
                      color: isDark ? Colors.white30 : Colors.black38)),
                ])),
                const SizedBox(height: 48),
                Container(height: 1,
                    color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
                const SizedBox(height: 28),
                _InfoRow(label: 'Username', value: '@${_user?.username ?? ''}', isDark: isDark),
                const SizedBox(height: 20),
                _InfoRow(label: 'Account type', value: 'Private', isDark: isDark),
                const Spacer(),
                GestureDetector(
                  onTap: _confirmLogout,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: Colors.red.withOpacity(0.08),
                      border: Border.all(color: Colors.red.withOpacity(0.15), width: 0.8),
                    ),
                    child: Center(child: Text('SIGN OUT', style: TextStyle(fontSize: 11,
                        letterSpacing: 3, fontWeight: FontWeight.w400,
                        color: Colors.red.withOpacity(0.75)))),
                  ),
                ),
                const SizedBox(height: 32),
              ]),
            ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label, value; final bool isDark;
  const _InfoRow({required this.label, required this.value, required this.isDark});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w300,
          color: isDark ? Colors.white38 : Colors.black38)),
      Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w300,
          color: isDark ? Colors.white70 : Colors.black87)),
    ],
  );
}
