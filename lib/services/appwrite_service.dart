import 'dart:io';
import 'package:appwrite/appwrite.dart';
import 'package:appwrite/models.dart' as models;
import '../config/appwrite_config.dart';

class AppwriteService {
  static final AppwriteService _instance = AppwriteService._internal();
  factory AppwriteService() => _instance;
  AppwriteService._internal();

  late final Client client;
  late final Account account;
  late final Databases databases;
  late final Realtime realtime;
  late final Storage storage;

  // Expose bucket ID for gallery save
  String get kBucketId => kMediaBucketId;

  void init() {
    client = Client()
      ..setEndpoint(kAppwriteEndpoint)
      ..setProject(kProjectId)
      ..setSelfSigned(status: false);
    account   = Account(client);
    databases = Databases(client);
    realtime  = Realtime(client);
    storage   = Storage(client);
  }

  // ── AUTH ──────────────────────────────────────────────────────────────────

  Future<models.User> register({
    required String username,
    required String password,
  }) async {
    final clean = username.toLowerCase().replaceAll('@', '').trim();
    final existing = await databases.listDocuments(
      databaseId: kDatabaseId,
      collectionId: kUsersCollectionId,
      queries: [Query.equal('username', clean)],
    );
    if (existing.documents.isNotEmpty) {
      throw Exception('Username @$clean is already taken.');
    }
    final internalEmail = '$clean@ps.internal';
    final user = await account.create(
      userId: ID.unique(), email: internalEmail, password: password, name: clean,
    );
    await databases.createDocument(
      databaseId: kDatabaseId,
      collectionId: kUsersCollectionId,
      documentId: user.$id,
      data: {'username': clean, 'displayName': clean, 'userId': user.$id},
    );
    await account.createEmailPasswordSession(email: internalEmail, password: password);
    return user;
  }

  Future<void> login({required String username, required String password}) async {
    final clean = username.toLowerCase().replaceAll('@', '').trim();
    await account.createEmailPasswordSession(
      email: '$clean@ps.internal', password: password,
    );
  }

  Future<models.User?> getCurrentUser() async {
    try { return await account.get(); } catch (_) { return null; }
  }

  Future<void> logout() async {
    try { await account.deleteSession(sessionId: 'current'); } catch (_) {}
  }

  // ── USERS ────────────────────────────────────────────────────────────────

  Future<AppUser?> findUserByUsername(String username) async {
    final clean = username.toLowerCase().replaceAll('@', '').trim();
    final result = await databases.listDocuments(
      databaseId: kDatabaseId,
      collectionId: kUsersCollectionId,
      queries: [Query.equal('username', clean)],
    );
    if (result.documents.isEmpty) return null;
    return AppUser.fromDoc(result.documents.first.data);
  }

  Future<AppUser?> getUserById(String userId) async {
    try {
      final doc = await databases.getDocument(
        databaseId: kDatabaseId, collectionId: kUsersCollectionId, documentId: userId,
      );
      return AppUser.fromDoc(doc.data);
    } catch (_) { return null; }
  }

  // Fetch all users from your users table to build the secure call network
  Future<List<AppUser>> getVaultContacts() async {
    try {
      final result = await databases.listDocuments(
        databaseId: kDatabaseId,
        collectionId: kUsersCollectionId,
        queries: [Query.limit(100)]
      );
      return result.documents.map((d) => AppUser.fromDoc(d.data)).toList();
    } catch (e) {
      print("Error fetching network contacts: $e");
      return [];
    }
  }

  // ── CONVERSATIONS ────────────────────────────────────────────────────────

  static String buildConversationId(String uid1, String uid2) {
    final ids = [uid1, uid2]..sort();
    return '${ids[0].substring(0, 8)}_${ids[1].substring(0, 8)}';
  }

