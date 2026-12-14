import 'package:flutter/material.dart';

/// Exact deep-plum dark and vibrant hot-pink colour tokens extracted from the
/// updated Bee (LifeMate Companion) reference design.
abstract final class AppColors {
  // Backgrounds & surfaces (deep plum obsidian)
  static const Color bgCanvas = Color(0xFF18101B);
  static const Color bgBar = Color(0xFF18101B);
  static const Color surfaceCard = Color(0xFF231926);
  static const Color surfaceRecessed = Color(0xFF1D1521);
  static const Color surfaceElevated = Color(0xFF322434);
  static const Color surfacePill = Color(0xFF2A1E2D);
  static const Color surfaceButtonSecondary = Color(0xFF332535);
  static const Color surfaceInput = Color(0xFF201823);

  // Borders & dividers
  static const Color borderSubtle = Color(0xFF3A2B3D);
  static const Color borderElevated = Color(0xFF47364A);
  static const Color borderRecessed = Color(0xFF302233);
  static const Color borderBar = Color(0xFF2C2030);
  static const Color borderOrbRing = Color(0xFF7D3B5E);

  // Vibrant hot-pink / rose accents
  static const Color accentPeach = Color(0xFFFF4F93);
  static const Color accentWarm = Color(0xFFFF78AC);
  static const Color accentPeachSoft = Color(0xFFFFA0C6);
  static const Color accentGlow = Color(0xFFE83A80);
  static const Color accentBrownFill = Color(0xFF5A1D3A);

  // Orb twilight mountain backdrop (plum violet night)
  static const Color orbSkyTop = Color(0xFF2B182C);
  static const Color orbSkyMid = Color(0xFF231425);
  static const Color orbSkyBottom = Color(0xFF190E1B);
  static const Color orbMountainFar = Color(0xFF3B213C);
  static const Color orbMountainNear = Color(0xFF28162A);
  static const Color orbIconDark = Color(0xFF1F0C18);

  // Typography
  static const Color textPrimary = Color(0xFFF4ECF2);
  static const Color textBody = Color(0xFFE8DFE6);
  static const Color textSecondary = Color(0xFFA898A6);
  static const Color textMuted = Color(0xFF7F6F7E);
  static const Color textOnPeach = Color(0xFFFFFFFF);

  // Avatar & icons
  static const Color avatarLight = Color(0xFFFF6BA4);
  static const Color avatarIconDark = Color(0xFF1F0C18);
  static const Color iconMuted = Color(0xFFC2B2BF);
  static const Color iconInputLeading = Color(0xFF7B6B7A);

  // Semantic status accents
  static const Color success = Color(0xFF7EC8A4);
  static const Color danger = Color(0xFFFF6B81);
}
