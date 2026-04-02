import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen>
    with SingleTickerProviderStateMixin {
  String input = '';
  final String correctCode = '150606';
  bool _shake = false;
  bool _wrongAttempt = false;
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    // Force status bar to match
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ));
    _shakeController = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400));
    _shakeAnimation = Tween<double>(begin: 0, end: 10).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticIn));
    _shakeController.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _shakeController.reset();
        setState(() { input = ''; _shake = false; _wrongAttempt = false; });
      }
    });
  }

  @override
  void dispose() { _shakeController.dispose(); super.dispose(); }

  void _handlePress(String char) {
    if (input.length >= 6) return;
    HapticFeedback.lightImpact();
    setState(() => input += char);
    if (input.length == 6) {
      if (input == correctCode) {
        HapticFeedback.mediumImpact();
        widget.onUnlocked();
      } else {
        HapticFeedback.heavyImpact();
        setState(() { _shake = true; _wrongAttempt = true; });
        _shakeController.forward();
      }
    }
  }

  void _handleDelete() {
    if (input.isNotEmpty) {
      HapticFeedback.selectionClick();
      setState(() => input = input.substring(0, input.length - 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Use a plain black background — no scaffold background colour
    // so there is no yellow debug banner interference
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F2);
    final textColor = isDark ? Colors.white70 : Colors.black87;
    final subtleColor = isDark ? Colors.white12 : Colors.black12;
    final filledColor = isDark ? Colors.white : Colors.black87;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: isDark
          ? SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent)
          : SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: bg,
        // Remove the debug banner completely
        body: SafeArea(
          child: Column(children: [
            const Spacer(flex: 2),

            // Lock icon
            Icon(Icons.lock_outline_rounded, size: 26,
                color: isDark ? Colors.white24 : Colors.black26),
            const SizedBox(height: 24),

            // Title
            Text('PRIVATE SPACE', style: TextStyle(
              fontSize: 11, letterSpacing: 7,
              fontWeight: FontWeight.w300,
              color: isDark ? Colors.white30 : Colors.black38,
            )),
            const SizedBox(height: 10),

            // Wrong attempt hint
            AnimatedOpacity(
              opacity: _wrongAttempt ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 200),
              child: Text('Incorrect PIN', style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w300,
                color: Colors.red.withOpacity(0.6),
              )),
            ),

            const SizedBox(height: 28),

            // PIN dots with shake
            AnimatedBuilder(
              animation: _shakeAnimation,
              builder: (context, child) {
                final offset = _shake
                    ? (_shakeController.value < 0.5
                        ? _shakeAnimation.value
                        : -_shakeAnimation.value)
                    : 0.0;
                return Transform.translate(
                    offset: Offset(offset, 0), child: child);
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(6, (i) {
                  final filled = i < input.length;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsets.symmetric(horizontal: 10),
                    width: filled ? 12 : 10,
                    height: filled ? 12 : 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _wrongAttempt
                          ? Colors.red.withOpacity(0.5)
                          : (filled ? filledColor : Colors.transparent),
                      border: Border.all(
                        color: _wrongAttempt
                            ? Colors.red.withOpacity(0.4)
                            : (filled ? filledColor : subtleColor),
                        width: 1,
                      ),
                    ),
                  );
                }),
              ),
            ),

            const Spacer(flex: 2),

            // Numpad
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 56),
              child: Column(children: [
                for (final row in [
                  ['1', '2', '3'],
                  ['4', '5', '6'],
                  ['7', '8', '9'],
                  ['', '0', '⌫'],
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: row.map((key) {
                        if (key.isEmpty) return const SizedBox(width: 76);
                        return _PadKey(
                          label: key,
                          textColor: textColor,
                          onTap: () => key == '⌫' ? _handleDelete() : _handlePress(key),
                        );
                      }).toList(),
                    ),
                  ),
              ]),
            ),

            const SizedBox(height: 40),
          ]),
        ),
      ),
    );
  }
}

class _PadKey extends StatelessWidget {
  final String label;
  final Color textColor;
  final VoidCallback onTap;
  const _PadKey({required this.label, required this.textColor, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(38),
        splashColor: Colors.grey.withOpacity(0.1),
        highlightColor: Colors.grey.withOpacity(0.05),
        child: SizedBox(
          width: 76, height: 76,
          child: Center(
            child: label == '⌫'
                ? Icon(Icons.backspace_outlined, size: 20,
                    color: textColor.withOpacity(0.45))
                : Text(label, style: TextStyle(
                    fontSize: 28, fontWeight: FontWeight.w200,
                    color: textColor)),
          ),
        ),
      ),
    );
  }
}
