import 'package:flutter/foundation.dart';

enum TrackingPhase { disabled, stationary, moving }

/// Granular HUD state: each fix rebuilds only the texts whose value changed, never the screen.
///
/// It knows nothing about the SDK. The screen feeds it from the engine's events.
final class TrackingHudController {
  /// Off until the engine says otherwise, so the first frame never claims to be tracking.
  final phase = ValueNotifier(TrackingPhase.disabled);

  /// `ON_FOOT`, `IN_VEHICLE` and so on, as the engine names it.
  final activity = ValueNotifier('UNKNOWN');

  /// What the top right button shows: low power or not, and the seconds between points.
  final power = ValueNotifier((low: false, seconds: 5));

  /// Points stored on the phone.
  final storedPoints = ValueNotifier(0);

  /// Whether the points are also uploaded somewhere.
  final uploads = ValueNotifier(false);
  final speedKmh = ValueNotifier(0);
  final accuracyM = ValueNotifier(0);
  final tripKm = ValueNotifier(0.0);

  void onFix({
    required double speedMps,
    required double accuracyMeters,
    required double odometerMeters,
  }) {
    // The engine reports an unknown speed as a negative one.
    speedKmh.value = (speedMps * 3.6).round().clamp(0, 300);
    accuracyM.value = accuracyMeters.round().clamp(0, 9999);
    setTrip(odometerMeters);
  }

  /// Rounded to 0.1 km, so smaller changes never repaint the text.
  void setTrip(double odometerMeters) =>
      tripKm.value = (odometerMeters / 100).round() / 10;

  void setPhase(TrackingPhase next) {
    phase.value = next;
    if (next != TrackingPhase.moving) speedKmh.value = 0;
  }

  void dispose() {
    phase.dispose();
    activity.dispose();
    power.dispose();
    storedPoints.dispose();
    uploads.dispose();
    speedKmh.dispose();
    accuracyM.dispose();
    tripKm.dispose();
  }
}
