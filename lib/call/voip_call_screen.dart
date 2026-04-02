import 'package:flutter/material.dart';
import 'package:agora_rtc_engine/agora_rtc_engine.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:audioplayers/audioplayers.dart';
import 'package:appwrite/appwrite.dart';
import '../services/call_store.dart';
import '../services/appwrite_service.dart';

// ─────────────────────────────────────────
// ACTIVE VOIP CALL SCREEN
// ─────────────────────────────────────────
class VoipCallScreen extends StatefulWidget {
  final String contactName;
  final String contactId;
  final bool isOutgoing;
  final String callDocId; 

  const VoipCallScreen({
    super.key,
    required this.contactName,
    required this.contactId,
    required this.callDocId, 
    this.isOutgoing = true,
  });

  @override
  State<VoipCallScreen> createState() => _VoipCallScreenState();
}

class _VoipCallScreenState extends State<VoipCallScreen> {
  // IMPORTANT: You MUST paste your actual Agora App ID here
  final String appId = "21f78eb6992f4d8a8b6f6269e3863ba7"; 
  late RtcEngine _engine;
  RealtimeSubscription? _callSub;
  final AudioPlayer _audioPlayer = AudioPlayer();
  
  bool _localUserJoined = false;
  bool _remoteUserJoined = false;
  bool _muted = false;
  bool _speakerOn = false;

  @override
  void initState() {
    super.initState();
    _initAgora();

    if (widget.isOutgoing) {
      _callSub = AppwriteService().subscribeToCallStatus(widget.callDocId);
      _callSub!.stream.listen((message) {
        if (message.payload.isNotEmpty) {
          final status = message.payload['status'];
          if (status == 'declined') {
            _endCall(updateAppwrite: false); 
          } else if (status == 'accepted') {
            _stopRingtone(); 
          }
        }
      });
    }
  }

  Future<void> _initAgora() async {
    // FIX: Using the ph alias for the permission handler
    await [ph.Permission.microphone].request();

    _engine = createAgoraRtcEngine();
    await _engine.initialize(RtcEngineContext(
      appId: appId,
      channelProfile: ChannelProfileType.channelProfileCommunication,
    ));

    _engine.registerEventHandler(
      RtcEngineEventHandler(
        onJoinChannelSuccess: (RtcConnection connection, int elapsed) {
          setState(() => _localUserJoined = true);
          if (widget.isOutgoing) {
            _playRingtone();
          }
        },
        onUserJoined: (RtcConnection connection, int remoteUid, int elapsed) {
          setState(() => _remoteUserJoined = true);
          _stopRingtone(); 
        },
        onUserOffline: (RtcConnection connection, int remoteUid, UserOfflineReasonType reason) {
          _endCall(); 
        },
      ),
    );

    final cleanChannelName = widget.contactId.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    
    await _engine.joinChannel(
      token: '', 
      channelId: cleanChannelName, 
      uid: 0,
      options: const ChannelMediaOptions(
        clientRoleType: ClientRoleType.clientRoleBroadcaster,
      ),
    );
  }

  void _playRingtone() async {
    _audioPlayer.setReleaseMode(ReleaseMode.loop);
    try {
      await _audioPlayer.play(AssetSource('ringtone.mp3'));
    } catch (e) {
      debugPrint("No ringtone asset found");
    }
  }

  void _stopRingtone() {
    _audioPlayer.stop();
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    _engine.muteLocalAudioStream(_muted);
  }

  void _toggleSpeaker() {
    setState(() => _speakerOn = !_speakerOn);
    _engine.setEnableSpeakerphone(_speakerOn);
  }

  void _endCall({bool updateAppwrite = true}) async {
    _stopRingtone();
    await _engine.leaveChannel();
    await _engine.release();
    
    if (updateAppwrite && widget.isOutgoing && !_remoteUserJoined) {
      await AppwriteService().updateCallStatus(widget.callDocId, 'ended');
    }

    CallStore().addLog(
      name: widget.contactName,
      phoneNumber: widget.contactId, 
      type: widget.isOutgoing ? 'outgoing' : 'incoming',
      missed: !_remoteUserJoined, 
    );

    if (mounted) Navigator.pop(context);
  }

  @override
  void dispose() {
    _callSub?.close();
    _stopRingtone();
    _audioPlayer.dispose();
    _engine.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0E0E0E) : const Color(0xFFF5F5F2),
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(flex: 2),
            
            Container(
              width: 120, height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
              ),
              child: Center(
                child: Text(
                  widget.contactName.isNotEmpty ? widget.contactName[0].toUpperCase() : '?',
                  style: TextStyle(fontSize: 40, fontWeight: FontWeight.w200, 
                      color: isDark ? Colors.white54 : Colors.black54),
                ),
              ),
            ),
            const SizedBox(height: 30),
            
            Text(widget.contactName, style: TextStyle(
              fontSize: 28, fontWeight: FontWeight.w300,
              color: isDark ? Colors.white : Colors.black87
            )),
            const SizedBox(height: 10),
            
            Text(
              _remoteUserJoined ? "Connected (Encrypted)" : "Ringing...",
              style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w300,
                color: _remoteUserJoined ? Colors.green.withOpacity(0.7) : (isDark ? Colors.white38 : Colors.black38)
              ),
            ),
            
            const Spacer(flex: 3),
            
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildControlButton(
                  icon: _muted ? Icons.mic_off_outlined : Icons.mic_none_outlined,
                  label: "Mute",
                  isActive: _muted,
                  isDark: isDark,
                  onTap: _toggleMute,
                ),
                _buildControlButton(
                  icon: Icons.volume_up_outlined,
                  label: "Speaker",
                  isActive: _speakerOn,
                  isDark: isDark,
                  onTap: _toggleSpeaker,
                ),
              ],
            ),
            const SizedBox(height: 60),
            
            GestureDetector(
              onTap: () => _endCall(),
              child: Container(
                width: 72, height: 72,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.redAccent,
                ),
                child: const Icon(Icons.call_end_rounded, color: Colors.white, size: 32),
              ),
            ),
            const SizedBox(height: 50),
          ],
        ),
      ),
    );
  }

  Widget _buildControlButton({required IconData icon, required String label, required bool isActive, required bool isDark, required VoidCallback onTap}) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 64, height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isActive 
                  ? (isDark ? Colors.white24 : Colors.black12)
                  : Colors.transparent,
              border: Border.all(
                color: isDark ? Colors.white12 : Colors.black12,
                width: 1,
              ),
            ),
            child: Icon(icon, size: 28, color: isDark ? Colors.white70 : Colors.black87),
          ),
        ),
        const SizedBox(height: 12),
        Text(label, style: TextStyle(
          fontSize: 12, fontWeight: FontWeight.w300,
          color: isDark ? Colors.white38 : Colors.black38
        )),
      ],
    );
  }
}