import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:appwrite/appwrite.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:video_player/video_player.dart';
import 'package:chewie/chewie.dart';
import '../services/appwrite_service.dart';
import 'package:http/http.dart' as http;
import '../services/gallery_service.dart';

class ChatScreen extends StatefulWidget {
  final AppConversation conversation;
  final String currentUserId;
  const ChatScreen({super.key, required this.conversation, required this.currentUserId});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _svc = AppwriteService();
  final _galSvc = GalleryService();
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();
  final _imagePicker = ImagePicker();

  // Voice recording
  final _recorder = FlutterSoundRecorder();
  bool _recorderReady = false;
  bool _isRecording = false;
  bool _recordingPaused = false;
  String? _recordingPath;
  int _recordSeconds = 0;
  Timer? _recordTimer;

  // Voice playback
  final _audioPlayer = AudioPlayer();
  String? _playingMsgId;
  bool _isPlaying = false;
  Duration _playDuration = Duration.zero;
  Duration _playPosition = Duration.zero;

  List<AppMessage> _messages = [];
  bool _loading = true;

  RealtimeSubscription? _msgSub;
  RealtimeSubscription? _convSub;

  bool _otherIsTyping = false;
  bool _iAmTyping = false;
  Timer? _typingTimer;

  final Set<String> _pendingOptimisticTexts = {};

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _subscribeRealtime();
    _inputController.addListener(_onTyping);
    _initRecorder();
    _setupAudioPlayer();
  }

  @override
  void dispose() {
    _inputController.removeListener(_onTyping);
    _inputController.dispose();
    _scrollController.dispose();
    _msgSub?.close();
    _convSub?.close();
    _typingTimer?.cancel();
    _recordTimer?.cancel();
    _audioPlayer.dispose();
    if (_recorderReady) _recorder.closeRecorder();
    _svc.setTyping(widget.conversation.id, widget.currentUserId, false);
    super.dispose();
  }

  Future<void> _initRecorder() async {
    final status = await ph.Permission.microphone.request();
    if (status.isGranted) {
      await _recorder.openRecorder();
      if (mounted) setState(() => _recorderReady = true);
    }
  }

  void _setupAudioPlayer() {
    _audioPlayer.onDurationChanged.listen((d) {
      if (mounted) setState(() => _playDuration = d);
    });
    _audioPlayer.onPositionChanged.listen((p) {
      if (mounted) setState(() => _playPosition = p);
    });
    _audioPlayer.onPlayerComplete.listen((_) {
      if (mounted) setState(() {
        _isPlaying = false;
        _playingMsgId = null;
        _playPosition = Duration.zero;
      });
    });
  }

  // ── LOAD ─────────────────────────────────────────────────────────────────

  Future<void> _loadMessages() async {
    setState(() => _loading = true);
    try {
      final msgs = await _svc.getMessages(widget.conversation.id);
      if (mounted) setState(() => _messages = msgs);
      _markAllAsRead();
      _scrollToBottom(jump: true);
    } catch (_) {
      _showError('Could not load messages');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _markAllAsRead() {
    for (final msg in _messages) {
      if (msg.senderId != widget.currentUserId && !msg.isReadBy(widget.currentUserId)) {
        _svc.markAsRead(msg.id, widget.currentUserId);
      }
    }
  }

  // ── REALTIME ──────────────────────────────────────────────────────────────

  void _subscribeRealtime() {
    try {
      _msgSub = _svc.subscribeToMessages();
      _msgSub!.stream.listen((event) {
        final isCreate = event.events.any((e) => e.contains('.create'));
        final isUpdate = event.events.any((e) => e.contains('.update'));
        final data = Map<String, dynamic>.from(event.payload);
        if (data['conversationId'] != widget.conversation.id) return;
        final docId = data['\$id'] ?? '';

        if (isCreate) {
          if (data['senderId'] == widget.currentUserId) {
            final text = data['text'] ?? '';
            if (_pendingOptimisticTexts.contains(text)) {
              _pendingOptimisticTexts.remove(text);
              final realMsg = AppMessage.fromDoc(data, docId);
              if (mounted) {
                setState(() {
                  _messages.removeWhere((m) => m.isOptimistic && m.text == text);
                  if (!_messages.any((m) => m.id == docId)) _messages.add(realMsg);
                });
                _scrollToBottom();
              }
              return;
            }
          }
          if (!_messages.any((m) => m.id == docId)) {
            final newMsg = AppMessage.fromDoc(data, docId);
            if (mounted) {
              setState(() => _messages.add(newMsg));
              _scrollToBottom();
              _svc.markAsRead(docId, widget.currentUserId);
            }
          }
        }
        if (isUpdate) {
          final idx = _messages.indexWhere((m) => m.id == docId);
          if (idx != -1 && mounted) {
            setState(() => _messages[idx] = AppMessage.fromDoc(data, docId));
          }
        }
      });
    } catch (_) {}

    try {
      _convSub = _svc.subscribeToConversation(widget.conversation.id);
      _convSub!.stream.listen((event) {
        final data = Map<String, dynamic>.from(event.payload);
        final typingUsers = List<String>.from(data['typingUsers'] ?? []);
        if (mounted) setState(() => _otherIsTyping =
            typingUsers.any((id) => id != widget.currentUserId));
      });
    } catch (_) {}
  }

  // ── TYPING ────────────────────────────────────────────────────────────────

  void _onTyping() {
    final hasText = _inputController.text.isNotEmpty;
    if (hasText && !_iAmTyping) {
      _iAmTyping = true;
      _svc.setTyping(widget.conversation.id, widget.currentUserId, true);
    }
    _typingTimer?.cancel();
    _typingTimer = Timer(const Duration(seconds: 2), () {
      if (_iAmTyping) {
        _iAmTyping = false;
        _svc.setTyping(widget.conversation.id, widget.currentUserId, false);
      }
    });
    if (!hasText && _iAmTyping) {
      _iAmTyping = false;
      _svc.setTyping(widget.conversation.id, widget.currentUserId, false);
    }
  }

  // ── SEND TEXT ─────────────────────────────────────────────────────────────

  Future<void> _sendText() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    _inputController.clear();
    _iAmTyping = false;
    _svc.setTyping(widget.conversation.id, widget.currentUserId, false);

    _pendingOptimisticTexts.add(text);
    final optimistic = AppMessage(
      id: 'temp_${DateTime.now().millisecondsSinceEpoch}',
      conversationId: widget.conversation.id,
      senderId: widget.currentUserId,
      text: text, type: 'text', fileId: '',
      readBy: [widget.currentUserId],
      createdAt: DateTime.now(), isOptimistic: true,
    );
    setState(() => _messages.add(optimistic));
    _scrollToBottom();

    try {
      await _svc.sendMessage(conversationId: widget.conversation.id,
          senderId: widget.currentUserId, text: text, type: 'text');
    } catch (_) {
      _pendingOptimisticTexts.remove(text);
      if (mounted) {
        setState(() => _messages.removeWhere((m) => m.id == optimistic.id));
        _showError('Failed to send');
      }
    }
  }

  // ── VOICE RECORDING ───────────────────────────────────────────────────────

  Future<void> _startRecording() async {
    if (!_recorderReady) {
      await _initRecorder();
      if (!_recorderReady) { _showError('Microphone permission denied'); return; }
    }
    final dir = await getTemporaryDirectory();
    _recordingPath = '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.aac';
    await _recorder.startRecorder(toFile: _recordingPath, codec: Codec.aacADTS);
    _recordSeconds = 0;
    _recordTimer = Timer.periodic(const Duration(seconds: 1),
        (_) { if (mounted) setState(() => _recordSeconds++); });
    if (mounted) setState(() { _isRecording = true; _recordingPaused = false; });
  }

  Future<void> _pauseResumeRecording() async {
    if (_recordingPaused) {
      await _recorder.resumeRecorder();
      _recordTimer = Timer.periodic(const Duration(seconds: 1),
          (_) { if (mounted) setState(() => _recordSeconds++); });
    } else {
      await _recorder.pauseRecorder();
      _recordTimer?.cancel();
    }
    if (mounted) setState(() => _recordingPaused = !_recordingPaused);
  }

  Future<void> _stopAndSendRecording() async {
    _recordTimer?.cancel();
    await _recorder.stopRecorder();
    if (mounted) setState(() { _isRecording = false; _recordingPaused = false; _recordSeconds = 0; });
    if (_recordingPath != null) {
      await _uploadAndSend(File(_recordingPath!), 'voice', '🎤 Voice note');
    }
  }

  void _cancelRecording() async {
    _recordTimer?.cancel();
    await _recorder.stopRecorder();
    if (_recordingPath != null) {
      try { File(_recordingPath!).deleteSync(); } catch (_) {}
    }
    if (mounted) setState(() { _isRecording = false; _recordingPaused = false; _recordSeconds = 0; });
  }

  // ── VOICE PLAYBACK ────────────────────────────────────────────────────────

  Future<void> _togglePlayVoice(String msgId, String fileId) async {
    if (_playingMsgId == msgId) {
      if (_isPlaying) {
        await _audioPlayer.pause();
        if (mounted) setState(() => _isPlaying = false);
      } else {
        await _audioPlayer.resume();
        if (mounted) setState(() => _isPlaying = true);
      }
    } else {
      // Stop previous
      await _audioPlayer.stop();
      _playingMsgId = msgId;
      _playPosition = Duration.zero;
      final url = _svc.getFileViewUrl(fileId);
      await _audioPlayer.play(UrlSource(url));
      if (mounted) setState(() => _isPlaying = true);
    }
  }

  Future<void> _seekVoice(double value) async {
    final pos = Duration(milliseconds: value.toInt());
    await _audioPlayer.seek(pos);
  }

  // ── MEDIA ─────────────────────────────────────────────────────────────────

  Future<void> _pickAndSendImage() async {
    final picked = await _imagePicker.pickImage(
        source: ImageSource.gallery, imageQuality: 75);
    if (picked == null) return;
    await _uploadAndSend(File(picked.path), 'image', '📷 Photo');
  }

  Future<void> _pickAndSendVideo() async {
    final picked = await _imagePicker.pickVideo(source: ImageSource.gallery);
    if (picked == null) return;
    await _uploadAndSend(File(picked.path), 'video', '🎥 Video');
  }

  Future<void> _uploadAndSend(File file, String type, String preview) async {
    _showSnack('Uploading...');
    try {
      final fileName = file.path.split(Platform.pathSeparator).last;
      final fileId = await _svc.uploadFile(file, fileName);
      await _svc.sendMessage(
        conversationId: widget.conversation.id,
        senderId: widget.currentUserId,
        text: preview, type: type, fileId: fileId,
      );
    } catch (e) { _showError('Upload failed: $e'); }
  }

  // Save received image/video to gallery
  Future<void> _saveToGallery(AppMessage msg) async {
    try {
      _showSnack('Saving to vault...');
      final url = _svc.getFileViewUrl(msg.fileId);
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        await _galSvc.saveFromMessage(
          appwriteFileId: msg.fileId,
          type: msg.type,
          bytes: response.bodyBytes,
        );
        _showSnack('Saved to vault gallery ✓');
      } else {
        _showError('Could not download file');
      }
    } catch (e) {
      _showError('Could not save: \$e');
    }
  }

  void _openImage(String url) {
    Navigator.push(context, MaterialPageRoute(
        builder: (_) => _ImageViewer(url: url)));
  }

  void _openVideo(String fileId) {
    final url = _svc.getFileViewUrl(fileId);
    Navigator.push(context, MaterialPageRoute(
        builder: (_) => _NetworkVideoViewer(url: url)));
  }

  // ── HELPERS ───────────────────────────────────────────────────────────────

  void _scrollToBottom({bool jump = false}) {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients &&
          _scrollController.position.hasContentDimensions) {
        if (jump) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        } else {
          _scrollController.animateTo(_scrollController.position.maxScrollExtent,
              duration: const Duration(milliseconds: 280), curve: Curves.easeOut);
        }
      }
    });
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w300)),
      backgroundColor: Colors.red.withOpacity(0.7),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.only(bottom: 80, left: 16, right: 16),
    ));
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w300)),
      backgroundColor: Colors.black54,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 1),
      margin: const EdgeInsets.only(bottom: 80, left: 16, right: 16),
    ));
  }

  String _fmt(DateTime dt) =>
      '${dt.hour.toString().padLeft(2,'0')}:${dt.minute.toString().padLeft(2,'0')}';

  String _fmtDur(int s) =>
      '${(s ~/ 60).toString().padLeft(2,'0')}:${(s % 60).toString().padLeft(2,'0')}';

  String _fmtDuration(Duration d) =>
      '${d.inMinutes.toString().padLeft(2,'0')}:${(d.inSeconds % 60).toString().padLeft(2,'0')}';

  bool _showDateDivider(int i) {
    if (i == 0) return true;
    final p = _messages[i-1].createdAt, c = _messages[i].createdAt;
    return c.day != p.day || c.month != p.month || c.year != p.year;
  }

  String _dateLabel(DateTime dt) {
    final diff = DateTime.now().difference(dt).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  void _showAttachmentSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1A1A1A) : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 36, height: 3,
                decoration: BoxDecoration(color: isDark ? Colors.white12 : Colors.black12,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 28),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              _AttachOption(icon: Icons.photo_library_outlined, label: 'Photo',
                  isDark: isDark, onTap: () { Navigator.pop(context); _pickAndSendImage(); }),
              _AttachOption(icon: Icons.videocam_outlined, label: 'Video',
                  isDark: isDark, onTap: () { Navigator.pop(context); _pickAndSendVideo(); }),
              _AttachOption(icon: Icons.lock_outlined, label: 'Gallery',
                  isDark: isDark, onTap: () { Navigator.pop(context); _pickFromVaultGallery(); }),
            ]),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }

  // Pick from private vault gallery and send
  Future<void> _pickFromVaultGallery() async {
    final item = await Navigator.push<GalleryItem>(
      context,
      MaterialPageRoute(builder: (_) => const _GalleryPickerScreen()),
    );
    if (item == null) return;
    final file = File(item.localPath);
    if (!await file.exists()) { _showError('File not found in vault'); return; }
    await _uploadAndSend(file, item.type,
        item.type == 'image' ? '📷 Photo' : '🎥 Video');
  }

  // ── BUILD ─────────────────────────────────────────────────────────────────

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
        title: Row(children: [
          Container(width: 34, height: 34,
            decoration: BoxDecoration(shape: BoxShape.circle,
                color: isDark ? Colors.white.withOpacity(0.07) : Colors.black.withOpacity(0.05)),
            child: Center(child: Text(widget.conversation.initials,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white54 : Colors.black45))),
          ),
          const SizedBox(width: 10),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('@${widget.conversation.otherUsername}',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w300,
                    color: isDark ? Colors.white70 : Colors.black87)),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: _otherIsTyping
                  ? Text('typing...', key: const ValueKey('t'),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w300,
                          color: isDark ? Colors.white38 : Colors.black38))
                  : const SizedBox.shrink(key: ValueKey('i')),
            ),
          ]),
        ]),
      ),
      body: Column(children: [

        // Messages
        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(strokeWidth: 1.5,
                  color: isDark ? Colors.white24 : Colors.black26))
              : _messages.isEmpty
                  ? Center(child: Text('Send a message',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w200,
                          color: isDark ? Colors.white24 : Colors.black26)))
                  : ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      itemCount: _messages.length,
                      itemBuilder: (ctx, index) {
                        final msg = _messages[index];
                        final isMine = msg.senderId == widget.currentUserId;
                        final isLast = index == _messages.length - 1;
                        return Column(children: [
                          if (_showDateDivider(index))
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Row(children: [
                                Expanded(child: Divider(color: isDark ? Colors.white10 : Colors.black.withOpacity(0.06))),
                                Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
                                    child: Text(_dateLabel(msg.createdAt),
                                        style: TextStyle(fontSize: 10, letterSpacing: 1,
                                            fontWeight: FontWeight.w300,
                                            color: isDark ? Colors.white24 : Colors.black26))),
                                Expanded(child: Divider(color: isDark ? Colors.white10 : Colors.black.withOpacity(0.06))),
                              ]),
                            ),
                          Padding(
                            padding: EdgeInsets.only(bottom: isLast ? 8 : 3),
                            child: Row(
                              mainAxisAlignment: isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (!isMine) const SizedBox(width: 4),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                      maxWidth: MediaQuery.of(ctx).size.width * 0.75),
                                  child: Column(
                                    crossAxisAlignment: isMine
                                        ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                    children: [
                                      _buildBubble(msg, isMine, isDark),
                                      if (isMine && isLast)
                                        Padding(
                                          padding: const EdgeInsets.only(top: 3, right: 2),
                                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                                            Text(_fmt(msg.createdAt),
                                                style: TextStyle(fontSize: 10,
                                                    fontWeight: FontWeight.w300,
                                                    color: isDark ? Colors.white24 : Colors.black26)),
                                            const SizedBox(width: 4),
                                            _ReadReceipt(isRead: msg.readBy.length > 1,
                                                isOptimistic: msg.isOptimistic, isDark: isDark),
                                          ]),
                                        ),
                                    ],
                                  ),
                                ),
                                if (isMine) const SizedBox(width: 4),
                              ],
                            ),
                          ),
                        ]);
                      },
                    ),
        ),

        // ── Recording bar ──────────────────────────────────────────────────
        if (_isRecording)
          Container(
            color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
            padding: EdgeInsets.fromLTRB(16, 12, 16,
                MediaQuery.of(context).padding.bottom + 12),
            child: Row(children: [
              // Cancel
              GestureDetector(
                onTap: _cancelRecording,
                child: Icon(Icons.delete_outline_rounded, size: 22,
                    color: Colors.red.withOpacity(0.6)),
              ),
              const SizedBox(width: 12),
              // Animated dot
              AnimatedContainer(
                duration: const Duration(milliseconds: 500),
                width: 8, height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _recordingPaused ? Colors.orange : Colors.red,
                ),
              ),
              const SizedBox(width: 8),
              // Timer
              Text(_fmtDur(_recordSeconds),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w300,
                      color: isDark ? Colors.white70 : Colors.black87)),
              const Spacer(),
              // Pause/Resume
              GestureDetector(
                onTap: _pauseResumeRecording,
                child: Container(
                  width: 36, height: 36,
                  decoration: BoxDecoration(shape: BoxShape.circle,
                      color: isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.05)),
                  child: Icon(
                    _recordingPaused ? Icons.fiber_manual_record_rounded : Icons.pause_rounded,
                    size: 18, color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Send
              GestureDetector(
                onTap: _stopAndSendRecording,
                child: Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(shape: BoxShape.circle,
                      color: isDark ? Colors.white.withOpacity(0.12) : Colors.black.withOpacity(0.08)),
                  child: Icon(Icons.send_rounded, size: 18,
                      color: isDark ? Colors.white70 : Colors.black54),
                ),
              ),
            ]),
          ),

        // ── Input bar ──────────────────────────────────────────────────────
        if (!_isRecording)
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF141414) : Colors.white,
              border: Border(top: BorderSide(
                  color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.06),
                  width: 0.8)),
            ),
            padding: EdgeInsets.fromLTRB(12, 8, 12,
                MediaQuery.of(context).padding.bottom + 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              GestureDetector(
                onTap: _showAttachmentSheet,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10, right: 6),
                  child: Icon(Icons.add_circle_outline_rounded, size: 24,
                      color: isDark ? Colors.white30 : Colors.black.withOpacity(0.3)),
                ),
              ),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(maxHeight: 120),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.04),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: TextField(
                    controller: _inputController,
                    maxLines: null,
                    textCapitalization: TextCapitalization.sentences,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w300,
                        color: isDark ? Colors.white70 : Colors.black87),
                    decoration: InputDecoration(
                      hintText: 'Message',
                      hintStyle: TextStyle(color: isDark ? Colors.white24 : Colors.black26,
                          fontWeight: FontWeight.w300),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ValueListenableBuilder(
                valueListenable: _inputController,
                builder: (_, val, __) {
                  final hasText = val.text.isNotEmpty;
                  return GestureDetector(
                    onTap: hasText ? _sendText : null,
                    onLongPressStart: hasText ? null : (_) => _startRecording(),
                    onLongPressEnd: hasText ? null : (_) => _stopAndSendRecording(),
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(shape: BoxShape.circle,
                          color: isDark ? Colors.white.withOpacity(0.1) : Colors.black.withOpacity(0.07)),
                      child: Icon(hasText ? Icons.arrow_upward_rounded : Icons.mic_none_rounded,
                          size: 18, color: isDark ? Colors.white60 : Colors.black54),
                    ),
                  );
                },
              ),
            ]),
          ),
      ]),
    );
  }

  // ── BUBBLE BUILDER ────────────────────────────────────────────────────────

  Widget _buildBubble(AppMessage msg, bool isMine, bool isDark) {
    final bubbleColor = isMine
        ? (isDark ? Colors.white.withOpacity(0.11) : Colors.black.withOpacity(0.08))
        : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.04));

    final radius = BorderRadius.only(
      topLeft: const Radius.circular(16), topRight: const Radius.circular(16),
      bottomLeft: Radius.circular(isMine ? 16 : 4),
      bottomRight: Radius.circular(isMine ? 4 : 16),
    );

    // ── IMAGE ──
    if (msg.type == 'image' && msg.fileId.isNotEmpty) {
      final url = _svc.getFileViewUrl(msg.fileId);
      return GestureDetector(
        onTap: () => _openImage(url),
        onLongPress: () => _saveToGallery(msg),
        child: Stack(children: [
          ClipRRect(
            borderRadius: radius,
            child: Image.network(url, width: 190, height: 190, fit: BoxFit.cover,
              loadingBuilder: (_, child, prog) => prog == null ? child
                  : Container(width: 190, height: 190,
                      color: isDark ? Colors.white12 : Colors.black12,
                      child: Center(child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: isDark ? Colors.white24 : Colors.black26))),
              errorBuilder: (_, __, ___) => Container(width: 190, height: 80,
                  color: isDark ? Colors.white12 : Colors.black12,
                  child: const Center(child: Icon(Icons.broken_image_outlined, color: Colors.white24))),
            ),
          ),
          Positioned(bottom: 6, right: 6, child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(color: Colors.black.withOpacity(0.4),
                borderRadius: BorderRadius.circular(8)),
            child: const Text('hold to save', style: TextStyle(fontSize: 9,
                color: Colors.white70, fontWeight: FontWeight.w300)),
          )),
        ]),
      );
    }

    // ── VIDEO ──
    if (msg.type == 'video' && msg.fileId.isNotEmpty) {
      return GestureDetector(
        onTap: () => _openVideo(msg.fileId),
        onLongPress: () => _saveToGallery(msg),
        child: Stack(children: [
          Container(
            width: 190, height: 120,
            decoration: BoxDecoration(
                color: isDark ? Colors.white12 : Colors.black12, borderRadius: radius),
            child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.play_circle_outline_rounded, size: 40,
                  color: isDark ? Colors.white70 : Colors.black54),
              const SizedBox(height: 4),
              Text('Tap to play', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w300,
                  color: isDark ? Colors.white54 : Colors.black45)),
            ])),
          ),
          Positioned(bottom: 6, right: 6, child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(color: Colors.black.withOpacity(0.4),
                borderRadius: BorderRadius.circular(8)),
            child: const Text('hold to save', style: TextStyle(fontSize: 9,
                color: Colors.white70, fontWeight: FontWeight.w300)),
          )),
        ]),
      );
    }

    // ── VOICE ──
    if (msg.type == 'voice' && msg.fileId.isNotEmpty) {
      final isThisPlaying = _playingMsgId == msg.id;
      final progress = isThisPlaying && _playDuration.inMilliseconds > 0
          ? _playPosition.inMilliseconds / _playDuration.inMilliseconds
          : 0.0;
      final posLabel = isThisPlaying
          ? _fmtDuration(_playPosition) : _fmt(msg.createdAt);

      return Container(
        width: 230,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: bubbleColor, borderRadius: radius),
        child: Row(children: [
          // Play/pause button
          GestureDetector(
            onTap: () => _togglePlayVoice(msg.id, msg.fileId),
            child: Container(
              width: 38, height: 38,
              decoration: BoxDecoration(shape: BoxShape.circle,
                  color: isDark ? Colors.white.withOpacity(0.1) : Colors.black.withOpacity(0.07)),
              child: Icon(
                isThisPlaying && _isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 20, color: isDark ? Colors.white70 : Colors.black.withOpacity(0.7),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // Progress slider
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                activeTrackColor: isDark ? Colors.white60 : Colors.black54,
                inactiveTrackColor: isDark ? Colors.white24 : Colors.black12,
                thumbColor: isDark ? Colors.white : Colors.black87,
                overlayColor: Colors.transparent,
              ),
              child: Slider(
                value: progress.clamp(0.0, 1.0),
                onChanged: isThisPlaying
                    ? (v) => _seekVoice(v * _playDuration.inMilliseconds)
                    : null,
              ),
            ),
            // Time label
            Text(posLabel, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w300,
                color: isDark ? Colors.white38 : Colors.black38)),
          ])),
        ]),
      );
    }

    // ── TEXT ──
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(color: bubbleColor, borderRadius: radius),
      child: Column(
        crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(msg.text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w300,
              height: 1.4, color: isDark ? Colors.white70 : Colors.black87)),
          const SizedBox(height: 2),
          Text(_fmt(msg.createdAt), style: TextStyle(fontSize: 10,
              fontWeight: FontWeight.w300,
              color: isDark ? Colors.white24 : Colors.black26)),
        ],
      ),
    );
  }
}

