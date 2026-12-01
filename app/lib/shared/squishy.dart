import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'motion.dart';

/// A chunky, toy-like button: a coloured face sitting on a darker "lip".
/// Pressing pushes the face down onto the lip and squashes it slightly, so it
/// feels physical. Works with motion off (the face still moves down, just instantly).
class Squishy extends StatefulWidget {
  const Squishy({
    super.key,
    required this.child,
    this.onTap,
    this.color = AkColors.card,
    this.lipColor,
    this.borderColor,
    this.borderWidth = 0,
    this.radius = AkSizes.radius,
    this.lip = AkSizes.lip,
    this.padding = EdgeInsets.zero,
    this.semanticLabel,
  });

  final Widget child;
  final VoidCallback? onTap;
  final Color color;
  final Color? lipColor;
  final Color? borderColor;
  final double borderWidth;
  final double radius;
  final double lip;
  final EdgeInsets padding;
  final String? semanticLabel;

  @override
  State<Squishy> createState() => _SquishyState();
}

class _SquishyState extends State<Squishy> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final lipColor = widget.lipColor ?? AkColors.shade(widget.borderColor ?? widget.color, 0.25);
    final dur = MotionScope.duration(context, const Duration(milliseconds: 90));
    final squash = MotionScope.amplitude(context) * 0.03;
    final radius = BorderRadius.circular(widget.radius);
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onTap: widget.onTap,
        child: Padding(
          padding: EdgeInsets.only(top: widget.lip),
          child: Stack(
            clipBehavior: Clip.none,
            // Passthrough: the face fills the width it's given, so the lip only shows underneath.
            fit: StackFit.passthrough,
            children: [
              // The lip: same shape, darker, sitting lower.
              Positioned.fill(
                child: DecoratedBox(decoration: BoxDecoration(color: lipColor, borderRadius: radius)),
              ),
              AnimatedContainer(
                duration: dur,
                curve: Curves.easeOut,
                transform: Matrix4.translationValues(0, _down ? -widget.lip * 0.25 : -widget.lip, 0)
                  ..scaleByDouble(1 + (_down ? squash : 0), 1 - (_down ? squash : 0), 1, 1),
                transformAlignment: Alignment.bottomCenter,
                padding: widget.padding,
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: radius,
                  border: widget.borderWidth > 0
                      ? Border.all(color: widget.borderColor ?? lipColor, width: widget.borderWidth)
                      : null,
                ),
                child: widget.child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
