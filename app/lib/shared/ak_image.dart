import 'package:material_ui/material_ui.dart';

import '../data/content/content_repository.dart';

/// Content image that never crashes: if the file is missing (e.g. art not
/// delivered yet) it shows a soft placeholder with the label instead.
class AkImage extends StatelessWidget {
  const AkImage(this.path, {super.key, required this.label, this.size});

  final String path;
  final String label;
  final double? size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: label,
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: Image.asset(
          ContentRepository.media(path),
          fit: BoxFit.contain,
          excludeFromSemantics: true,
          errorBuilder: (context, _, _) => _Placeholder(label: label),
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: FittedBox(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onPrimaryContainer, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}