// ── IMAGE VIEWER ──────────────────────────────────────────────────────────────

class _ImageViewer extends StatelessWidget {
  final String url;
  const _ImageViewer({required this.url});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0,
        leading: IconButton(icon: const Icon(Icons.close_rounded, color: Colors.white70),
            onPressed: () => Navigator.pop(context))),
    body: Center(child: InteractiveViewer(
      minScale: 0.5, maxScale: 4.0,
      child: Image.network(url,
        loadingBuilder: (_, child, prog) => prog == null ? child
            : const Center(child: CircularProgressIndicator(
                strokeWidth: 1.5, color: Colors.white24))),
    )),
  );
}

// ── NETWORK VIDEO VIEWER ──────────────────────────────────────────────────────

class _NetworkVideoViewer extends StatefulWidget {
  final String url;
  const _NetworkVideoViewer({required this.url});

  @override
  State<_NetworkVideoViewer> createState() => _NetworkVideoViewerState();
}

class _NetworkVideoViewerState extends State<_NetworkVideoViewer> {
  late VideoPlayerController _vpc;
  ChewieController? _chewie;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _vpc = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    await _vpc.initialize();
    _chewie = ChewieController(
      videoPlayerController: _vpc,
      autoPlay: true, looping: false, allowFullScreen: true,
      materialProgressColors: ChewieProgressColors(
        playedColor: Colors.white70, handleColor: Colors.white,
        bufferedColor: Colors.white24, backgroundColor: Colors.white12,
      ),
    );
    if (mounted) setState(() => _ready = true);
  }

  @override
  void dispose() { _vpc.dispose(); _chewie?.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0,
        leading: IconButton(icon: const Icon(Icons.close_rounded, color: Colors.white70),
            onPressed: () => Navigator.pop(context))),
    body: Center(child: _ready && _chewie != null
        ? Chewie(controller: _chewie!)
        : const CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white24)),
  );
}

