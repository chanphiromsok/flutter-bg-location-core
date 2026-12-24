import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/tracking/screens/live_tracking_screen.dart';

void main() => runApp(const BgTrackApp());

class BgTrackApp extends StatelessWidget {
  const BgTrackApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'PULSE BG Location',
    theme: AppTheme.light(),
    home: const LiveTrackingScreen(),
  );
}
