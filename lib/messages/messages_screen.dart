import 'package:flutter/material.dart';
import '../services/appwrite_service.dart';
import 'chat_screen.dart' hide AppUser, AppMessage;

class MessagesScreen extends StatefulWidget {
  const MessagesScreen({super.key});
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  final _svc = AppwriteService();
  List<AppConversation> _conversations = [];
  bool _loading = true;
  String _searchQuery = '';
  String _currentUserId = '';
  final _searchController = TextEditingController();

  @override
  void initState() { super.initState(); _loadData(); }

  @override
  void dispose() { _searchController.dispose(); super.dispose(); }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final user = await _svc.getCurrentUser();
      if (user == null) return;
      _currentUserId = user.$id;
      final convs = await _svc.getConversations(_currentUserId);
      if (mounted) setState(() => _conversations = convs);
    } catch (e) {
      if (mounted) _showError('Error loading chats: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<AppConversation> get _filtered {
    if (_searchQuery.isEmpty) return _conversations;
    return _conversations
        .where((c) => c.otherUsername.toLowerCase().contains(_searchQuery.toLowerCase()))
        .toList();
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w300)),
      backgroundColor: Colors.red.withOpacity(0.7),
      behavior: SnackBarBehavior.floating,
    ));
  }

  void _openNewConversationSheet() {
    final controller = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) {
        String? sheetError;
        bool sheetLoading = false;
        return StatefulBuilder(builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
              left: 28, right: 28, top: 28,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 28),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('New Message', style: TextStyle(fontSize: 16,
                fontWeight: FontWeight.w300,
                color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 6),
            Text('Enter the @username of who you want to message.',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w300,
                    color: isDark ? Colors.white30 : Colors.black38)),
            const SizedBox(height: 24),
            TextField(
              controller: controller, autofocus: true,
              style: TextStyle(color: isDark ? Colors.white70 : Colors.black87,
                  fontWeight: FontWeight.w300),
              decoration: InputDecoration(
                prefixText: '@',
                prefixStyle: TextStyle(
                    color: isDark ? Colors.white54 : Colors.black54,
                    fontWeight: FontWeight.w300),
                hintText: 'username',
                hintStyle: TextStyle(color: isDark ? Colors.white24 : Colors.black26,
                    fontWeight: FontWeight.w300),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(
                    color: isDark ? Colors.white12 : Colors.black12)),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(
                    color: isDark ? Colors.white38 : Colors.black38)),
              ),
            ),
            if (sheetError != null) ...[
              const SizedBox(height: 12),
              Row(children: [
                Icon(Icons.info_outline_rounded, size: 14,
                    color: Colors.red.withOpacity(0.7)),
                const SizedBox(width: 8),
                Expanded(child: Text(sheetError!, style: TextStyle(fontSize: 12,
                    color: Colors.red.withOpacity(0.7),
                    fontWeight: FontWeight.w300))),
              ]),
            ],
            const SizedBox(height: 28),
            SizedBox(width: double.infinity, child: TextButton(
              onPressed: sheetLoading ? null : () async {
                final username = controller.text.trim();
                if (username.isEmpty) {
                  setSheet(() => sheetError = 'Please enter a username.');
                  return;
                }
                setSheet(() { sheetError = null; sheetLoading = true; });
                try {
                  final otherUser = await _svc.findUserByUsername(username);
                  if (otherUser == null) {
                    setSheet(() { sheetError = 'No user found with @$username'; sheetLoading = false; });
                    return;
                  }
                  if (otherUser.userId == _currentUserId) {
                    setSheet(() { sheetError = "You can't message yourself."; sheetLoading = false; });
                    return;
                  }
                  final conv = await _svc.getOrCreateConversation(
                    currentUserId: _currentUserId,
                    otherUserId: otherUser.userId,
                    otherUsername: otherUser.username,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    await Navigator.push(context, MaterialPageRoute(
                      builder: (_) => ChatScreen(conversation: conv, currentUserId: _currentUserId),
                    ));
                    _loadData();
                  }
                } catch (e) {
                  setSheet(() { sheetError = 'Error: $e'; sheetLoading = false; });
                }
              },
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                backgroundColor: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              ),
              child: sheetLoading
                  ? SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 1.5,
                          color: isDark ? Colors.white38 : Colors.black38))
                  : Text('OPEN CHAT', style: TextStyle(fontSize: 11, letterSpacing: 3,
                      fontWeight: FontWeight.w400,
                      color: isDark ? Colors.white70 : Colors.black54)),
            )),
          ]),
        ));
      },
    );
  }

  void _openChat(AppConversation conv) async {
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => ChatScreen(conversation: conv, currentUserId: _currentUserId),
    ));
    _loadData();
  }

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'now';
    if (diff.inHours < 1) return '${diff.inMinutes}m';
    if (diff.inDays < 1) return '${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}';
    if (diff.inDays < 7) return ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'][dt.weekday-1];
    return '${dt.day}/${dt.month}';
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
        title: Text('MESSAGES', style: TextStyle(fontSize: 11, letterSpacing: 4,
            fontWeight: FontWeight.w300, color: isDark ? Colors.white54 : Colors.black45)),
        actions: [
          IconButton(
            icon: Icon(Icons.edit_outlined, size: 20,
                color: isDark ? Colors.white38 : Colors.black38),
            onPressed: _openNewConversationSheet,
          ),
          IconButton(
            icon: Icon(Icons.refresh_rounded, size: 20,
                color: isDark ? Colors.white38 : Colors.black38),
            onPressed: _loadData,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Container(
            height: 40,
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.04),
              borderRadius: BorderRadius.circular(10),
            ),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _searchQuery = v),
              style: TextStyle(fontSize: 14,
                  color: isDark ? Colors.white70 : Colors.black87,
                  fontWeight: FontWeight.w300),
              decoration: InputDecoration(
                hintText: 'Search',
                hintStyle: TextStyle(color: isDark ? Colors.white24 : Colors.black26,
                    fontSize: 14, fontWeight: FontWeight.w300),
                prefixIcon: Icon(Icons.search, size: 18,
                    color: isDark ? Colors.white24 : Colors.black26),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
        ),
        Expanded(
          child: _loading
            ? Center(child: CircularProgressIndicator(strokeWidth: 1.5,
                color: isDark ? Colors.white24 : Colors.black26))
            : _filtered.isEmpty
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.chat_bubble_outline_rounded, size: 36,
                      color: isDark ? Colors.white12 : Colors.black12),
                  const SizedBox(height: 16),
                  Text(
                    _searchQuery.isEmpty
                        ? 'No conversations yet\nTap the pencil to start one'
                        : 'No results',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w200,
                        height: 1.6, color: isDark ? Colors.white24 : Colors.black26),
                  ),
                ]))
              : RefreshIndicator(
                  onRefresh: _loadData,
                  color: isDark ? Colors.white38 : Colors.black38,
                  child: ListView.separated(
                    itemCount: _filtered.length,
                    separatorBuilder: (_, __) => Divider(height: 1,
                        color: isDark ? Colors.white.withOpacity(0.04) : Colors.black.withOpacity(0.04),
                        indent: 76),
                    itemBuilder: (context, index) {
                      final conv = _filtered[index];
                      return InkWell(
                        onTap: () => _openChat(conv),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          child: Row(children: [
                            Container(
                              width: 44, height: 44,
                              decoration: BoxDecoration(shape: BoxShape.circle,
                                  color: isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05)),
                              child: Center(child: Text(conv.initials,
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w400,
                                      color: isDark ? Colors.white38 : Colors.black38))),
                            ),
                            const SizedBox(width: 14),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                                Text('@${conv.otherUsername}', style: TextStyle(fontSize: 14,
                                    fontWeight: FontWeight.w300,
                                    color: isDark ? Colors.white : Colors.black87)),
                                Text(_formatTime(conv.lastMessageTime), style: TextStyle(fontSize: 11,
                                    fontWeight: FontWeight.w300,
                                    color: isDark ? Colors.white24 : Colors.black26)),
                              ]),
                              const SizedBox(height: 4),
                              Text(
                                conv.lastMessage.isEmpty ? 'No messages yet' : conv.lastMessage,
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w300,
                                    color: isDark ? Colors.white30 : Colors.black38),
                              ),
                            ])),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ]),
    );
  }
}