// ── READ RECEIPT ──────────────────────────────────────────────────────────────

class _ReadReceipt extends StatelessWidget {
  final bool isRead, isOptimistic, isDark;
  const _ReadReceipt({required this.isRead, required this.isOptimistic, required this.isDark});

  @override
  Widget build(BuildContext context) {
    if (isOptimistic) return Icon(Icons.schedule_rounded, size: 11,
        color: isDark ? Colors.white24 : Colors.black26);
    if (isRead) return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.done_rounded, size: 12, color: Colors.blue.withOpacity(0.8)),
      Transform.translate(offset: const Offset(-4,0),
          child: Icon(Icons.done_rounded, size: 12, color: Colors.blue.withOpacity(0.8))),
    ]);
    return Icon(Icons.done_rounded, size: 12,
        color: isDark ? Colors.white38 : Colors.black38);
  }
}

class _AttachOption extends StatelessWidget {
  final IconData icon; final String label; final bool isDark; final VoidCallback onTap;
  const _AttachOption({required this.icon, required this.label,
      required this.isDark, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 62, height: 62,
        decoration: BoxDecoration(shape: BoxShape.circle,
            color: isDark ? Colors.white.withOpacity(0.07) : Colors.black.withOpacity(0.05)),
        child: Icon(icon, size: 26, color: isDark ? Colors.white54 : Colors.black45),
      ),
      const SizedBox(height: 8),
      Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w300,
          color: isDark ? Colors.white38 : Colors.black38)),
    ]),
  );
}

