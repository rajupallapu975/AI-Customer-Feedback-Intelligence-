import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/constants/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/feedback_enums.dart';

class SentimentBadge extends StatelessWidget {
  const SentimentBadge({
    super.key,
    required this.sentiment,
    this.compact = false,
  });

  final SentimentType sentiment;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final (bg, fg, dotColor) = switch (sentiment) {
      SentimentType.positive => (
          semantic.positiveBg,
          semantic.positiveFg,
          AppColors.positive,
        ),
      SentimentType.negative => (
          semantic.negativeBg,
          semantic.negativeFg,
          AppColors.negative,
        ),
      SentimentType.neutral => (
          semantic.neutralBg,
          semantic.neutralFg,
          AppColors.neutral,
        ),
    };

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: dotColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              sentiment.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: compact ? 11.5 : 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PriorityBadge extends StatelessWidget {
  const PriorityBadge({super.key, required this.priority});

  final FeedbackPriority priority;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final (bg, fg, icon) = switch (priority) {
      FeedbackPriority.critical => (
          semantic.negativeBg,
          semantic.negativeFg,
          LucideIcons.alertOctagon,
        ),
      FeedbackPriority.high => (
          semantic.warningBg,
          semantic.warningFg,
          LucideIcons.alertTriangle,
        ),
      FeedbackPriority.medium => (
          semantic.primarySoft,
          AppColors.primary,
          LucideIcons.alertCircle,
        ),
      FeedbackPriority.low => (
          semantic.neutralBg,
          semantic.neutralFg,
          LucideIcons.checkCircle2,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              priority.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SourceBadge extends StatelessWidget {
  const SourceBadge({super.key, required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: semantic.surfaceMuted,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: semantic.border),
      ),
      child: Text(
        source,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: semantic.textSecondary,
          fontSize: 11.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
