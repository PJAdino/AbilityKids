import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'motion.dart';

/// Gentle side-to-side wobble, played each time [trigger] changes.
/// Used for "not that one": soft and short, never alarming.
class Shake extends StatefulWidget {
  const Shake({super.key, required this.trigger, required this.child});

  final int trigger;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger && MotionScope.amplitude(context) > 0) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amp = 10 * MotionScope.amplitude(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = _c.value;
        final dx = sin(t * pi * 5) * amp * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}

/// Glowing ring + soft breathing scale while [active]: "look here".
/// With motion off the ring still shows, so the hint never depends on animation.
class Pulse extends StatefulWidget {
  const Pulse({super.key, required this.active, required this.child, this.color = AkColors.sunshine, this.radius = AkSizes.radius});

  final bool active;
  final Widget child;
  final Color color;
  final double radius;

  @override
  State<Pulse> createState() => _PulseState();
}

class _PulseState extends State<Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(Pulse old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) _c.repeat(reverse: true);
    if (!widget.active) _c.stop();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amp = MotionScope.amplitude(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = widget.active ? Curves.easeInOut.transform(_c.value) : 0.0;
        return Transform.scale(
          scale: 1 + 0.07 * t * amp,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(widget.radius + 6),
              boxShadow: widget.active
                  ? [BoxShadow(color: widget.color.withValues(alpha: 0.55 + 0.35 * t), blurRadius: 14 + 12 * t, spreadRadius: 4 + 4 * t)]
                  : const [],
            ),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// Springs a widget in from smaller when it first appears (or its key changes).
class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.child, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    final dur = MotionScope.duration(context, const Duration(milliseconds: 520));
    if (dur == Duration.zero) return child;
    final total = dur + delay;
    final start = delay.inMicroseconds / total.inMicroseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      builder: (context, v, child) {
        final t = v <= start ? 0.0 : Curves.elasticOut.transform((v - start) / (1 - start));
        final amp = MotionScope.amplitude(context);
        return Opacity(
          opacity: (v <= start ? 0.0 : ((v - start) / (1 - start) * 3)).clamp(0.0, 1.0),
          child: Transform.scale(scale: 1 - (1 - t) * 0.5 * amp, child: child),
        );
      },
      child: child,
    );
  }
}

/// A hand that glides in and taps twice on whatever it's laid over: the
/// demonstration step of the help ladder. Laid inside the target's Stack.
class DemoHand extends StatefulWidget {
  const DemoHand({super.key, this.size = 72});

  final double size;

  @override
  State<DemoHand> createState() => _DemoHandState();
}

class _DemoHandState extends State<DemoHand> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final amp = MotionScope.amplitude(context);
    // The hand sits on the card's top edge with its finger pointing down into
    // the picture, so the picture itself stays visible.
    Widget place(Widget child) =>
        Align(alignment: const Alignment(0.45, -1), child: FractionalTranslation(translation: const Offset(0, -0.4), child: child));
    final hand = Image.asset('assets/ui/hand_pointing.png', width: widget.size, height: widget.size);
    if (amp == 0) return IgnorePointer(child: place(hand));
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) {
          final t = _c.value;
          // 0–0.35 glide in from below; then two taps; then rest.
          final glide = Curves.easeOutCubic.transform((t / 0.35).clamp(0.0, 1.0));
          final tap = t < 0.35 ? 0.0 : max(0.0, sin((t - 0.35) / 0.4 * 2 * pi * 2)) * (t < 0.75 ? 1 : 0);
          return Opacity(
            opacity: glide,
            child: Transform.translate(
              offset: Offset((1 - glide) * 60 * amp, -(1 - glide) * 70 * amp + tap * 12 * amp),
              child: Transform.scale(scale: 1 - tap * 0.12 * amp, child: child),
            ),
          );
        },
        child: place(hand),
      ),
    );
  }
}

/// Colourful paper confetti for celebrations. Plays once; nothing with motion off.
class Confetti extends StatefulWidget {
  const Confetti({super.key, this.pieces = 60});

  final int pieces;

  @override
  State<Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2200))..forward();
  late final List<_Piece> _pieces;

  @override
  void initState() {
    super.initState();
    final r = Random();
    _pieces = List.generate(widget.pieces, (_) {
      return _Piece(
        x: r.nextDouble(),
        delay: r.nextDouble() * 0.25,
        speed: 0.75 + r.nextDouble() * 0.6,
        drift: (r.nextDouble() - 0.5) * 0.25,
        spin: (r.nextDouble() - 0.5) * 14,
        size: 7 + r.nextDouble() * 9,
        color: AkColors.accents[r.nextInt(AkColors.accents.length)],
        round: r.nextBool(),
      );
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final level = MotionScope.amplitude(context);
    if (level == 0) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.infinite,
          painter: _ConfettiPainter(_c, level < 1 ? _pieces.take(_pieces.length ~/ 3).toList() : _pieces, spin: level == 1),
        ),
      ),
    );
  }
}

class _Piece {
  const _Piece({required this.x, required this.delay, required this.speed, required this.drift, required this.spin, required this.size, required this.color, required this.round});
  final double x, delay, speed, drift, spin, size;
  final Color color;
  final bool round;
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.anim, this.pieces, {required this.spin}) : super(repaint: anim);

  final Animation<double> anim;
  final List<_Piece> pieces;
  final bool spin;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in pieces) {
      final t = ((anim.value - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
      if (t == 0) continue;
      final y = -20 + t * p.speed * (size.height + 60);
      final x = (p.x + p.drift * t + sin(t * 8 + p.x * 10) * 0.02) * size.width;
      paint.color = p.color.withValues(alpha: t > 0.85 ? (1 - t) / 0.15 : 1);
      canvas.save();
      canvas.translate(x, y);
      if (spin) canvas.rotate(t * p.spin);
      if (p.round) {
        canvas.drawCircle(Offset.zero, p.size / 2.4, paint);
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55), const Radius.circular(2)),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => false;
}

/// A small, stable tilt per id (±1.5°) so grids look hand-placed rather than machine-perfect.
double wobbleFor(String id) {
  final h = id.codeUnits.fold<int>(7, (a, c) => (a * 31 + c) & 0xffff);
  return ((h % 7) - 3) * 0.5 * pi / 180;
}
