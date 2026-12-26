import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../map/live_map_controller.dart';

/// Compact inspector card shown when the user taps a recorded route dot on the map.
class FixInspectorCard extends StatelessWidget {
  const FixInspectorCard({
    required this.selected,
    required this.onPrev,
    required this.onNext,
    required this.onClose,
    required this.onCopy,
    super.key,
  });

  final ValueListenable<RecordedFix?> selected;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onClose;
  final void Function(String coords) onCopy;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: selected,
    builder: (_, fix, _) {
      if (fix == null) return const SizedBox.shrink();
      final coords =
          '${fix.lat.toStringAsFixed(6)}, ${fix.lng.toStringAsFixed(6)}';
      return SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 86, 14, 0),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.all(Radius.circular(18)),
                  border: Border.all(color: AppColors.darkInk, width: 3),
                  boxShadow: const [
                    BoxShadow(color: AppColors.darkInk, offset: Offset(0, 4)),
                  ],
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: const BoxDecoration(
                              color: AppColors.hotCoral,
                              borderRadius: BorderRadius.all(
                                Radius.circular(8),
                              ),
                            ),
                            child: Text(
                              '#${fix.index + 1}/${fix.total}',
                              style: AppText.loud(12, Colors.white),
                            ),
                          ),
                          if (_formatTime(fix.timestampMs) case final time?) ...[
                            const SizedBox(width: 8),
                            Text(
                              time,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppColors.darkInk,
                              ),
                            ),
                          ],
                          const Spacer(),
                          _StepButton(
                            icon: Icons.chevron_left_rounded,
                            tooltip: 'Previous point',
                            onTap: fix.index > 0 ? onPrev : null,
                          ),
                          _StepButton(
                            icon: Icons.chevron_right_rounded,
                            tooltip: 'Next point',
                            onTap: fix.index + 1 < fix.total ? onNext : null,
                          ),
                          _StepButton(
                            icon: Icons.close_rounded,
                            tooltip: 'Close',
                            onTap: onClose,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      InkWell(
                        borderRadius: const BorderRadius.all(
                          Radius.circular(8),
                        ),
                        onTap: () => onCopy(coords),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.tileFill,
                            borderRadius: const BorderRadius.all(
                              Radius.circular(8),
                            ),
                            border: Border.all(color: AppColors.tileBorder),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  coords,
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.darkInk,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.copy_rounded,
                                size: 15,
                                color: AppColors.electricBlue,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (fix.accuracyM case final acc? when acc > 0)
                            _MetaChip('±${acc.round()}m'),
                          if (fix.speedMps case final speed? when speed >= 0)
                            _MetaChip('${(speed * 3.6).round()} km/h'),
                          if (_formatGap(fix) case final gap?) _MetaChip(gap),
                          if (fix.motionState case final m?
                              when m.isNotEmpty && m != 'UNKNOWN')
                            _MetaChip(m),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );

  static String? _formatTime(int? timestampMs) {
    if (timestampMs == null || timestampMs <= 0) return null;
    final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)}';
  }

  static String? _formatGap(RecordedFix fix) {
    if (fix.index == 0) return 'START';
    final parts = <String>[
      if (fix.gapMetres case final m?)
        m >= 1000
            ? '+${(m / 1000).toStringAsFixed(2)}km'
            : '+${m.round()}m',
      if (fix.gapDuration case final d?) '${d.inSeconds}s',
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 30,
    child: IconButton(
      padding: EdgeInsets.zero,
      iconSize: 20,
      tooltip: tooltip,
      onPressed: onTap,
      color: AppColors.darkInk,
      disabledColor: AppColors.idleGrey.withValues(alpha: 0.35),
      icon: Icon(icon),
    ),
  );
}

class _MetaChip extends StatelessWidget {
  const _MetaChip(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: AppColors.tileFill,
      borderRadius: const BorderRadius.all(Radius.circular(6)),
      border: Border.all(color: AppColors.tileBorder),
    ),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: AppColors.darkInk,
      ),
    ),
  );
}
