import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import 'ak_image.dart';
import 'effects.dart';
import 'squishy.dart';

/// A big tappable picture card: cream face, thick accent border, a 3D lip,
/// and a slight hand-placed tilt. Children's main touch target.
class PictureTile extends StatelessWidget {
  const PictureTile({
    super.key,
    required this.id,
    required this.image,
    required this.label,
    required this.size,
    this.accent = AkColors.sky,
    this.onTap,
    this.dimmed = false,
    this.showLabel = true,
    this.tilt = true,
  });

  final String id;
  final String image;
  final String label;
  final double size;
  final Color accent;
  final VoidCallback? onTap;

  /// Faded after a wrong tap: still tappable, just quieter.
  final bool dimmed;
  final bool showLabel;
  final bool tilt;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.titleMedium!.copyWith(fontSize: (size * 0.12).clamp(15, 24));
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 250),
      opacity: dimmed ? 0.45 : 1,
      child: Transform.rotate(
        angle: tilt ? wobbleFor(id) : 0,
        child: SizedBox(
          width: size,
          child: Squishy(
            onTap: onTap,
            semanticLabel: label,
            color: AkColors.card,
            borderColor: accent,
            lipColor: AkColors.shade(accent, 0.18),
            borderWidth: 5,
            padding: EdgeInsets.fromLTRB(size * 0.1, size * 0.08, size * 0.1, showLabel ? size * 0.04 : size * 0.1),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AkImage(image, label: label, size: size * (showLabel ? 0.62 : 0.7)),
                if (showLabel)
                  Text(label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: labelStyle.copyWith(height: 1.05)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