  Future<AppConversation> getOrCreateConversation({
    required String currentUserId,
    required String otherUserId,
    required String otherUsername,
  }) async {
    final convId = buildConversationId(currentUserId, otherUserId);
    try {
      final doc = await databases.getDocument(
        databaseId: kDatabaseId,
        collectionId: kConversationsCollectionId,
        documentId: convId,
      );
      return AppConversation(
        id: convId,
        participants: List<String>.from(doc.data['participants'] ?? []),
        otherUsername: otherUsername,
        lastMessage: doc.data['lastMessage'] ?? '',
        lastMessageTime: DateTime.tryParse(doc.data['lastMessageTime'] ?? '') ?? DateTime.now(),
      );
    } catch (_) {
      try {
        await databases.createDocument(
          databaseId: kDatabaseId,
          collectionId: kConversationsCollectionId,
          documentId: convId,
          data: {
            'participants': [currentUserId, otherUserId],
            'lastMessage': '',
            'lastMessageTime': DateTime.now().toIso8601String(),
            'typingUsers': [],
          },
        );
      } catch (e) {
        if (!e.toString().contains('409') && !e.toString().contains('already exists')) {
          throw Exception('Could not create conversation: $e');
        }
      }
      return AppConversation(
        id: convId,
        participants: [currentUserId, otherUserId],
        otherUsername: otherUsername,
        lastMessage: '',
        lastMessageTime: DateTime.now(),
      );
    }
  }

  Future<List<AppConversation>> getConversations(String currentUserId) async {
    final result = await databases.listDocuments(
      databaseId: kDatabaseId,
      collectionId: kConversationsCollectionId,
      queries: [
        Query.contains('participants', currentUserId),
        Query.orderDesc('lastMessageTime'),
        Query.limit(50),
      ],
    );
    final convs = <AppConversation>[];
    for (final doc in result.documents) {
      final data = doc.data;
      final participants = List<String>.from(data['participants'] ?? []);
      final otherId = participants.firstWhere((id) => id != currentUserId, orElse: () => '');
      final otherUser = otherId.isNotEmpty ? await getUserById(otherId) : null;
      convs.add(AppConversation(
        id: doc.$id,
        participants: participants,
        otherUsername: otherUser?.username ?? 'Unknown',
        lastMessage: data['lastMessage'] ?? '',
        lastMessageTime: DateTime.tryParse(data['lastMessageTime'] ?? '') ?? DateTime.now(),
      ));
    }
    return convs;
  }

  // ── TYPING INDICATOR ─────────────────────────────────────────────────────

  Future<void> setTyping(String conversationId, String userId, bool isTyping) async {
    try {
      final doc = await databases.getDocument(
        databaseId: kDatabaseId,
        collectionId: kConversationsCollectionId,
        documentId: conversationId,
      );
      final typingUsers = List<String>.from(doc.data['typingUsers'] ?? []);
      if (isTyping && !typingUsers.contains(userId)) {
        typingUsers.add(userId);
      } else if (!isTyping) {
        typingUsers.remove(userId);
      }
      await databases.updateDocument(
        databaseId: kDatabaseId,
        collectionId: kConversationsCollectionId,
        documentId: conversationId,
        data: {'typingUsers': typingUsers},
      );
    } catch (_) {}
  }

