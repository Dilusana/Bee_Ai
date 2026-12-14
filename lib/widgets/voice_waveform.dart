import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../state/app_controller.dart';

/// 9-bar warm peach audio equalizer matching the reference profile directly
/// beneath the hero orb.
class VoiceWaveform extends StatefulWidget {
  const VoiceWaveform({
    super.key,
    required this.listeningState,
  });

  final AssistantListeningState listeningState;

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  // Baseline silhouette extracted directly from the reference image
  static const List<double> _baseProfile = [
    0.26,
    0.58,
    0.86,
    0.52,
    1.00,
    0.34,
    0.72,
    0.46,
    0.24,
  ];

  static const List<double> _phaseOffsets = [
    0.0,
    0.9,
    1.8,
    2.6,
    0.4,
    3.1,
    1.3,
    2.2,
    3.8,
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _syncState();
  }

  @override
  void didUpdateWidget(covariant VoiceWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listeningState != widget.listeningState) {
      _syncState();
    }
  }

  void _syncState() {
    if (widget.listeningState == AssistantListeningState.paused) {
      _controller.stop();
    } else {
      _controller.duration =
          widget.listeningState == AssistantListeningState.speaking
          ? const Duration(milliseconds: 900)
          : const Duration(milliseconds: 1400);
      if (!_controller.isAnimating) {
        _controller.repeat();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const maxHeight = 26.0;
    const minHeight = 5.5;
    final isPaused = widget.listeningState == AssistantListeningState.paused;

    return SizedBox(
      height: maxHeight,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value * 2 * math.pi;
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(_baseProfile.length, (i) {
              final base = _baseProfile[i];
              double factor;
              if (isPaused) {
                factor = 0.24 + (base * 0.16);
              } else {
                final wave = math.sin(t + _phaseOffsets[i]);
                final amplitude =
                    widget.listeningState == AssistantListeningState.speaking
                    ? 0.24
                    : 0.16;
                factor = (base + (wave * amplitude)).clamp(0.18, 1.0);
              }

              final barHeight = minHeight + (maxHeight - minHeight) * factor;
              return Padding(
                padding: EdgeInsets.only(
                  right: i == _baseProfile.length - 1 ? 0 : 5.5,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: 3.6,
                  height: barHeight,
                  decoration: BoxDecoration(
                    color: isPaused
                        ? AppColors.accentPeach.withValues(alpha: 0.45)
                        : AppColors.accentPeach,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
