import 'package:flutter/material.dart';
import 'voip_call_screen.dart';
import '../services/call_store.dart';
import '../services/appwrite_service.dart'; // Make sure this path is correct

// ─────────────────────────────────────────
// CALL SCREEN — Appwrite Integrated Network
// ─────────────────────────────────────────
class CallScreen extends StatefulWidget {
  const CallScreen({super.key});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<AppUser> _vaultContacts = [];
  bool _isLoadingContacts = true;
  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadNetwork(); // Fetch the users when the screen opens
  }

  Future<void> _loadNetwork() async {
    // 1. Get who is currently logged in (so we don't show ourselves in the list)
    final currentUser = await AppwriteService().getCurrentUser();
    _currentUserId = currentUser?.$id;

    // 2. Fetch the network from Appwrite
    final contacts = await AppwriteService().getVaultContacts();

    if (mounted) {
      setState(() {
        // Filter out ourselves
        _vaultContacts = contacts.where((c) => c.userId != _currentUserId).toList();
        _isLoadingContacts = false;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _initiatePrivateCall(String name, String userId) async {
    if (_currentUserId == null) return;
    
    // Get our own name to show the receiver
    final currentUser = await AppwriteService().getCurrentUser();
    final myName = currentUser?.name ?? 'Unknown';

    // Push the doorbell!
    final callDocId = await AppwriteService().initiateCall(
      callerId: _currentUserId!,
      callerName: myName,
      receiverId: userId,
    );

    if (callDocId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Network error. Could not connect.')));
      return;
    }

    if (!mounted) return;
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => VoipCallScreen(
          contactName: name,
          contactId: userId, 
          callDocId: callDocId, // Pass the new Appwrite Call ID
        ),
        transitionsBuilder: (_, anim, __, child) => FadeTransition(opacity: anim, child: child),
      ),
    ).then((_) => setState(() {})); 
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              size: 18, color: isDark ? Colors.white54 : Colors.black45),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('SECURE CALLS',
            style: TextStyle(
                fontSize: 11,
                letterSpacing: 4,
                fontWeight: FontWeight.w300,
                color: isDark ? Colors.white54 : Colors.black45)),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: isDark ? Colors.white54 : Colors.black54,
          labelColor: isDark ? Colors.white : Colors.black87,
          unselectedLabelColor: isDark ? Colors.white30 : Colors.black38,
          labelStyle: const TextStyle(fontSize: 12, letterSpacing: 1.5, fontWeight: FontWeight.w400),
          tabs: const [Tab(text: 'RECENTS'), Tab(text: 'NETWORK')],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildRecentLogs(isDark),
          _buildVaultContacts(isDark),
        ],
      ),
    );
  }

  Widget _buildRecentLogs(bool isDark) {
    final logs = CallStore().logs;

    if (logs.isEmpty) {
      return Center(
        child: Text('No recent calls',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w200,
                color: isDark ? Colors.white24 : Colors.black26)),
      );
    }

    return ListView.separated(
      itemCount: logs.length,
      separatorBuilder: (_, __) => Divider(
          height: 1, color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.04),
          indent: 70),
      itemBuilder: (context, index) {
        final log = logs[index];
        final isOutgoing = log.type == 'outgoing';

        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
          leading: Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05),
            ),
            child: Icon(
              isOutgoing ? Icons.call_made_rounded : (log.missed ? Icons.call_missed_rounded : Icons.call_received_rounded),
              size: 18,
              color: log.missed ? Colors.redAccent : (isDark ? Colors.white54 : Colors.black54),
            ),
          ),
          title: Text(log.name,
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w300,
                  color: log.missed ? Colors.redAccent : (isDark ? Colors.white : Colors.black87))),
          subtitle: Text('${log.timestamp.hour.toString().padLeft(2, '0')}:${log.timestamp.minute.toString().padLeft(2, '0')}',
              style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w300,
                  color: isDark ? Colors.white38 : Colors.black38)),
          trailing: IconButton(
            icon: Icon(Icons.call_outlined, size: 20, color: isDark ? Colors.white38 : Colors.black38),
            onPressed: () => _initiatePrivateCall(log.name, log.phoneNumber ?? 'unknown'),
          ),
        );
      },
    );
  }

  Widget _buildVaultContacts(bool isDark) {
    if (_isLoadingContacts) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    if (_vaultContacts.isEmpty) {
      return Center(
        child: Text('No other users found.',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w200,
                color: isDark ? Colors.white24 : Colors.black26)),
      );
    }

    return ListView.builder(
      itemCount: _vaultContacts.length,
      itemBuilder: (context, index) {
        final contact = _vaultContacts[index];
        // Now using your AppUser properties!
        final name = contact.displayName;
        final id = contact.userId;
        final initials = contact.initials;

        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
          leading: Container(
            width: 44, height: 44,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05),
            ),
            child: Center(
              child: Text(initials,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w400,
                      color: isDark ? Colors.white54 : Colors.black54)),
            ),
          ),
          title: Text(name,
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w300,
                  color: isDark ? Colors.white : Colors.black87)),
          subtitle: Text('ID: $id',
              style: TextStyle(
                  fontSize: 10, letterSpacing: 0.5, fontWeight: FontWeight.w300,
                  color: isDark ? Colors.white24 : Colors.black26)),
          onTap: () => _initiatePrivateCall(name, id),
        );
      },
    );
  }
}