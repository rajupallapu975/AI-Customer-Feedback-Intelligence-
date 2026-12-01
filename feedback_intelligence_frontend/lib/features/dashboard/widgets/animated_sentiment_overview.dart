import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../data/models/analytics_models.dart';
import '../../../data/models/feedback_enums.dart';
import '../../../shared/widgets/saas_card.dart';

/// Prominent animated circular donut overview that introduces overall customer
/// sentiment in a staged entrance sequence and supports direct drill-down into
/// Positive, Negative, or Neutral feedback.
class AnimatedSentimentOverview extends StatefulWidget {
  const AnimatedSentimentOverview({
    super.key,
    required this.overview,
    required this.onSentimentTap,
    this.onSequenceComplete,
  });

  final DashboardOverview overview;
  final ValueChanged<SentimentType> onSentimentTap;
  final VoidCallback? onSequenceComplete;

  @override
  State<AnimatedSentimentOverview> createState() =>
      _AnimatedSentimentOverviewState();
}

class _AnimatedSentimentOverviewState extends State<AnimatedSentimentOverview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _hasCompletedSequence = false;
  bool _disableAnimations = false;
  SentimentType? _hoveredSentiment;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1650),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        _markSequenceComplete();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _disableAnimations = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (_disableAnimations) {
      _controller.value = 1.0;
      _markSequenceComplete();
    } else if (!_hasCompletedSequence &&
        !_controller.isAnimating &&
        _controller.value == 0) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedSentimentOverview oldWidget) {
    super.didUpdateWidget(oldWidget);
    final countsChanged =
        oldWidget.overview.totalFeedback != widget.overview.totalFeedback ||
            oldWidget.overview.positiveFeedback !=
                widget.overview.positiveFeedback ||
            oldWidget.overview.negativeFeedback !=
                widget.overview.negativeFeedback ||
            oldWidget.overview.neutralFeedback !=
                widget.overview.neutralFeedback;

    if (!countsChanged) return;
    if (_disableAnimations) {
      _controller.value = 1.0;
      _markSequenceComplete();
    } else {
      _controller.forward(from: 0);
    }
  }

  void _markSequenceComplete() {
    if (_hasCompletedSequence) return;
    _hasCompletedSequence = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onSequenceComplete?.call();
      }
    });
  }

  void _skipAnimation() {
    if (_controller.value >= 1.0 && _hasCompletedSequence) return;
    _controller.value = 1.0;
    _markSequenceComplete();
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _interval(double begin, double end, {Curve curve = Curves.easeOutCubic}) {
    final t = _controller.value;
    if (t <= begin) return 0;
    if (t >= end) return 1;
    return curve.transform((t - begin) / (end - begin));
  }

  SentimentType? _hitTestSegment(Offset localPos, double size) {
    final total = widget.overview.totalFeedback;
    if (total <= 0) return null;

    final center = Offset(size / 2, size / 2);
    final delta = localPos - center;
    final distance = delta.distance;
    const strokeWidth = 26.0;
    final radius = (size - strokeWidth) / 2 - 6;

    if (distance < radius - strokeWidth * 0.75 ||
        distance > radius + strokeWidth * 0.75) {
      return null;
    }

    final rawAngle = math.atan2(delta.dy, delta.dx);
    final clockwiseFromTop =
        (rawAngle + math.pi / 2 + math.pi * 2) % (math.pi * 2);

    final posAngle = (widget.overview.positiveFeedback / total) * math.pi * 2;
    final negAngle = (widget.overview.negativeFeedback / total) * math.pi * 2;
    final neuAngle = (widget.overview.neutralFeedback / total) * math.pi * 2;

    if (widget.overview.positiveFeedback > 0 && clockwiseFromTop < posAngle) {
      return SentimentType.positive;
    }
    if (widget.overview.negativeFeedback > 0 &&
        clockwiseFromTop < posAngle + negAngle) {
      return SentimentType.negative;
    }
    if (widget.overview.neutralFeedback > 0 &&
        clockwiseFromTop <= posAngle + negAngle + neuAngle + 0.001) {
      return SentimentType.neutral;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final overview = widget.overview;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final outlineProgress = _interval(0.0, 0.14, curve: Curves.easeOut);
        final posProgress = _interval(0.12, 0.44);
        final negProgress = _interval(0.42, 0.64);
        final neuProgress = _interval(0.62, 0.76);
        final countProgress = _interval(0.42, 0.88);
        final detailsProgress = _interval(0.76, 0.98, curve: Curves.easeOut);

        final isAnimating = !_hasCompletedSequence && _controller.value < 0.99;
        final animatedTotal = (overview.totalFeedback * countProgress).round();

        return SaasCard(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sentiment Overview',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Overall customer attitude across ${AppFormatters.count(overview.totalFeedback)} analyzed reviews. Click any segment to inspect reviews.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (isAnimating)
                    TextButton.icon(
                      onPressed: _skipAnimation,
                      icon: const Icon(LucideIcons.fastForward, size: 14),
                      label: const Text('Skip animation'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: semantic.textSecondary,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 780;
                  final ringSize = isWide ? 248.0 : 216.0;

                  final chartWidget = Center(
                    child: SizedBox(
                      width: ringSize,
                      height: ringSize,
                      child: MouseRegion(
                        cursor: _hoveredSentiment != null
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.basic,
                        onHover: (event) {
                          final hit = _hitTestSegment(
                            event.localPosition,
                            ringSize,
                          );
                          if (hit != _hoveredSentiment) {
                            setState(() => _hoveredSentiment = hit);
                          }
                        },
                        onExit: (_) {
                          if (_hoveredSentiment != null) {
                            setState(() => _hoveredSentiment = null);
                          }
                        },
                        child: GestureDetector(
                          onTapUp: (details) {
                            final hit = _hitTestSegment(
                              details.localPosition,
                              ringSize,
                            );
                            if (hit != null) {
                              widget.onSentimentTap(hit);
                            }
                          },
                          child: CustomPaint(
                            painter: _SentimentDonutPainter(
                              totalFeedback: overview.totalFeedback,
                              positiveFeedback: overview.positiveFeedback,
                              negativeFeedback: overview.negativeFeedback,
                              neutralFeedback: overview.neutralFeedback,
                              outlineOpacity: outlineProgress,
                              positiveSweepFactor: posProgress,
                              negativeSweepFactor: negProgress,
                              neutralSweepFactor: neuProgress,
                              trackColor: semantic.border,
                              surfaceColor: semantic.surface,
                              hoveredSentiment: _hoveredSentiment,
                            ),
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 24),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      AppFormatters.count(animatedTotal),
                                      key: const ValueKey(
                                        'sentiment_overview_total_count',
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineLarge
                                          ?.copyWith(
                                            fontSize: isWide ? 34 : 28,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -0.9,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _hoveredSentiment != null
                                          ? 'Inspect ${_hoveredSentiment!.label}'
                                          : 'Total Feedback',
                                      textAlign: TextAlign.center,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: _hoveredSentiment != null
                                                ? _colorFor(_hoveredSentiment!)
                                                : semantic.textMuted,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );

                  final breakdownCards = Opacity(
                    opacity: detailsProgress,
                    child: Transform.translate(
                      offset: Offset(0, (1 - detailsProgress) * 8),
                      child: Column(
                        children: [
                          _SentimentSegmentTile(
                            sentiment: SentimentType.positive,
                            label: 'Positive Feedback',
                            subtitle: 'Satisfied customer experiences',
                            count: overview.positiveFeedback,
                            percent: overview.positivePercent,
                            color: AppColors.positive,
                            background: semantic.positiveBg,
                            isHovered:
                                _hoveredSentiment == SentimentType.positive,
                            onHoverChanged: (hovering) => setState(
                              () => _hoveredSentiment =
                                  hovering ? SentimentType.positive : null,
                            ),
                            onTap: () =>
                                widget.onSentimentTap(SentimentType.positive),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _SentimentSegmentTile(
                            sentiment: SentimentType.negative,
                            label: 'Negative Feedback',
                            subtitle: 'Complaints and friction points',
                            count: overview.negativeFeedback,
                            percent: overview.negativePercent,
                            color: AppColors.negative,
                            background: semantic.negativeBg,
                            isHovered:
                                _hoveredSentiment == SentimentType.negative,
                            onHoverChanged: (hovering) => setState(
                              () => _hoveredSentiment =
                                  hovering ? SentimentType.negative : null,
                            ),
                            onTap: () =>
                                widget.onSentimentTap(SentimentType.negative),
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          _SentimentSegmentTile(
                            sentiment: SentimentType.neutral,
                            label: 'Neutral Feedback',
                            subtitle: 'Questions, mixed, or factual notes',
                            count: overview.neutralFeedback,
                            percent: overview.neutralPercent,
                            color: AppColors.neutral,
                            background: semantic.neutralBg,
                            isHovered:
                                _hoveredSentiment == SentimentType.neutral,
                            onHoverChanged: (hovering) => setState(
                              () => _hoveredSentiment =
                                  hovering ? SentimentType.neutral : null,
                            ),
                            onTap: () =>
                                widget.onSentimentTap(SentimentType.neutral),
                          ),
                        ],
                      ),
                    ),
                  );

                  if (!isWide) {
                    return Column(
                      children: [
                        chartWidget,
                        const SizedBox(height: AppSpacing.lg),
                        breakdownCards,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(width: 300, child: chartWidget),
                      const SizedBox(width: AppSpacing.xl),
                      Expanded(child: breakdownCards),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Color _colorFor(SentimentType type) {
    return switch (type) {
      SentimentType.positive => AppColors.positive,
      SentimentType.negative => AppColors.negative,
      SentimentType.neutral => AppColors.neutral,
    };
  }
}

class _SentimentSegmentTile extends StatelessWidget {
  const _SentimentSegmentTile({
    required this.sentiment,
    required this.label,
    required this.subtitle,
    required this.count,
    required this.percent,
    required this.color,
    required this.background,
    required this.isHovered,
    required this.onHoverChanged,
    required this.onTap,
  });

  final SentimentType sentiment;
  final String label;
  final String subtitle;
  final int count;
  final double percent;
  final Color color;
  final Color background;
  final bool isHovered;
  final ValueChanged<bool> onHoverChanged;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;

    return MouseRegion(
      onEnter: (_) => onHoverChanged(true),
      onExit: (_) => onHoverChanged(false),
      child: Material(
        color: isHovered ? semantic.surfaceMuted : semantic.surface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
              border: Border.all(
                color: isHovered ? color.withValues(alpha: 0.55) : semantic.border,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      AppFormatters.count(count),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: background,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        AppFormatters.percentage(percent),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: isHovered ? color : semantic.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SentimentDonutPainter extends CustomPainter {
  _SentimentDonutPainter({
    required this.totalFeedback,
    required this.positiveFeedback,
    required this.negativeFeedback,
    required this.neutralFeedback,
    required this.outlineOpacity,
    required this.positiveSweepFactor,
    required this.negativeSweepFactor,
    required this.neutralSweepFactor,
    required this.trackColor,
    required this.surfaceColor,
    required this.hoveredSentiment,
  });

  final int totalFeedback;
  final int positiveFeedback;
  final int negativeFeedback;
  final int neutralFeedback;
  final double outlineOpacity;
  final double positiveSweepFactor;
  final double negativeSweepFactor;
  final double neutralSweepFactor;
  final Color trackColor;
  final Color surfaceColor;
  final SentimentType? hoveredSentiment;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    const strokeWidth = 26.0;
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2 - 6;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 1. Empty circular outline
    final outlinePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor.withValues(alpha: 0.45 * outlineOpacity);
    canvas.drawCircle(center, radius, outlinePaint);

    if (totalFeedback <= 0) return;

    const fullCircle = math.pi * 2;
    const startTop = -math.pi / 2;

    final posTarget = (positiveFeedback / totalFeedback) * fullCircle;
    final negTarget = (negativeFeedback / totalFeedback) * fullCircle;
    final neuTarget = (neutralFeedback / totalFeedback) * fullCircle;

    final segments = [
      (
        type: SentimentType.positive,
        targetSweep: posTarget,
        factor: positiveSweepFactor,
        startAngle: startTop,
        color: AppColors.positive,
      ),
      (
        type: SentimentType.negative,
        targetSweep: negTarget,
        factor: negativeSweepFactor,
        startAngle: startTop + posTarget,
        color: AppColors.negative,
      ),
      (
        type: SentimentType.neutral,
        targetSweep: neuTarget,
        factor: neutralSweepFactor,
        startAngle: startTop + posTarget + negTarget,
        color: AppColors.neutral,
      ),
    ];

    final nonZeroCount = [
      positiveFeedback,
      negativeFeedback,
      neutralFeedback,
    ].where((c) => c > 0).length;

    for (final segment in segments) {
      if (segment.targetSweep <= 0 || segment.factor <= 0) continue;
      final sweep = segment.targetSweep * segment.factor;
      final isHovered = hoveredSentiment == segment.type;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isHovered ? strokeWidth + 4 : strokeWidth
        ..strokeCap = StrokeCap.butt
        ..color = segment.color;
      canvas.drawArc(rect, segment.startAngle, sweep, false, paint);
    }

    // Crisp hairline separators between non-zero arcs once drawn
    if (nonZeroCount > 1) {
      final dividerPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = surfaceColor;
      for (final segment in segments) {
        if (segment.targetSweep <= 0 || segment.factor <= 0.05) continue;
        final angle = segment.startAngle;
        final inner = Offset(
          center.dx + (radius - strokeWidth / 2 - 2) * math.cos(angle),
          center.dy + (radius - strokeWidth / 2 - 2) * math.sin(angle),
        );
        final outer = Offset(
          center.dx + (radius + strokeWidth / 2 + 2) * math.cos(angle),
          center.dy + (radius + strokeWidth / 2 + 2) * math.sin(angle),
        );
        canvas.drawLine(inner, outer, dividerPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SentimentDonutPainter oldDelegate) {
    return oldDelegate.totalFeedback != totalFeedback ||
        oldDelegate.positiveFeedback != positiveFeedback ||
        oldDelegate.negativeFeedback != negativeFeedback ||
        oldDelegate.neutralFeedback != neutralFeedback ||
        oldDelegate.outlineOpacity != outlineOpacity ||
        oldDelegate.positiveSweepFactor != positiveSweepFactor ||
        oldDelegate.negativeSweepFactor != negativeSweepFactor ||
        oldDelegate.neutralSweepFactor != neutralSweepFactor ||
        oldDelegate.hoveredSentiment != hoveredSentiment ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.surfaceColor != surfaceColor;
  }
}
