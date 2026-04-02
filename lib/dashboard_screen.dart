import 'package:flutter/material.dart';
import 'messages/messages_screen.dart';
import 'gallery/gallery_screen.dart';
import 'video_call/video_call_screen.dart';
import 'call/call_screen.dart';
import 'call/incoming_call_screen.dart';
import 'profile/profile_screen.dart';
import '../services/appwrite_service.dart';
import 'package:appwrite/appwrite.dart';

class DashboardScreen extends StatefulWidget {
  final VoidCallback toggleTheme;
  final VoidCallback onLock;

  const DashboardScreen({super.key, required this.toggleTheme, required this.onLock});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  RealtimeSubscription? _callSubscription;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _initCallListener();
  }

  void _initCallListener() async {
    final user = await AppwriteService().getCurrentUser();
    if (user == null) return;
    _currentUserId = user.$id;

    // Listen to the doorbell!
    _callSubscription = AppwriteService().subscribeToIncomingCalls();
    _callSubscription!.stream.listen((message) {
      if (message.events.any((e) => e.contains('.create'))) {
        final payload = message.payload;
        
        // If the call is for me, and it's ringing...
        if (payload['receiverId'] == _currentUserId && payload['status'] == 'ringing') {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => IncomingCallScreen(
                callDocId: payload['\$id'],
                callerName: payload['callerName'],
                channelId: payload['channelId'],
              ),
            ),
          );
        }
      }
    });
  }

  @override
  void dispose() {
    _callSubscription?.close();
    super.dispose();
  }

  PageRoute _fadeRoute(Widget page) => PageRouteBuilder(
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
  );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'Good morning.' : hour < 17 ? 'Good afternoon.' : 'Good evening.';

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent, elevation: 0, scrolledUnderElevation: 0,
        actions: [
          IconButton(
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 20, color: isDark ? Colors.white38 : Colors.black38),
            onPressed: widget.toggleTheme,
          ),
          IconButton(
            icon: Icon(Icons.lock_outline_rounded, size: 20, color: isDark ? Colors.white38 : Colors.black38),
            onPressed: widget.onLock,
          ),
          IconButton(
            icon: Icon(Icons.person_outline_rounded, size: 20, color: isDark ? Colors.white38 : Colors.black38),
            onPressed: () => Navigator.push(context, _fadeRoute(ProfileScreen(onLogout: widget.onLock))),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 4),
          Text(greeting, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w300, letterSpacing: 0.3, color: isDark ? Colors.white38 : Colors.black38)),
          const SizedBox(height: 6),
          Text('Private Space', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w200, letterSpacing: 0.5, color: isDark ? Colors.white : Colors.black87)),
          const SizedBox(height: 10),
          Container(width: 32, height: 1, color: isDark ? Colors.white12 : Colors.black12),
          const SizedBox(height: 36),
          Expanded(
            child: GridView.count(
              crossAxisCount: 2, crossAxisSpacing: 16, mainAxisSpacing: 16, childAspectRatio: 0.95,
              children: [
                VaultCard(label: 'MESSAGES', icon: Icons.chat_bubble_outline_rounded, subtitle: 'Encrypted chats', onTap: () => Navigator.push(context, _fadeRoute(const MessagesScreen()))),
                VaultCard(label: 'GALLERY', icon: Icons.photo_library_outlined, subtitle: 'Private photos', onTap: () => Navigator.push(context, _fadeRoute(const GalleryScreen()))),
                VaultCard(label: 'VIDEO CALL', icon: Icons.videocam_outlined, subtitle: 'Secure video', onTap: () => Navigator.push(context, _fadeRoute(const VideoCallScreen()))),
                VaultCard(label: 'CALL', icon: Icons.call_outlined, subtitle: 'Private calls', onTap: () => Navigator.push(context, _fadeRoute(const CallScreen()))),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class VaultCard extends StatelessWidget {
  final String label;
  final IconData icon;
  final String subtitle;
  final VoidCallback onTap;

  const VaultCard({super.key, required this.label, required this.icon, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? const Color(0xFF1A1A1A) : Colors.white;
    final borderColor = isDark ? Colors.white10 : Colors.black.withOpacity(0.05);

    return Material(
      color: cardColor, borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap, borderRadius: BorderRadius.circular(4), splashColor: Colors.grey.withOpacity(0.06),
        child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: borderColor, width: 0.8)),
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, size: 26, color: isDark ? Colors.white54 : Colors.black45),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 9.5, letterSpacing: 3.5, fontWeight: FontWeight.w500, color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 5),
                  Text(subtitle, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w300, color: isDark ? Colors.white30 : Colors.black38)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}