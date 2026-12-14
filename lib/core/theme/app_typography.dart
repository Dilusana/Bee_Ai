import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

abstract final class AppTypography {
  static TextStyle _base({
    required double size,
    required FontWeight weight,
    required Color color,
    double height = 1.3,
    double letterSpacing = 0,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle get appTitle => _base(
    size: 19,
    weight: FontWeight.w700,
    color: AppColors.textPrimary,
    height: 1.2,
    letterSpacing: -0.2,
  );

  static TextStyle get listeningStatus => _base(
    size: 17,
    weight: FontWeight.w500,
    color: AppColors.textPrimary,
    height: 1.25,
    letterSpacing: -0.1,
  );

  static TextStyle get senderLabel => _base(
    size: 13,
    weight: FontWeight.w600,
    color: AppColors.accentWarm,
    height: 1.2,
  );

  static TextStyle get timestamp => _base(
    size: 11.5,
    weight: FontWeight.w400,
    color: AppColors.textMuted,
    height: 1.2,
  );

  static TextStyle get messageBody => _base(
    size: 14.5,
    weight: FontWeight.w400,
    color: AppColors.textBody,
    height: 1.48,
  );

  static TextStyle get messageHighlight => _base(
    size: 14.5,
    weight: FontWeight.w600,
    color: AppColors.accentWarm,
    height: 1.48,
  );

  static TextStyle get subCardTitle => _base(
    size: 13.5,
    weight: FontWeight.w600,
    color: AppColors.textPrimary,
    height: 1.3,
  );

  static TextStyle get subCardSubtitle => _base(
    size: 12.2,
    weight: FontWeight.w400,
    color: AppColors.textSecondary,
    height: 1.3,
  );

  static TextStyle get buttonSecondary => _base(
    size: 12.5,
    weight: FontWeight.w600,
    color: AppColors.textBody,
    height: 1.2,
  );

  static TextStyle get buttonPrimary => _base(
    size: 12.5,
    weight: FontWeight.w600,
    color: AppColors.textOnPeach,
    height: 1.2,
  );

  static TextStyle get voiceControlLabel => _base(
    size: 12,
    weight: FontWeight.w500,
    color: AppColors.textSecondary,
    height: 1.2,
  );

  static TextStyle get suggestionPill => _base(
    size: 13,
    weight: FontWeight.w500,
    color: AppColors.textBody,
    height: 1.2,
  );

  static TextStyle get inputText => _base(
    size: 14,
    weight: FontWeight.w400,
    color: AppColors.textPrimary,
    height: 1.3,
  );

  static TextStyle get inputHint => _base(
    size: 14,
    weight: FontWeight.w400,
    color: AppColors.textMuted,
    height: 1.3,
  );

  static TextStyle get navLabelActive => _base(
    size: 11.5,
    weight: FontWeight.w600,
    color: AppColors.accentPeach,
    height: 1.2,
  );

  static TextStyle get navLabelInactive => _base(
    size: 11.5,
    weight: FontWeight.w500,
    color: AppColors.textSecondary,
    height: 1.2,
  );

  static TextStyle get sectionHeading => _base(
    size: 15,
    weight: FontWeight.w600,
    color: AppColors.textPrimary,
    height: 1.25,
  );

  static TextStyle get screenHeading => _base(
    size: 21,
    weight: FontWeight.w700,
    color: AppColors.textPrimary,
    height: 1.2,
    letterSpacing: -0.3,
  );

  static TextStyle get caption => _base(
    size: 12,
    weight: FontWeight.w400,
    color: AppColors.textSecondary,
    height: 1.35,
  );
}
