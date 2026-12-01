import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/content/models.dart';

/// Hand-drawn-style landscape behind each world, painted in code: soft sky,
/// sun, clouds and rolling hills, with a flat-topped acacia on the savanna.
/// Colours stay pale so the picture cards in front are what stands out.
enum Scene {
  savanna(Color(0xFFDDF1FB), Color(0xFFFFF4D9), [Color(0xFFE9D88F), Color(0xFFD8C46E), Color(0xFFC9B35B)], acacia: true),
  town(Color(0xFFE3F0FF), Color(0xFFFFF1E6), [Color(0xFFBFE3A8), Color(0xFFA6D58C), Color(0xFFF2C9A8)]),
  meadow(Color(0xFFE8F6FF), Color(0xFFFFF8EC), [Color(0xFFC8EBB0), Color(0xFFAEDD92), Color(0xFF97CF7C)]),
  talk(Color(0xFFF0E9FF), Color(0xFFFFF5EE), [Color(0xFFD9CCF7), Color(0xFFC8B7F0), Color(0xFFB7A3E8)]);

  const Scene(this.skyTop, this.skyBottom, this.hills, {this.acacia = false});

  final Color skyTop;
  final Color skyBottom;
  final List<Color> hills;
  final bool acacia;

  static Scene forEnvironment(Environment env) => switch (env) {
        Environment.animalVillage => savanna,
        Environment.dailyLifeTown => town,
        Environment.numberGarden => meadow,
        Environment.talkBoard => talk,
      };
}

class SceneBackground extends StatelessWidget {
  const SceneBackground({super.key, required this.scene, required this.child});

  final Scene scene;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _ScenePainter(scene), child: child);
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene);

  final Scene scene;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final sky = Rect.fromLTWH(0, 0, w, h);
    canvas.drawRect(
      sky,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [scene.skyTop, scene.skyBottom]).createShader(sky),
    );

    // Sun with a soft halo, top right.
    final sun = Offset(w * 0.86, h * 0.07);
    canvas.drawCircle(sun, w * 0.16, Paint()..color = AkColors.sunshine.withValues(alpha: 0.18));
    canvas.drawCircle(sun, w * 0.1, Paint()..color = AkColors.sunshine.withValues(alpha: 0.55));

    // Clouds: clusters of circles.
    _cloud(canvas, Offset(w * 0.18, h * 0.06), w * 0.07);
    _cloud(canvas, Offset(w * 0.58, h * 0.13), w * 0.05);

    // Hills from back to front, each a smooth wave hugging the bottom.
    final bands = [0.80, 0.86, 0.92];
    for (var i = 0; i < scene.hills.length; i++) {
      final top = h * bands[i];
      final amp = h * (0.035 - i * 0.008);
      final phase = i * 1.7;
      final path = Path()..moveTo(0, h);
      path.lineTo(0, top + sin(phase) * amp);
      const steps = 24;
      for (var s = 1; s <= steps; s++) {
        final x = w * s / steps;
        final y = top + sin(phase + s / steps * pi * (1.6 + i * 0.4)) * amp;
        path.lineTo(x, y);
      }
      path
        ..lineTo(w, h)
        ..close();
      canvas.drawPath(path, Paint()..color = scene.hills[i]);
      if (i == 0 && scene.acacia) _acacia(canvas, Offset(w * 0.14, top + sin(phase + 0.14 * pi * 1.6) * amp), h * 0.11);
    }
  }

  void _cloud(Canvas canvas, Offset c, double r) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.85);
    canvas.drawCircle(c, r, p);
    canvas.drawCircle(c + Offset(r * 0.9, r * 0.25), r * 0.75, p);
    canvas.drawCircle(c + Offset(-r * 0.9, r * 0.3), r * 0.65, p);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: c + Offset(0, r * 0.55), width: r * 3.2, height: r * 0.8), Radius.circular(r * 0.4)), p);
  }

  /// Flat-topped acacia silhouette, the classic East African savanna tree.
  void _acacia(Canvas canvas, Offset base, double height) {
    final p = Paint()..color = const Color(0xFF9C8A4A);
    final trunk = Path()
      ..moveTo(base.dx - height * 0.04, base.dy)
      ..quadraticBezierTo(base.dx - height * 0.02, base.dy - height * 0.5, base.dx - height * 0.18, base.dy - height * 0.82)
      ..lineTo(base.dx - height * 0.12, base.dy - height * 0.84)
      ..quadraticBezierTo(base.dx + height * 0.02, base.dy - height * 0.6, base.dx + height * 0.2, base.dy - height * 0.86)
      ..lineTo(base.dx + height * 0.26, base.dy - height * 0.84)
      ..quadraticBezierTo(base.dx + height * 0.04, base.dy - height * 0.45, base.dx + height * 0.05, base.dy)
      ..close();
    canvas.drawPath(trunk, p);
    final canopy = Paint()..color = const Color(0xFF8DA35A);
    canvas.drawOval(Rect.fromCenter(center: base + Offset(0, -height * 0.92), width: height * 1.3, height: height * 0.28), canopy);
    canvas.drawOval(Rect.fromCenter(center: base + Offset(height * 0.2, -height * 1.0), width: height * 0.8, height: height * 0.2), canopy);
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene;
}
