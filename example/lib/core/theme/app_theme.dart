import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

abstract final class AppColors {
  static const electricBlue = Color(0xFF2D6BFF);
  static const neonLime = Color(0xFF2CFF05);
  static const darkInk = Color(0xFF0E1320);
  static const stickerYellow = Color(0xFFFFD60A);
  static const hotCoral = Color(0xFFFF3B5C);
  static const okGreen = Color(0xFF22C55E);
  static const idleGrey = Color(0xFF616161);
  static const tileBorder = Color(0xFFE5ECFF);
  static const tileFill = Color(0xFFF1F5FF);
}

/// The loud lettering of the HUD.
abstract final class AppText {
  static TextStyle loud(double size, Color color, {bool italic = false}) =>
      GoogleFonts.archivoBlack(
        fontSize: size,
        height: 1,
        color: color,
        letterSpacing: -0.03 * size,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
      );
}

abstract final class AppTheme {
  static ThemeData light() => ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: Colors.white,
    colorScheme: ColorScheme.fromSeed(seedColor: AppColors.electricBlue),
  );
}
