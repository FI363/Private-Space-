import 'dart:io';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import '../services/gallery_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GALLERY SCREEN
// Shows all vault media — imported + received from messages
// Stored privately inside the app, not accessible from phone gallery
// ─────────────────────────────────────────────────────────────────────────────

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  final _svc = GalleryService();
  List<GalleryItem> _items = [];
  bool _loading = true;
  bool _selecting = false;
  Set<String> _selected = {};
  String _filter = 'all'; // 'all' | 'image' | 'video'

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final items = await _svc.loadItems();
    if (mounted) setState(() { _items = items; _loading = false; });
  }

  List<GalleryItem> get _filtered {
    if (_filter == 'all') return _items;
    return _items.where((i) => i.type == _filter).toList();
  }

  Future<void> _import(String type) async {
    GalleryItem? item;
    if (type == 'image') {
      item = await _svc.importImage();
    } else {
      item = await _svc.importVideo();
    }
    if (item != null) await _load();
  }

  Future<void> _deleteSelected() async {
    final confirmed = await _showDeleteConfirm();
    if (!confirmed) return;
    for (final id in _selected) {
      await _svc.deleteItem(id);
    }
    setState(() { _selected.clear(); _selecting = false; });
    await _load();
  }

  Future<bool> _showDeleteConfirm() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        title: Text('Delete ${_selected.length} item${_selected.length > 1 ? 's' : ''}?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w300,
                color: isDark ? Colors.white : Colors.black87)),
        content: Text('This cannot be undone.',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w300,
                color: isDark ? Colors.white38 : Colors.black38)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false),
              child: Text('Cancel', style: TextStyle(color: isDark ? Colors.white38 : Colors.black38))),
          TextButton(onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    ) ?? false;
  }

  void _showImportSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 36, height: 3, margin: const EdgeInsets.only(bottom: 24),
                decoration: BoxDecoration(color: isDark ? Colors.white12 : Colors.black12,
                    borderRadius: BorderRadius.circular(2))),
            Text('Import to Gallery', style: TextStyle(fontSize: 16,
                fontWeight: FontWeight.w300,
                color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 6),
            Text('Stored privately — only accessible inside this app.',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w300,
                    color: isDark ? Colors.white30 : Colors.black38)),
            const SizedBox(height: 28),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _ImportOption(icon: Icons.photo_library_outlined, label: 'Photo',
                  isDark: isDark, onTap: () { Navigator.pop(context); _import('image'); }),
              _ImportOption(icon: Icons.videocam_outlined, label: 'Video',
                  isDark: isDark, onTap: () { Navigator.pop(context); _import('video'); }),
            ]),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }

  void _openItem(GalleryItem item) {
    if (_selecting) {
      setState(() {
        if (_selected.contains(item.id)) {
          _selected.remove(item.id);
          if (_selected.isEmpty) _selecting = false;
        } else {
          _selected.add(item.id);
        }
      });
      return;
    }

    if (item.type == 'image') {
      Navigator.push(context, MaterialPageRoute(
          builder: (_) => _FullImageViewer(file: File(item.localPath))));
    } else {
      Navigator.push(context, MaterialPageRoute(
          builder: (_) => _FullVideoViewer(file: File(item.localPath))));
    }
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
        title: Text(_selecting ? '${_selected.length} selected' : 'GALLERY',
            style: TextStyle(fontSize: 11, letterSpacing: 4, fontWeight: FontWeight.w300,
                color: isDark ? Colors.white54 : Colors.black45)),
        actions: [
          if (_selecting) ...[
            IconButton(
              icon: Icon(Icons.delete_outline_rounded, size: 20,
                  color: Colors.red.withOpacity(0.7)),
              onPressed: _selected.isEmpty ? null : _deleteSelected,
            ),
            IconButton(
              icon: Icon(Icons.close_rounded, size: 20,
                  color: isDark ? Colors.white38 : Colors.black38),
              onPressed: () => setState(() { _selecting = false; _selected.clear(); }),
            ),
          ] else ...[
            IconButton(
              icon: Icon(Icons.check_box_outline_blank_rounded, size: 20,
                  color: isDark ? Colors.white38 : Colors.black38),
              onPressed: () => setState(() => _selecting = true),
            ),
            IconButton(
              icon: Icon(Icons.add_rounded, size: 22,
                  color: isDark ? Colors.white38 : Colors.black38),
              onPressed: _showImportSheet,
            ),
          ],
          const SizedBox(width: 4),
        ],
      ),
      body: Column(children: [

        // Filter tabs
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Row(children: [
            _FilterChip(label: 'All', active: _filter == 'all', isDark: isDark,
                onTap: () => setState(() => _filter = 'all')),
            const SizedBox(width: 8),
            _FilterChip(label: 'Photos', active: _filter == 'image', isDark: isDark,
                onTap: () => setState(() => _filter = 'image')),
            const SizedBox(width: 8),
            _FilterChip(label: 'Videos', active: _filter == 'video', isDark: isDark,
                onTap: () => setState(() => _filter = 'video')),
          ]),
        ),

        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(strokeWidth: 1.5,
                  color: isDark ? Colors.white24 : Colors.black26))
              : _filtered.isEmpty
                  ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.photo_library_outlined, size: 40,
                          color: isDark ? Colors.white12 : Colors.black12),
                      const SizedBox(height: 16),
                      Text('Your gallery is empty', style: TextStyle(fontSize: 13,
                          fontWeight: FontWeight.w200,
                          color: isDark ? Colors.white24 : Colors.black26)),
                      const SizedBox(height: 8),
                      Text('Tap + to import from your phone', style: TextStyle(fontSize: 12,
                          fontWeight: FontWeight.w200,
                          color: isDark ? Colors.white24 : Colors.black26)),
                    ]))
                  : GridView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        crossAxisSpacing: 3,
                        mainAxisSpacing: 3,
                      ),
                      itemCount: _filtered.length,
                      itemBuilder: (context, index) {
                        final item = _filtered[index];
                        final isSelected = _selected.contains(item.id);
                        return GestureDetector(
                          onTap: () => _openItem(item),
                          onLongPress: () {
                            setState(() {
                              _selecting = true;
                              _selected.add(item.id);
                            });
                          },
                          child: Stack(fit: StackFit.expand, children: [
                            // Thumbnail
                            item.type == 'image'
                                ? Image.file(File(item.localPath),
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                        color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.04),
                                        child: Icon(Icons.broken_image_outlined,
                                            color: isDark ? Colors.white24 : Colors.black26)))
                                : Container(
                                    color: isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05),
                                    child: Center(child: Icon(Icons.play_circle_outline_rounded,
                                        size: 32, color: isDark ? Colors.white38 : Colors.black38))),

                            // Source badge
                            Positioned(top: 6, left: 6, child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.45),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(item.source == 'received' ? 'MSG' : 'IMP',
                                  style: const TextStyle(fontSize: 8, color: Colors.white70,
                                      fontWeight: FontWeight.w400, letterSpacing: 0.5)),
                            )),

                            // Video duration icon
                            if (item.type == 'video')
                              Positioned(bottom: 6, right: 6, child: Icon(
                                  Icons.videocam_rounded, size: 14, color: Colors.white70)),

                            // Selection overlay
                            if (_selecting)
                              Container(
                                color: isSelected
                                    ? Colors.blue.withOpacity(0.35)
                                    : Colors.transparent,
                                child: isSelected
                                    ? const Center(child: Icon(Icons.check_circle_rounded,
                                        color: Colors.white, size: 28))
                                    : null,
                              ),
                          ]),
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}

