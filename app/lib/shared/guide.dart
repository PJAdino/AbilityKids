import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'ak_image.dart';
import 'motion.dart';

/// Tembo the elephant, the child's guide. Breathes gently while idle and hops
/// for joy each time [cheer] changes. Tapping repeats the current instruction.
class GuideBuddy extends StatefulWidget {
  const GuideBuddy({super.key, this.size = 84, this.cheer = 0, this.onTap});

  final double size;
  final int cheer;
  final VoidCallback? onTap;

  @override
  State<GuideBuddy> createState() => _GuideBuddyState();
}

class _GuideBuddyState extends State<GuideBuddy> with TickerProviderStateMixin {
  late final _idle = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..repeat(reverse: true);
  late final _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));

  @override
  void didUpdateWidget(GuideBuddy old) {
    super.didUpdateWidget(old);
    if (widget.cheer != old.cheer && MotionScope.amplitude(context) > 0) _hop.forward(from: 0);
  }

  @override
  void dispose() {
    _idle.dispose();
    _hop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amp = MotionScope.amplitude(context);
    final s = widget.size;
    return Semantics(
      button: widget.onTap != null,
      label: 'Tembo the elephant. Tap to hear again.',
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedBuilder(
          animation: Listenable.merge([_idle, _hop]),
          builder: (context, child) {
            final breathe = amp == 0 ? 0.0 : Curves.easeInOut.transform(_idle.value) * 0.035 * amp;
            final h = _hop.value;
            final lift = sin(h * pi) * s * 0.28 * amp;
            final wiggle = sin(h * pi * 4) * (1 - h) * 0.14 * amp;
            return Transform.translate(
              offset: Offset(0, -lift),
              child: Transform.rotate(angle: wiggle, child: Transform.scale(scaleY: 1 + breathe, scaleX: 1 - breathe / 2, alignment: Alignment.bottomCenter, child: child)),
            );
          },
          child: SizedBox.square(
            dimension: s,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Sunny disc behind Tembo, slightly off-centre like a sticker.
                Positioned(
                  left: s * 0.04,
                  top: s * 0.08,
                  child: Container(
                    width: s * 0.92,
                    height: s * 0.92,
                    decoration: BoxDecoration(
                      color: AkColors.sunshine,
                      shape: BoxShape.circle,
                      border: Border.all(color: AkColors.shade(AkColors.sunshine, 0.12), width: 3),
                    ),
                  ),
                ),
                AkImage('images/animals/elephant.png', label: 'Tembo', size: s * 0.84),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What Tembo is saying, shown as a speech bubble (for children who rely on
/// visuals, and for the grown-up). Tap the speaker to hear it again.
class SpeechBubble extends StatelessWidget {
  const SpeechBubble({super.key, required this.text, this.onReplay, this.visible = true});

  final String text;
  final VoidCallback? onReplay;

  /// False when instructions are audio-only: the bubble keeps its size but shows just the speaker.
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.headlineSmall;
    return CustomPaint(
      painter: _BubblePainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(30, 12, 12, 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: AnimatedSwitcher(
                duration: MotionScope.duration(context, const Duration(milliseconds: 250)),
                child: Text(visible ? text : '', key: ValueKey(text), style: style),
              ),
            ),
            if (onReplay != null) ...[
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: 'Hear it again',
                child: GestureDetector(
                  onTap: onReplay,
                  child: Container(
                    width: 52,
                    height: 52,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: AkColors.sky.withValues(alpha: 0.18), shape: BoxShape.circle),
                    child: Image.asset('assets/ui/speaker.png'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const tail = 18.0;
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(tail, 0, size.width - tail, size.height), const Radius.circular(26));
    final path = Path()
      ..addRRect(body)
      ..moveTo(tail + 2, size.height * 0.42)
      ..quadraticBezierTo(4, size.height * 0.55, 0, size.height * 0.72)
      ..quadraticBezierTo(tail * 0.9, size.height * 0.66, tail + 6, size.height * 0.62)
      ..close();
    canvas.drawPath(path.shift(const Offset(0, 4)), Paint()..color = const Color(0x1A3B2A1E));
    canvas.drawPath(path, Paint()..color = AkColors.card);
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFFEADBC8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_BubblePainter oldDelegate) => false;
}