// ── GALLERY PICKER (send from vault) ─────────────────────────────────────────

class _GalleryPickerScreen extends StatefulWidget {
  const _GalleryPickerScreen();

  @override
  State<_GalleryPickerScreen> createState() => _GalleryPickerScreenState();
}

class _GalleryPickerScreenState extends State<_GalleryPickerScreen> {
  final _svc = GalleryService();
  List<GalleryItem> _items = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final items = await _svc.loadItems();
    if (mounted) setState(() { _items = items; _loading = false; });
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
          icon: Icon(Icons.close_rounded, size: 20,
              color: isDark ? Colors.white54 : Colors.black45),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('SEND FROM GALLERY', style: TextStyle(
            fontSize: 11, letterSpacing: 3, fontWeight: FontWeight.w300,
            color: isDark ? Colors.white54 : Colors.black45)),
      ),
      body: _loading
          ? Center(child: CircularProgressIndicator(strokeWidth: 1.5,
              color: isDark ? Colors.white24 : Colors.black26))
          : _items.isEmpty
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.photo_library_outlined, size: 40,
                      color: isDark ? Colors.white12 : Colors.black12),
                  const SizedBox(height: 16),
                  Text('Your gallery is empty', style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w200,
                      color: isDark ? Colors.white24 : Colors.black26)),
                ]))
              : GridView.builder(
                  padding: const EdgeInsets.all(12),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3, crossAxisSpacing: 4, mainAxisSpacing: 4),
                  itemCount: _items.length,
                  itemBuilder: (_, index) {
                    final item = _items[index];
                    return GestureDetector(
                      onTap: () => Navigator.pop(context, item),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Stack(fit: StackFit.expand, children: [
                          item.type == 'image'
                              ? Image.file(File(item.localPath), fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                      color: isDark ? Colors.white12 : Colors.black12,
                                      child: Icon(Icons.broken_image_outlined,
                                          color: isDark ? Colors.white24 : Colors.black26)))
                              : Container(
                                  color: isDark ? Colors.white.withOpacity(0.06) : Colors.black.withOpacity(0.05),
                                  child: Center(child: Icon(Icons.play_circle_outline_rounded,
                                      size: 32, color: isDark ? Colors.white38 : Colors.black38))),
                          // Hover overlay hint
                          Positioned.fill(child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => Navigator.pop(context, item),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          )),
                        ]),
                      ),
                    );
                  },
                ),
    );
  }
}
