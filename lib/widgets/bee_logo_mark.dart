import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

enum BeeLogoVariant {
  /// Outlined rose mountain + flag inside plum-pink circle (AppBar)
  appBar,

  /// Solid dark plum mountain + flag inside vibrant pink disc (Hero Orb)
  orbCenter,
}

class BeeLogoMark extends StatelessWidget {
  const BeeLogoMark({
    super.key,
    this.size = 34,
    this.variant = BeeLogoVariant.appBar,
  });

  final double size;
  final BeeLogoVariant variant;

  @override
  Widget build(BuildContext context) {
    if (variant == BeeLogoVariant.orbCenter) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.accentPeach,
          boxShadow: [
            BoxShadow(
              color: AppColors.accentPeach.withValues(alpha: 0.55),
              blurRadius: size * 0.48,
              spreadRadius: 3,
            ),
          ],
        ),
        child: Center(
          child: CustomPaint(
            size: Size.square(size * 0.56),
            painter: const _SummitFlagPainter(
              color: AppColors.orbIconDark,
              filled: true,
            ),
          ),
        ),
      );
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.accentBrownFill,
        border: Border.all(
          color: AppColors.accentPeach.withValues(alpha: 0.45),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.accentGlow.withValues(alpha: 0.35),
            blurRadius: 12,
            spreadRadius: 0,
          ),
        ],
      ),
      child: Center(
        child: CustomPaint(
          size: Size.square(size * 0.58),
          painter: const _SummitFlagPainter(
            color: AppColors.accentPeachSoft,
            filled: false,
          ),
        ),
      ),
    );
  }
}

class _SummitFlagPainter extends CustomPainter {
  const _SummitFlagPainter({
    required this.color,
    required this.filled,
  });

  final Color color;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.085).clamp(1.4, 2.4)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Flag pole from apex upwards
    final apexX = w * 0.5;
    final apexY = h * 0.37;
    final poleTopY = h * 0.09;

    canvas.drawLine(
      Offset(apexX, apexY),
      Offset(apexX, poleTopY),
      strokePaint,
    );

    // Small pennant flag to the right
    final flagPath = Path()
      ..moveTo(apexX, poleTopY)
      ..lineTo(w * 0.77, poleTopY + h * 0.03)
      ..lineTo(w * 0.72, poleTopY + h * 0.17)
      ..lineTo(apexX, poleTopY + h * 0.17)
      ..close();
    canvas.drawPath(flagPath, fillPaint);

    // Mountain pyramid
    final mountainPath = Path()
      ..moveTo(w * 0.11, h * 0.88)
      ..lineTo(apexX, apexY)
      ..lineTo(w * 0.89, h * 0.88)
      ..close();

    if (filled) {
      canvas.drawPath(mountainPath, fillPaint);
      // Subtle snow/ridge cutout inside filled mountain
      final ridgePaint = Paint()
        ..color = AppColors.accentPeach
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.075).clamp(1.4, 2.2)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final ridge = Path()
        ..moveTo(w * 0.33, h * 0.65)
        ..lineTo(w * 0.45, h * 0.58)
        ..lineTo(w * 0.54, h * 0.66)
        ..lineTo(w * 0.67, h * 0.60);
      canvas.drawPath(ridge, ridgePaint);
    } else {
      canvas.drawPath(mountainPath, strokePaint);
      // Inner ridge line
      final innerRidge = Path()
        ..moveTo(w * 0.30, h * 0.69)
        ..lineTo(w * 0.45, h * 0.59)
        ..lineTo(w * 0.55, h * 0.69)
        ..lineTo(w * 0.69, h * 0.61);
      canvas.drawPath(innerRidge, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _SummitFlagPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.filled != filled;
  }
}
