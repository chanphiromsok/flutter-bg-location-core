import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Says what is asked and why, before the system does. Google Play wants this too for location in the background.
///
/// True when the user wants to go on.
Future<bool> explainPermissions(
  BuildContext context, {
  required bool motion,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(28)),
          side: BorderSide(color: AppColors.darkInk, width: 3),
        ),
        title: Text(
          'Before we roll',
          style: AppText.loud(24, AppColors.darkInk),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              const _Reason(
                '📍',
                'Location: Always',
                'This app records your location also when the app is closed or not in use, to draw your whole trip. On the second '
                    'question choose "Always Allow" or "Allow all the time".',
              ),
              if (motion)
                const _Reason(
                  '🚶',
                  'Motion and activity',
                  'Tells walking from riding, and notices sooner that a trip starts.',
                ),
              const _Reason(
                '🔒',
                'Stays on this phone',
                'Nothing is uploaded unless you enter an address in the settings.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.darkInk),
            child: const Text('Continue'),
          ),
        ],
      ),
    ) ??
    false;

/// Shown when location is still not allowed all the time. True to open the phone's settings, false to ride without it.
Future<bool> offerAlwaysInSettings(
  BuildContext context, {
  required bool android,
}) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(28)),
          side: BorderSide(color: AppColors.darkInk, width: 3),
        ),
        title: Text(
          android ? 'Allow all the time' : 'Allow "Always"',
          style: AppText.loud(24, AppColors.darkInk),
        ),
        content: Text(
          android
              ? 'Location is allowed only while you use the app, so a trip can stop when the app is closed.\n\n'
                    'Open the settings, then Permissions > Location > Allow all the time.'
              : 'Location is allowed only while you use the app. If iOS closes it, the trip stops.\n\n'
                    'Open the settings, then Location > Always.',
          style: const TextStyle(height: 1.35, color: Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ride without'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.darkInk),
            child: const Text('Open settings'),
          ),
        ],
      ),
    ) ??
    false;

/// Shown on Android when the phone's battery settings can stop tracking in the background.
/// True to open the phone maker's autostart/battery settings, false to ride without changing them.
Future<bool> offerOemBatterySettings(
  BuildContext context, {
  required String instructions,
  required bool restricted,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(28)),
          side: BorderSide(color: AppColors.darkInk, width: 3),
        ),
        title: Text(
          'Keep running in background',
          style: AppText.loud(22, AppColors.darkInk),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 16,
            children: [
              _Reason(
                '🔋',
                restricted
                    ? 'Background battery is restricted'
                    : 'Battery optimisation is on',
                'This phone can stop recording a trip when the screen is off unless it is allowed to run freely.',
              ),
              if (instructions.isNotEmpty)
                _Reason('⚙️', 'On this phone', instructions),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Ride without'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.darkInk),
            child: const Text('Open phone settings'),
          ),
        ],
      ),
    ) ??
    false;

class _Reason extends StatelessWidget {
  const _Reason(this.emoji, this.title, this.text);

  final String emoji;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(emoji, style: const TextStyle(fontSize: 22)),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                color: AppColors.darkInk,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              text,
              style: const TextStyle(height: 1.35, color: Colors.black54),
            ),
          ],
        ),
      ),
    ],
  );
}
