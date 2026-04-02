// ─────────────────────────────────────────
// MESSAGE STORE — in-memory data layer
// Swap out for sqflite later without
// changing any screen code.
// ─────────────────────────────────────────

class Message {
  final String id;
  final String text;
  final DateTime timestamp;
  final bool isMine;

  Message({
    required this.id,
    required this.text,
    required this.timestamp,
    required this.isMine,
  });
}

class Conversation {
  final String id;
  final String name;
  final String initials;
  List<Message> messages;

  Conversation({
    required this.id,
    required this.name,
    required this.initials,
    required this.messages,
  });

  String get lastMessageText =>
      messages.isEmpty ? 'No messages yet' : messages.last.text;

  DateTime? get lastMessageTime =>
      messages.isEmpty ? null : messages.last.timestamp;
}

// Singleton store — survives hot reload, resets on full restart.
// Replace with a persistent DB class when ready.
class MessageStore {
  static final MessageStore _instance = MessageStore._internal();
  factory MessageStore() => _instance;
  MessageStore._internal();

  final List<Conversation> conversations = [];

  void addConversation(String name) {
    final initials = name
        .trim()
        .split(' ')
        .map((w) => w.isNotEmpty ? w[0].toUpperCase() : '')
        .where((c) => c.isNotEmpty)
        .take(2)
        .join();
    conversations.insert(
      0,
      Conversation(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        name: name.trim(),
        initials: initials,
        messages: [],
      ),
    );
  }

  void deleteConversation(String id) {
    conversations.removeWhere((c) => c.id == id);
  }

  void sendMessage(String conversationId, String text, {bool isMine = true}) {
    final conv = conversations.firstWhere((c) => c.id == conversationId);
    conv.messages.add(Message(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      text: text,
      timestamp: DateTime.now(),
      isMine: isMine,
    ));
    // Bubble to top
    conversations
      ..remove(conv)
      ..insert(0, conv);
  }
}
