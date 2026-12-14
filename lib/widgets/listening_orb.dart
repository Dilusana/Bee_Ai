import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../state/app_controller.dart';
import 'bee_logo_mark.dart';

class ListeningOrb extends StatefulWidget {
  const ListeningOrb({
    super.key,
    required this.listeningState,
    required this.onTap,
    this.diameter = 186,
  });

  final AssistantListeningState listeningState;
  final VoidCallback onTap;
  final double diameter;

  @override
  State<ListeningOrb> createState() => _ListeningOrbState();
}

class _ListeningOrbState extends State<ListeningOrb>
    with TickerProviderStateMixin {
  late final AnimationController _orbitController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _orbitController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 9),
    );
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
    _syncAnimations();
  }

  @override
  void didUpdateWidget(covariant ListeningOrb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listeningState != widget.listeningState) {
      _syncAnimations();
    }
  }

  void _syncAnimations() {
    switch (widget.listeningState) {
      case AssistantListeningState.listening:
        _orbitController.duration = const Duration(seconds: 9);
        if (!_orbitController.isAnimating) _orbitController.repeat();
        if (!_pulseController.isAnimating) {
          _pulseController.repeat(reverse: true);
        }
      case AssistantListeningState.processing:
      case AssistantListeningState.speaking:
        _orbitController.duration = const Duration(seconds: 4);
        if (!_orbitController.isAnimating) _orbitController.repeat();
        if (!_pulseController.isAnimating) {
          _pulseController.repeat(reverse: true);
        }
      case AssistantListeningState.paused:
        _orbitController.stop();
        _pulseController.stop();
    }
  }

  @override
  void dispose() {
    _orbitController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outerDiameter = widget.diameter;
    final innerDiameter = outerDiameter * 0.875;
    final badgeDiameter = outerDiameter * 0.315;
    final isActive = widget.listeningState != AssistantListeningState.paused;

    return GestureDetector(
      onTap: widget.onTap,
      behavior: HitTestBehavior.opaque,
      child: Semantics(
        button: true,
        label: isActive ? 'Pause listening' : 'Resume listening',
        child: SizedBox(
          width: outerDiameter + 28,
          height: outerDiameter + 24,
          child: AnimatedBuilder(
            animation: Listenable.merge([_orbitController, _pulseController]),
            builder: (context, child) {
              // Start orbiting dot right at 12 o'clock (-pi/2) to match reference
              final angle =
                  -math.pi / 2 + (_orbitController.value * 2 * math.pi);
              final pulse = isActive ? _pulseController.value : 0.25;

              return Stack(
                alignment: Alignment.center,
                children: [
                  // Soft warm radial halo behind orb
                  Container(
                    width: outerDiameter + 28,
                    height: outerDiameter + 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.accentGlow.withValues(
                            alpha: 0.24 + (pulse * 0.08),
                          ),
                          AppColors.accentGlow.withValues(alpha: 0.08),
                          Colors.transparent,
                        ],
                        stops: const [0.35, 0.72, 1.0],
                      ),
                    ),
                  ),

                  // Concentric outer ring & orbiting warm peach dot
                  CustomPaint(
                    size: Size.square(outerDiameter + 14),
                    painter: _OrbRingPainter(
                      ringRadius: outerDiameter / 2,
                      dotAngle: angle,
                      isActive: isActive,
                      pulse: pulse,
                    ),
                  ),

                  // Inner circular viewport with mountain twilight landscape
                  Container(
                    width: innerDiameter,
                    height: innerDiameter,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.accentPeach.withValues(alpha: 0.09),
                        width: 1,
                      ),
                    ),
                    child: ClipOval(
                      child: CustomPaint(
                        painter: _MountainTwilightPainter(
                          glowIntensity: 0.44 + (pulse * 0.14),
                        ),
                      ),
                    ),
                  ),

                  // Center warm peach brand disc
                  Transform.scale(
                    scale: 1.0 + (pulse * 0.025),
                    child: child,
                  ),
                ],
              );
            },
            child: BeeLogoMark(
              size: badgeDiameter,
              variant: BeeLogoVariant.orbCenter,
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbRingPainter extends CustomPainter {
  const _OrbRingPainter({
    required this.ringRadius,
    required this.dotAngle,
    required this.isActive,
    required this.pulse,
  });

  final double ringRadius;
  final double dotAngle;
  final bool isActive;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Diffused outer ring bloom
    final haloPaint = Paint()
      ..color = AppColors.accentGlow.withValues(
        alpha: isActive ? 0.22 + (pulse * 0.08) : 0.10,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    canvas.drawCircle(center, ringRadius, haloPaint);

    // Crisp warm bronze-grey concentric ring border
    final ringPaint = Paint()
      ..shader = SweepGradient(
        startAngle: 0,
        endAngle: math.pi * 2,
        colors: [
          AppColors.borderOrbRing.withValues(alpha: 0.65),
          AppColors.accentPeach.withValues(alpha: isActive ? 0.55 : 0.28),
          AppColors.borderOrbRing.withValues(alpha: 0.45),
          AppColors.borderOrbRing.withValues(alpha: 0.65),
        ],
        transform: GradientRotation(dotAngle - math.pi / 2),
      ).createShader(Rect.fromCircle(center: center, radius: ringRadius))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(center, ringRadius, ringPaint);

    // Orbiting glowing peach dot on the ring
    final dotOffset = Offset(
      center.dx + ringRadius * math.cos(dotAngle),
      center.dy + ringRadius * math.sin(dotAngle),
    );

    final dotGlowPaint = Paint()
      ..color = AppColors.accentPeach.withValues(alpha: isActive ? 0.65 : 0.30)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    canvas.drawCircle(dotOffset, 6.2, dotGlowPaint);

    final dotPaint = Paint()
      ..color = isActive
          ? AppColors.accentPeachSoft
          : AppColors.accentWarm.withValues(alpha: 0.65);
    canvas.drawCircle(dotOffset, 4.3, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _OrbRingPainter oldDelegate) {
    return oldDelegate.dotAngle != dotAngle ||
        oldDelegate.isActive != isActive ||
        oldDelegate.pulse != pulse;
  }
}

class _MountainTwilightPainter extends CustomPainter {
  const _MountainTwilightPainter({required this.glowIntensity});

  final double glowIntensity;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;

    // Twilight sky backdrop
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.orbSkyTop,
          AppColors.orbSkyMid,
          AppColors.orbSkyBottom,
        ],
        stops: [0.0, 0.55, 1.0],
      ).createShader(rect);
    canvas.drawRect(rect, skyPaint);

    // Warm moon-like illumination directly behind & slightly above the center disc
    final glowCenter = Offset(size.width * 0.5, size.height * 0.41);
    final glowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.accentPeachSoft.withValues(alpha: glowIntensity),
          AppColors.accentPeach.withValues(alpha: glowIntensity * 0.34),
          Colors.transparent,
        ],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(
        Rect.fromCircle(center: glowCenter, radius: size.width * 0.40),
      );
    canvas.drawCircle(glowCenter, size.width * 0.40, glowPaint);

    // Far dark mountain range silhouette
    final farMountain = Path()
      ..moveTo(0, size.height * 0.66)
      ..lineTo(size.width * 0.22, size.height * 0.48)
      ..lineTo(size.width * 0.43, size.height * 0.62)
      ..lineTo(size.width * 0.66, size.height * 0.46)
      ..lineTo(size.width * 0.87, size.height * 0.59)
      ..lineTo(size.width, size.height * 0.51)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(farMountain, Paint()..color = AppColors.orbMountainFar);

    // Near darker mountain silhouette
    final nearMountain = Path()
      ..moveTo(0, size.height * 0.72)
      ..lineTo(size.width * 0.16, size.height * 0.60)
      ..lineTo(size.width * 0.38, size.height * 0.74)
      ..lineTo(size.width * 0.61, size.height * 0.58)
      ..lineTo(size.width * 0.80, size.height * 0.70)
      ..lineTo(size.width, size.height * 0.56)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      nearMountain,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.orbMountainNear,
            AppColors.orbSkyBottom,
          ],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant _MountainTwilightPainter oldDelegate) {
    return oldDelegate.glowIntensity != glowIntensity;
  }
}