  // ── MESSAGES ─────────────────────────────────────────────────────────────

  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String text,
    String type = 'text',
    String? fileId,
  }) async {
    final now = DateTime.now().toIso8601String();
    await databases.createDocument(
      databaseId: kDatabaseId,
      collectionId: kMessagesCollectionId,
      documentId: ID.unique(),
      data: {
        'conversationId': conversationId,
        'senderId': senderId,
        'text': text,
        'type': type,
        'fileId': fileId ?? '',
        'readBy': [senderId],
        'createdAt': now,
      },
    );
    await databases.updateDocument(
      databaseId: kDatabaseId,
      collectionId: kConversationsCollectionId,
      documentId: conversationId,
      data: {
        'lastMessage': type == 'text' ? text : '📎 ${type == 'image' ? 'Photo' : type == 'video' ? 'Video' : 'Voice note'}',
        'lastMessageTime': now,
      },
    );
  }

  Future<void> markAsRead(String messageId, String userId) async {
    try {
      final doc = await databases.getDocument(
        databaseId: kDatabaseId,
        collectionId: kMessagesCollectionId,
        documentId: messageId,
      );
      final readBy = List<String>.from(doc.data['readBy'] ?? []);
      if (!readBy.contains(userId)) {
        readBy.add(userId);
        await databases.updateDocument(
          databaseId: kDatabaseId,
          collectionId: kMessagesCollectionId,
          documentId: messageId,
          data: {'readBy': readBy},
        );
      }
    } catch (_) {}
  }

  Future<List<AppMessage>> getMessages(String conversationId) async {
    final result = await databases.listDocuments(
      databaseId: kDatabaseId,
      collectionId: kMessagesCollectionId,
      queries: [
        Query.equal('conversationId', conversationId),
        Query.orderAsc('createdAt'),
        Query.limit(200),
      ],
    );
    return result.documents.map((d) => AppMessage.fromDoc(d.data, d.$id)).toList();
  }

  // ── MEDIA UPLOAD ─────────────────────────────────────────────────────────

  Future<String> uploadFile(File file, String fileName) async {
    final result = await storage.createFile(
      bucketId: kMediaBucketId,
      fileId: ID.unique(),
      file: InputFile.fromPath(path: file.path, filename: fileName),
    );
    return result.$id;
  }

  String getFileViewUrl(String fileId) {
    return '$kAppwriteEndpoint/storage/buckets/$kMediaBucketId/files/$fileId/view?project=$kProjectId';
  }

  String getFileDownloadUrl(String fileId) {
    return '$kAppwriteEndpoint/storage/buckets/$kMediaBucketId/files/$fileId/download?project=$kProjectId';
  }

  // ── REALTIME ─────────────────────────────────────────────────────────────

  RealtimeSubscription subscribeToMessages() {
    return realtime.subscribe([
      'databases.$kDatabaseId.collections.$kMessagesCollectionId.documents',
    ]);
  }

  RealtimeSubscription subscribeToConversation(String conversationId) {
    return realtime.subscribe([
      'databases.$kDatabaseId.collections.$kConversationsCollectionId.documents.$conversationId',
    ]);
  }

  // ── SIGNALING (THE DOORBELL) ─────────────────────────────────────────────

  Future<String?> initiateCall({
    required String callerId,
    required String callerName,
    required String receiverId,
  }) async {
    try {
      final cleanChannelName = receiverId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
      final doc = await databases.createDocument(
        databaseId: kDatabaseId,
        collectionId: 'calls', 
        documentId: ID.unique(),
        data: {
          'callerId': callerId,
          'callerName': callerName,
          'receiverId': receiverId,
          'channelId': cleanChannelName,
          'status': 'ringing',
        },
      );
      return doc.$id; 
    } catch (e) {
      print("Error initiating call: $e");
      return null;
    }
  }

  Future<void> updateCallStatus(String callDocId, String status) async {
    try {
      await databases.updateDocument(
        databaseId: kDatabaseId,
        collectionId: 'calls',
        documentId: callDocId,
        data: {'status': status},
      );
    } catch (_) {}
  }

  RealtimeSubscription subscribeToIncomingCalls() {
    return realtime.subscribe([
      'databases.$kDatabaseId.collections.calls.documents',
    ]);
  }

  RealtimeSubscription subscribeToCallStatus(String callDocId) {
    return realtime.subscribe([
      'databases.$kDatabaseId.collections.calls.documents.$callDocId',
    ]);
  }
}

// ── MODELS ───────────────────────────────────────────────────────────────────

class AppUser {
  final String userId;
  final String username;
  final String displayName;

  AppUser({required this.userId, required this.username, required this.displayName});

  factory AppUser.fromDoc(Map<String, dynamic> data) => AppUser(
    userId: data['userId'] ?? '',
    username: data['username'] ?? '',
    displayName: data['displayName'] ?? '',
  );

  String get initials => displayName.isNotEmpty ? displayName[0].toUpperCase() : '?';
}

class AppConversation {
  final String id;
  final List<String> participants;
  final String otherUsername;
  final String lastMessage;
  final DateTime lastMessageTime;

  AppConversation({
    required this.id, required this.participants, required this.otherUsername,
    required this.lastMessage, required this.lastMessageTime,
  });

  String get initials => otherUsername.isNotEmpty ? otherUsername[0].toUpperCase() : '?';
}

class AppMessage {
  final String id;
  final String conversationId;
  final String senderId;
  final String text;
  final String type; // 'text' | 'image' | 'video' | 'voice'
  final String fileId;
  final List<String> readBy;
  final DateTime createdAt;
  final bool isOptimistic;

  AppMessage({
    required this.id, required this.conversationId, required this.senderId,
    required this.text, required this.type, required this.fileId,
    required this.readBy, required this.createdAt, this.isOptimistic = false,
  });

  factory AppMessage.fromDoc(Map<String, dynamic> data, String docId) => AppMessage(
    id: docId,
    conversationId: data['conversationId'] ?? '',
    senderId: data['senderId'] ?? '',
    text: data['text'] ?? '',
    type: data['type'] ?? 'text',
    fileId: data['fileId'] ?? '',
    readBy: List<String>.from(data['readBy'] ?? []),
    createdAt: DateTime.tryParse(data['createdAt'] ?? '') ?? DateTime.now(),
  );

  bool isReadBy(String userId) => readBy.contains(userId);
}