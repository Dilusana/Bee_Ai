import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import 'bee_logo_mark.dart';

class BeeTopBar extends StatelessWidget {
  const BeeTopBar({
    super.key,
    required this.onNotificationsTap,
    required this.onProfileTap,
    this.hasUnreadAlerts = false,
  });

  final VoidCallback onNotificationsTap;
  final VoidCallback onProfileTap;
  final bool hasUnreadAlerts;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.bgBar,
        border: Border(
          bottom: BorderSide(color: AppColors.borderBar, width: 1),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const BeeLogoMark(size: 34, variant: BeeLogoVariant.appBar),
                const SizedBox(width: 10),
                Text('Bee', style: AppTypography.appTitle),
                const Spacer(),
                _BellButton(
                  hasAlerts: hasUnreadAlerts,
                  onTap: onNotificationsTap,
                ),
                const SizedBox(width: 12),
                _ProfileAvatarButton(onTap: onProfileTap),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BellButton extends StatelessWidget {
  const _BellButton({
    required this.hasAlerts,
    required this.onTap,
  });

  final bool hasAlerts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Notifications',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(
                Icons.notifications_none_rounded,
                size: 24,
                color: AppColors.textPrimary,
              ),
              if (hasAlerts)
                Positioned(
                  top: 7,
                  right: 7,
                  child: Container(
                    width: 6.5,
                    height: 6.5,
                    decoration: const BoxDecoration(
                      color: AppColors.accentPeach,
                      shape: BoxShape.circle,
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

class _ProfileAvatarButton extends StatelessWidget {
  const _ProfileAvatarButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Profile',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 33,
          height: 33,
          decoration: const BoxDecoration(
            color: AppColors.avatarLight,
            shape: BoxShape.circle,
          ),
          child: const Center(
            child: Icon(
              Icons.person_outline_rounded,
              size: 21,
              color: AppColors.avatarIconDark,
            ),
          ),
        ),
      ),
    );
  }
}
