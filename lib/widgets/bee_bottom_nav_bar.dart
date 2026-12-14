import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';

class BeeBottomNavBar extends StatelessWidget {
  const BeeBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bgBar,
        border: Border(
          top: BorderSide(color: AppColors.borderBar, width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              Expanded(
                child: _NavTabItem(
                  label: 'Assistant',
                  isSelected: currentIndex == 0,
                  onTap: () => onTap(0),
                  iconBuilder: (color) => _SoundwaveNavIcon(color: color),
                ),
              ),
              Expanded(
                child: _NavTabItem(
                  label: 'Reminders',
                  isSelected: currentIndex == 1,
                  onTap: () => onTap(1),
                  iconBuilder: (color) => Icon(
                    Icons.alarm_rounded,
                    size: 22,
                    color: color,
                  ),
                ),
              ),
              Expanded(
                child: _NavTabItem(
                  label: 'Settings',
                  isSelected: currentIndex == 2,
                  onTap: () => onTap(2),
                  iconBuilder: (color) => Icon(
                    Icons.settings_outlined,
                    size: 22,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.iconBuilder,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget Function(Color color) iconBuilder;

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppColors.accentPeach : AppColors.textSecondary;
    return InkWell(
      onTap: onTap,
      splashColor: AppColors.accentPeach.withValues(alpha: 0.08),
      highlightColor: Colors.transparent,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            height: 24,
            child: Center(child: iconBuilder(color)),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: isSelected
                ? AppTypography.navLabelActive
                : AppTypography.navLabelInactive,
          ),
        ],
      ),
    );
  }
}

class _SoundwaveNavIcon extends StatelessWidget {
  const _SoundwaveNavIcon({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(22, 20),
      painter: _SoundwaveNavPainter(color: color),
    );
  }
}

class _SoundwaveNavPainter extends CustomPainter {
  const _SoundwaveNavPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    const heights = [0.24, 0.56, 1.0, 0.56, 0.24];
    const barWidth = 2.4;
    final spacing = (size.width - (heights.length * barWidth)) /
        (heights.length - 1);

    for (var i = 0; i < heights.length; i++) {
      final h = (size.height * heights[i]).clamp(3.0, size.height);
      final left = i * (barWidth + spacing);
      final top = (size.height - h) / 2;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, barWidth, h),
        const Radius.circular(barWidth),
      );
      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SoundwaveNavPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
