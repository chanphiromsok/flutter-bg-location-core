import 'package:flutter/widgets.dart';

/// Waits until a permission question of the system is closed.
///
/// On iOS `permission_handler` can return from the "Always" request while its question is still coming up. Whatever asks or starts
/// next would then push that question aside, and iOS asks it only once. While a question is open the app is not `resumed`.
Future<void> systemDialogClosed({
  Duration appearsWithin = const Duration(milliseconds: 1500),
}) async {
  const step = Duration(milliseconds: 50);
  bool open() =>
      WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed;
  for (var waited = Duration.zero; !open(); waited += step) {
    if (waited >= appearsWithin) return; // there is none
    await Future<void>.delayed(step);
  }
  while (open()) {
    await Future<void>.delayed(step);
  }
}
