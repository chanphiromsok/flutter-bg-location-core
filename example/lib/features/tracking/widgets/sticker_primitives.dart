import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// A tilted sticker: thick white edge and a hard comic shadow. Without blur the shadow is one cheap shape.
class Sticker extends StatelessWidget {
  const Sticker({
    required this.color,
    required this.angle,
    required this.child,
    this.radius = 16,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    super.key,
  });

  final Color color;
  final double angle;
  final double radius;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.all(Radius.circular(radius)),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [
          BoxShadow(color: AppColors.darkInk, offset: Offset(0, 4)),
        ],
      ),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// A [Sticker] with one line of text.
class StickerPill extends StatelessWidget {
  const StickerPill({
    required this.text,
    required this.bg,
    required this.fg,
    required this.angle,
    super.key,
  });

  final String text;
  final Color bg;
  final Color fg;
  final double angle;

  @override
  Widget build(BuildContext context) => Sticker(
    color: bg,
    angle: angle,
    child: Text(text, maxLines: 1, style: AppText.loud(15, fg)),
  );
}

/// The chunky main button: a black edge and a hard lip below, which goes in while it is pressed.
class TactileButton extends StatefulWidget {
  const TactileButton({
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
    super.key,
  });

  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  State<TactileButton> createState() => _TactileButtonState();
}

class _TactileButtonState extends State<TactileButton> {
  static const _lip = 5.0;
  bool _down = false;

  void _press(bool down) => setState(() => _down = down);

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onTapDown: (_) => _press(true),
      onTapUp: (_) => _press(false),
      onTapCancel: () => _press(false),
      child: Padding(
        padding: EdgeInsets.only(
          top: _down ? _lip : 0,
          bottom: _down ? 0 : _lip,
        ),
        child: Container(
          height: 60,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: widget.bg,
            borderRadius: const BorderRadius.all(Radius.circular(99)),
            border: Border.all(color: AppColors.darkInk, width: 3),
            boxShadow: _down
                ? null
                : const [
                    BoxShadow(
                      color: AppColors.darkInk,
                      offset: Offset(0, _lip),
                    ),
                  ],
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(widget.label, style: AppText.loud(22, widget.fg)),
          ),
        ),
      ),
    ),
  );
}