// ── FULL IMAGE VIEWER ─────────────────────────────────────────────────────────

class _FullImageViewer extends StatelessWidget {
  final File file;
  const _FullImageViewer({required this.file});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent, elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white70),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(child: InteractiveViewer(
        minScale: 0.5, maxScale: 4.0,
        child: Image.file(file, fit: BoxFit.contain),
      )),
    );
  }
}

// ── FULL VIDEO VIEWER ─────────────────────────────────────────────────────────

class _FullVideoViewer extends StatefulWidget {
  final File file;
  const _FullVideoViewer({required this.file});

  @override
  State<_FullVideoViewer> createState() => _FullVideoViewerState();
}

class _FullVideoViewerState extends State<_FullVideoViewer> {
  late VideoPlayerController _videoController;
  ChewieController? _chewieController;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    _videoController = VideoPlayerController.file(widget.file);
    await _videoController.initialize();
    _chewieController = ChewieController(
      videoPlayerController: _videoController,
      autoPlay: true,
      looping: false,
      allowFullScreen: true,
      materialProgressColors: ChewieProgressColors(
        playedColor: Colors.white70,
        handleColor: Colors.white,
        bufferedColor: Colors.white24,
        backgroundColor: Colors.white12,
      ),
    );
    if (mounted) setState(() => _initialized = true);
  }

  @override
  void dispose() {
    _videoController.dispose();
    _chewieController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent, elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded, color: Colors.white70),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Center(
        child: _initialized && _chewieController != null
            ? Chewie(controller: _chewieController!)
            : const CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white24),
      ),
    );
  }
}

// ── HELPERS ───────────────────────────────────────────────────────────────────

class _FilterChip extends StatelessWidget {
  final String label;
  final bool active;
  final bool isDark;
  final VoidCallback onTap;
  const _FilterChip({required this.label, required this.active,
      required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: active
              ? (isDark ? Colors.white.withOpacity(0.12) : Colors.black.withOpacity(0.08))
              : Colors.transparent,
          border: Border.all(
            color: active
                ? (isDark ? Colors.white24 : Colors.black.withOpacity(0.15))
                : (isDark ? Colors.white12 : Colors.black.withOpacity(0.07)),
            width: 0.8,
          ),
        ),
        child: Text(label, style: TextStyle(
          fontSize: 11, fontWeight: FontWeight.w400, letterSpacing: 0.5,
          color: active
              ? (isDark ? Colors.white : Colors.black87)
              : (isDark ? Colors.white38 : Colors.black38),
        )),
      ),
    );
  }
}

class _ImportOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final VoidCallback onTap;
  const _ImportOption({required this.icon, required this.label,
      required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 64, height: 64,
          decoration: BoxDecoration(shape: BoxShape.circle,
              color: isDark ? Colors.white.withOpacity(0.07) : Colors.black.withOpacity(0.05)),
          child: Icon(icon, size: 28, color: isDark ? Colors.white54 : Colors.black45),
        ),
        const SizedBox(height: 8),
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w300,
            color: isDark ? Colors.white38 : Colors.black38)),
      ]),
    );
  }
}
