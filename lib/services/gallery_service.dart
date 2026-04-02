import 'dart:io';
import 'dart:convert';
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';
import '../services/appwrite_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GALLERY SERVICE
// All media is stored inside the app's private documents directory.
// Files use a .vault extension so they don't show in the phone gallery.
// A JSON index file tracks metadata.
// ─────────────────────────────────────────────────────────────────────────────

class GalleryItem {
  final String id;
  final String localPath;   // path inside app private dir
  final String type;        // 'image' | 'video'
  final String? appwriteFileId;
  final DateTime createdAt;
  final String source;      // 'imported' | 'received'

  GalleryItem({
    required this.id,
    required this.localPath,
    required this.type,
    this.appwriteFileId,
    required this.createdAt,
    required this.source,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'localPath': localPath,
    'type': type,
    'appwriteFileId': appwriteFileId,
    'createdAt': createdAt.toIso8601String(),
    'source': source,
  };

  factory GalleryItem.fromJson(Map<String, dynamic> j) => GalleryItem(
    id: j['id'],
    localPath: j['localPath'],
    type: j['type'],
    appwriteFileId: j['appwriteFileId'],
    createdAt: DateTime.parse(j['createdAt']),
    source: j['source'],
  );
}

class GalleryService {
  static final GalleryService _i = GalleryService._();
  factory GalleryService() => _i;
  GalleryService._();

  final _picker = ImagePicker();

  Future<Directory> get _vaultDir async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/vault_gallery');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> get _indexFile async {
    final dir = await _vaultDir;
    return File('${dir.path}/.index.json');
  }

  Future<List<GalleryItem>> loadItems() async {
    try {
      final f = await _indexFile;
      if (!await f.exists()) return [];
      final raw = await f.readAsString();
      final list = jsonDecode(raw) as List;
      return list.map((e) => GalleryItem.fromJson(e)).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveIndex(List<GalleryItem> items) async {
    final f = await _indexFile;
    await f.writeAsString(jsonEncode(items.map((e) => e.toJson()).toList()));
  }

  // Import from phone gallery
  Future<GalleryItem?> importImage() async {
    final picked = await _picker.pickImage(
        source: ImageSource.gallery, imageQuality: 90);
    if (picked == null) return null;
    return _saveFileToVault(File(picked.path), 'image', 'imported');
  }

  Future<GalleryItem?> importVideo() async {
    final picked = await _picker.pickVideo(source: ImageSource.gallery);
    if (picked == null) return null;
    return _saveFileToVault(File(picked.path), 'video', 'imported');
  }

  // Save a file received from messages
  Future<GalleryItem?> saveFromMessage({
    required String appwriteFileId,
    required String type,
    required List<int> bytes,
  }) async {
    final dir = await _vaultDir;
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    // .vault extension hides from media scanner
    final dest = File('${dir.path}/$id.vault');
    await dest.writeAsBytes(bytes);

    final item = GalleryItem(
      id: id,
      localPath: dest.path,
      type: type,
      appwriteFileId: appwriteFileId,
      createdAt: DateTime.now(),
      source: 'received',
    );

    final items = await loadItems();
    items.insert(0, item);
    await _saveIndex(items);
    return item;
  }

  Future<GalleryItem?> _saveFileToVault(File src, String type, String source) async {
    final dir = await _vaultDir;
    final id = DateTime.now().millisecondsSinceEpoch.toString();
    final dest = File('${dir.path}/$id.vault');
    await src.copy(dest.path);

    final item = GalleryItem(
      id: id,
      localPath: dest.path,
      type: type,
      createdAt: DateTime.now(),
      source: source,
    );

    final items = await loadItems();
    items.insert(0, item);
    await _saveIndex(items);
    return item;
  }

  Future<void> deleteItem(String id) async {
    final items = await loadItems();
    final item = items.firstWhere((i) => i.id == id, orElse: () => throw Exception('not found'));
    try { File(item.localPath).deleteSync(); } catch (_) {}
    items.removeWhere((i) => i.id == id);
    await _saveIndex(items);
  }
}
