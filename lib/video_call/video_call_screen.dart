import 'package:flutter/material.dart';

// ─────────────────────────────────────────
// VIDEO CALL SCREEN — Placeholder
// Replace body with real implementation
// ─────────────────────────────────────────
class VideoCallScreen extends StatelessWidget {
  const VideoCallScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              size: 18,
              color: isDark ? Colors.white54 : Colors.black45),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('VIDEO CALL',
            style: TextStyle(
                fontSize: 11,
                letterSpacing: 4,
                fontWeight: FontWeight.w300,
                color: isDark ? Colors.white54 : Colors.black45)),
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.videocam_outlined,
                size: 36,
                color: isDark ? Colors.white12 : Colors.black12),
            const SizedBox(height: 16),
            Text('Coming soon',
                style: TextStyle(
                    fontSize: 13,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w200,
                    color: isDark ? Colors.white24 : Colors.black26)),
          ],
        ),
      ),
    );
  }
}
