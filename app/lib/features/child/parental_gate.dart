import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';

/// Grown-ups only (docs/01 §3.3): press and hold for 2 seconds, then answer a
/// multiplication on a number pad. Keeps toddlers out of settings without a
/// password, and works offline. Returns true when a grown-up got through.
Future<bool> showParentalGate(BuildContext context, {Random? random}) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _GateDialog(random: random ?? Random()),
  );
  return ok ?? false;
}

class _GateDialog extends StatefulWidget {
  const _GateDialog({required this.random});

  final Random random;

  @override
  State<_GateDialog> createState() => _GateDialogState();
}

class _GateDialogState extends State<_GateDialog> with SingleTickerProviderStateMixin {
  late final _hold = AnimationController(vsync: this, duration: const Duration(seconds: 2))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _held = true);
    });
  bool _held = false;
  late int _a, _b;
  String _answer = '';
  bool _wrong = false;

  @override
  void initState() {
    super.initState();
    _newQuestion();
  }

  void _newQuestion() {
    _a = 3 + widget.random.nextInt(7);
    _b = 3 + widget.random.nextInt(7);
    _answer = '';
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _key(String k) {
    setState(() {
      _wrong = false;
      if (k == '<') {
        if (_answer.isNotEmpty) _answer = _answer.substring(0, _answer.length - 1);
      } else if (_answer.length < 3) {
        _answer += k;
      }
    });
  }

  void _check() {
    if (int.tryParse(_answer) == _a * _b) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _wrong = true;
        _newQuestion();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Dialog(
      backgroundColor: AkColors.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                key: const ValueKey('gate-close'),
                tooltip: 'Close',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ),
            Image.asset('assets/ui/locked.png', width: 64, height: 64),
            const SizedBox(height: 8),
            Text('Grown-ups only', style: text.headlineSmall),
            const SizedBox(height: 16),
            if (!_held) ...[
              Text('Press and hold the button', style: text.bodyLarge, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              GestureDetector(
                key: const ValueKey('gate-hold'),
                onTapDown: (_) => _hold.forward(from: 0),
                onTapUp: (_) => _hold.isCompleted ? null : _hold.reverse(),
                onTapCancel: () => _hold.isCompleted ? null : _hold.reverse(),
                child: AnimatedBuilder(
                  animation: _hold,
                  builder: (context, _) => SizedBox.square(
                    dimension: 110,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox.square(
                          dimension: 110,
                          child: CircularProgressIndicator(
                            value: _hold.value,
                            strokeWidth: 10,
                            backgroundColor: AkColors.sky.withValues(alpha: 0.2),
                            color: AkColors.sky,
                          ),
                        ),
                        const Icon(Icons.fingerprint_rounded, size: 56, color: AkColors.ink),
                      ],
                    ),
                  ),
                ),
              ),
            ] else ...[
              Text('What is $_a × $_b?', key: const ValueKey('gate-question'), style: text.titleLarge),
              const SizedBox(height: 8),
              Container(
                width: 140,
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _wrong ? AkColors.coral : const Color(0xFFEADBC8), width: 2),
                ),
                child: Text(_answer.isEmpty ? ' ' : _answer, textAlign: TextAlign.center, style: text.headlineMedium),
              ),
              if (_wrong) Text('Not quite. Try this one.', style: text.bodyMedium!.copyWith(color: AkColors.inkSoft)),
              const SizedBox(height: 12),
              for (final row in const [
                ['1', '2', '3'],
                ['4', '5', '6'],
                ['7', '8', '9'],
                ['<', '0', 'OK'],
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final k in row)
                      Padding(
                        padding: const EdgeInsets.all(4),
                        child: SizedBox(
                          width: 64,
                          height: 52,
                          child: FilledButton.tonal(
                            key: ValueKey('gate-key-$k'),
                            style: FilledButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(64, 52)),
                            onPressed: k == 'OK' ? (_answer.isEmpty ? null : _check) : () => _key(k),
                            child: k == '<' ? const Icon(Icons.backspace_outlined) : Text(k),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}
