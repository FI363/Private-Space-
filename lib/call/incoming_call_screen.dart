import 'package:flutter/material.dart';
import 'package:audioplayers/audioplayers.dart';
import '../services/appwrite_service.dart';
import 'voip_call_screen.dart';

class IncomingCallScreen extends StatefulWidget {
  final String callDocId;
  final String callerName;
  final String channelId;

  const IncomingCallScreen({
    super.key,
    required this.callDocId,
    required this.callerName,
    required this.channelId,
  });

  @override
  State<IncomingCallScreen> createState() => _IncomingCallScreenState();
}

class _IncomingCallScreenState extends State<IncomingCallScreen> {
  final AudioPlayer _audioPlayer = AudioPlayer();

  @override
  void initState() {
    super.initState();
    _playIncomingRingtone();
  }

  void _playIncomingRingtone() async {
    _audioPlayer.setReleaseMode(ReleaseMode.loop);
    // Comment out the next line if you don't have the mp3 asset yet!
    try {
      await _audioPlayer.play(AssetSource('ringtone.mp3'));
    } catch (e) {
      debugPrint("No ringtone asset found");
    }
  }

  void _acceptCall() async {
    _audioPlayer.stop();
    await AppwriteService().updateCallStatus(widget.callDocId, 'accepted');
    
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => VoipCallScreen(
          contactName: widget.callerName,
          contactId: widget.channelId, 
          callDocId: widget.callDocId,
          isOutgoing: false, // We are receiving, not calling
        ),
      ),
    );
  }

  void _declineCall() async {
    _audioPlayer.stop();
    await AppwriteService().updateCallStatus(widget.callDocId, 'declined');
    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F2),
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(flex: 2),
            Icon(Icons.call_received_rounded, size: 32, color: isDark ? Colors.white24 : Colors.black26),
            const SizedBox(height: 24),
            Text("Incoming Secure Call", style: TextStyle(
              fontSize: 12, letterSpacing: 2, fontWeight: FontWeight.w300,
              color: isDark ? Colors.white54 : Colors.black54
            )),
            const SizedBox(height: 40),
            Container(
              width: 120, height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
              ),
              child: Center(
                child: Text(
                  widget.callerName.isNotEmpty ? widget.callerName[0].toUpperCase() : '?',
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.w200, color: isDark ? Colors.white : Colors.black87),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(widget.callerName, style: TextStyle(
              fontSize: 32, fontWeight: FontWeight.w300, color: isDark ? Colors.white : Colors.black87
            )),
            const Spacer(flex: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // Decline Button
                GestureDetector(
                  onTap: _declineCall,
                  child: Container(
                    width: 72, height: 72,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.red.withOpacity(0.8)),
                    child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 32),
                  ),
                ),
                // Accept Button
                GestureDetector(
                  onTap: _acceptCall,
                  child: Container(
                    width: 72, height: 72,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.green.withOpacity(0.8)),
                    child: const Icon(Icons.call_rounded, color: Colors.white, size: 32),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 60),
          ],
        ),
      ),
    );
  }
}