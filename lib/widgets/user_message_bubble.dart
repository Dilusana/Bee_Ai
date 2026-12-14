import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../core/theme/app_typography.dart';
import '../models/chat_message.dart';

class UserMessageBubble extends StatelessWidget {
  const UserMessageBubble({
    super.key,
    required this.message,
    this.senderName = 'You',
  });

  final ChatMessage message;
  final String senderName;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxBubbleWidth = (screenWidth * 0.67).clamp(220.0, 340.0);

    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxBubbleWidth),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 13),
          decoration: BoxDecoration(
            color: AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.borderElevated,
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.account_circle_outlined,
                    size: 17,
                    color: AppColors.accentWarm,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      senderName,
                      style: AppTypography.senderLabel,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    message.timestampLabel,
                    style: AppTypography.timestamp,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                message.text,
                style: AppTypography.messageBody,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
