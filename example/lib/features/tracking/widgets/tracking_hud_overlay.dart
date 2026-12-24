import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../state/tracking_hud_controller.dart';
import 'map_buttons.dart';
import 'one_shot_effects.dart';
import 'sticker_primitives.dart';

class TopHudBar extends StatelessWidget {
  const TopHudBar({
    required this.hud,
    required this.onToggleLowPower,
    super.key,
  });

  final TrackingHudController hud;
  final VoidCallback onToggleLowPower;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
        child: RepaintBoundary(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Wraps onto a second line when both stickers do not fit.
              Expanded(
                child: Wrap(
                  children: [
                    ListenableBuilder(
                      listenable: Listenable.merge([hud.phase, hud.activity]),
                      builder: (_, _) {
                        final (label, bg, fg) = switch (hud.phase.value) {
                          TrackingPhase.moving => (
                            _movingLabel(hud.activity.value),
                            AppColors.okGreen,
                            Colors.white,
                          ),
                          TrackingPhase.stationary => (
                            '💤 PARKED',
                            AppColors.neonLime,
                            AppColors.darkInk,
                          ),
                          TrackingPhase.disabled => (
                            '🛑 OFF',
                            AppColors.idleGrey,
                            Colors.white,
                          ),
                        };
                        return StickerPill(
                          text: label,
                          bg: bg,
                          fg: fg,
                          angle: -0.07,
                        );
                      },
                    ),
                    // Slapped on lower, over the edge of the first one.
                    Transform.translate(
                      offset: const Offset(-8, 16),
                      child: PopWhenSynced(
                        waiting: hud.storedPoints,
                        uploads: hud.uploads,
                        child: ListenableBuilder(
                          listenable: Listenable.merge([
                            hud.storedPoints,
                            hud.uploads,
                          ]),
                          builder: (_, _) => StickerPill(
                            text: _pointsLabel(
                              hud.storedPoints.value,
                              uploads: hud.uploads.value,
                            ),
                            bg: AppColors.electricBlue,
                            fg: Colors.white,
                            angle: 0.05,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _PowerBadge(power: hud.power, onTap: onToggleLowPower),
            ],
          ),
        ),
      ),
    ),
  );

  static String _movingLabel(String activity) => switch (activity) {
    'ON_FOOT' => '🚶 WALKING',
    'RUNNING' => '🏃 RUNNING',
    'ON_BICYCLE' => '🚴 CYCLING',
    'IN_VEHICLE' => '🛵 RIDING',
    _ => '🔥 ROLLING',
  };

  /// Without an upload address nothing is ever "synced": the points stay on the phone.
  static String _pointsLabel(int count, {required bool uploads}) {
    if (!uploads) return '📍 $count PTS';
    return count == 0 ? '☁️ SYNCED' : '☁️ $count QUEUED';
  }
}

/// Yellow in low power, and the other way round in high accuracy.
class _PowerBadge extends StatelessWidget {
  const _PowerBadge({required this.power, required this.onTap});

  final ValueListenable<({bool low, int seconds})> power;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: ValueListenableBuilder(
      valueListenable: power,
      builder: (_, power, _) => Semantics(
        enabled: true,
        toggled: power.low,
        label: 'Low power',
        child: StickerPill(
          text: '⚡ ${power.low ? 'LPM' : 'HIGH'} ${power.seconds}s',
          bg: power.low ? AppColors.stickerYellow : AppColors.darkInk,
          fg: power.low ? AppColors.darkInk : AppColors.stickerYellow,
          angle: 0.06,
        ),
      ),
    ),
  );
}

class BottomTelemetryDock extends StatelessWidget {
  const BottomTelemetryDock({
    required this.hud,
    required this.buttons,
    required this.onToggleTracking,
    super.key,
  });

  final TrackingHudController hud;
  final MapButtons buttons;
  final VoidCallback onToggleTracking;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: RepaintBoundary(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              buttons,
              const SizedBox(height: 26),
              _HeroCard(hud: hud),
              const SizedBox(height: 26),
              ValueListenableBuilder(
                valueListenable: hud.phase,
                builder: (_, phase, _) => phase == TrackingPhase.disabled
                    ? TactileButton(
                        label: "LET'S ROLL",
                        bg: AppColors.neonLime,
                        fg: AppColors.darkInk,
                        onTap: onToggleTracking,
                      )
                    : TactileButton(
                        label: 'STOP RIDE',
                        bg: AppColors.hotCoral,
                        fg: Colors.white,
                        onTap: onToggleTracking,
                      ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The speed, with accuracy and distance stuck over its right corners.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.hud});

  final TrackingHudController hud;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Sticker(
        color: AppColors.electricBlue,
        angle: -0.02,
        radius: 26,
        // The right side is for the chips.
        padding: const EdgeInsets.fromLTRB(20, 22, 116, 22),
        child: Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                ValueListenableBuilder(
                  valueListenable: hud.speedKmh,
                  builder: (_, speed, _) => Text(
                    '$speed',
                    style: AppText.loud(48, Colors.white, italic: true),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'KM/H',
                  style: AppText.loud(20, AppColors.neonLime, italic: true),
                ),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        top: -16,
        right: 6,
        child: ValueListenableBuilder(
          valueListenable: hud.accuracyM,
          builder: (_, metres, _) => StickerPill(
            text: '🎯 ±${metres}m',
            bg: AppColors.stickerYellow,
            fg: AppColors.darkInk,
            angle: 0.06,
          ),
        ),
      ),
      Positioned(
        bottom: -14,
        right: 14,
        child: ValueListenableBuilder(
          valueListenable: hud.tripKm,
          builder: (_, km, _) => StickerPill(
            text: '🛣️ ${km.toStringAsFixed(1)} km',
            bg: AppColors.hotCoral,
            fg: Colors.white,
            angle: -0.05,
          ),
        ),
      ),
    ],
  );
}
