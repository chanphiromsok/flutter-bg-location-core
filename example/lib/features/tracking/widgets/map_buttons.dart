import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Clear, settings, and "my location", above the dock on the right.
class MapButtons extends StatelessWidget {
  const MapButtons({
    required this.following,
    required this.onLocate,
    required this.onSettings,
    this.onClear,
    super.key,
  });

  final ValueListenable<bool> following;
  final VoidCallback onLocate;
  final VoidCallback onSettings;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (onClear case final onClear?) ...[
        _RoundButton(
          icon: Icons.delete_outline_rounded,
          color: AppColors.hotCoral,
          tooltip: 'Clear trail',
          onTap: onClear,
        ),
        const SizedBox(height: 10),
      ],
      _RoundButton(
        icon: Icons.tune_rounded,
        color: AppColors.darkInk,
        tooltip: 'Settings',
        onTap: onSettings,
      ),
      const SizedBox(height: 10),
      ValueListenableBuilder(
        valueListenable: following,
        builder: (_, on, _) => _RoundButton(
          icon: on
              ? Icons.my_location_rounded
              : Icons.location_searching_rounded,
          color: on ? AppColors.electricBlue : AppColors.darkInk,
          tooltip: 'My location',
          onTap: onLocate,
        ),
      ),
    ],
  );
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: [BoxShadow(color: AppColors.darkInk, offset: Offset(0, 4))],
    ),
    child: IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon, color: color, size: 24),
      style: IconButton.styleFrom(
        backgroundColor: Colors.white,
        fixedSize: const Size.square(50),
        side: const BorderSide(color: AppColors.darkInk, width: 3),
      ),
    ),
  );
}
