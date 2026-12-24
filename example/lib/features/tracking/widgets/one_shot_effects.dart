import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

// Effects that play once for an event and then stop. Nothing here loops, so a screen where nothing happens draws nothing.

/// Fires a one-shot effect.
class EffectTrigger extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// One ring that grows from the middle of the screen, where the map keeps the position.
class Shockwave extends StatefulWidget {
  const Shockwave({required this.trigger, super.key});

  final EffectTrigger trigger;

  @override
  State<Shockwave> createState() => _ShockwaveState();
}

class _ShockwaveState extends State<Shockwave>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void initState() {
    super.initState();
    widget.trigger.addListener(_play);
  }

  @override
  void dispose() {
    widget.trigger.removeListener(_play);
    _controller.dispose();
    super.dispose();
  }

  void _play() {
    if (!MediaQuery.disableAnimationsOf(context)) _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _RingPainter(_controller),
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (!progress.isAnimating) return;
    final t = Curves.easeOutCubic.transform(progress.value);
    canvas.drawCircle(
      size.center(Offset.zero),
      20 + t * size.shortestSide * 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14 * (1 - t) + 2
        ..color = AppColors.electricBlue.withValues(alpha: 1 - t),
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

/// Lets [child] pop once when the last waiting point has been uploaded.
class PopWhenSynced extends StatefulWidget {
  const PopWhenSynced({
    required this.waiting,
    required this.uploads,
    required this.child,
    super.key,
  });

  final ValueListenable<int> waiting;
  final ValueListenable<bool> uploads;
  final Widget child;

  @override
  State<PopWhenSynced> createState() => _PopWhenSyncedState();
}

class _PopWhenSyncedState extends State<PopWhenSynced>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
  );
  late final _scale = TweenSequence([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.25,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 40,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.25,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 60,
    ),
  ]).animate(_controller);
  late int _before;

  @override
  void initState() {
    super.initState();
    _before = widget.waiting.value;
    widget.waiting.addListener(_onChange);
  }

  @override
  void dispose() {
    widget.waiting.removeListener(_onChange);
    _controller.dispose();
    super.dispose();
  }

  void _onChange() {
    final now = widget.waiting.value;
    final synced = _before > 0 && now == 0 && widget.uploads.value;
    _before = now;
    if (synced && !MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}
