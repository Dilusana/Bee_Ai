import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';

class CommandInputBar extends StatelessWidget {
  const CommandInputBar({
    super.key,
    required this.controller,
    required this.onSubmit,
    this.focusNode,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSubmit;
  final FocusNode? focusNode;

  void _triggerSubmit() {
    final text = controller.text.trim();
    if (text.isEmpty) return;
    onSubmit(text);
    controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.only(left: 14, right: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceInput,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppColors.borderSubtle,
          width: 1,
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.keyboard_alt_outlined,
            size: 20,
            color: AppColors.iconInputLeading,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              style: AppTypography.inputText,
              cursorColor: AppColors.accentPeach,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _triggerSubmit(),
              decoration: InputDecoration(
                hintText: 'Ask or type command...',
                hintStyle: AppTypography.inputHint,
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: AppColors.accentPeach,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: _triggerSubmit,
              borderRadius: BorderRadius.circular(10),
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Center(
                  child: Icon(
                    Icons.arrow_upward_rounded,
                    size: 18,
                    color: AppColors.textOnPeach,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
