import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/analytics_models.dart';

/// Shared multi-series FL Chart line chart for Positive, Negative, and Neutral trends.
class SentimentTrendsLineChart extends StatefulWidget {
  const SentimentTrendsLineChart({
    super.key,
    required this.points,
    this.height = 250,
  });

  final List<SentimentTrendPoint> points;
  final double height;

  @override
  State<SentimentTrendsLineChart> createState() =>
      _SentimentTrendsLineChartState();
}

class _SentimentTrendsLineChartState extends State<SentimentTrendsLineChart> {
  bool _showPositive = true;
  bool _showNegative = true;
  bool _showNeutral = true;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final points = widget.points;

    if (points.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: const Center(child: Text('No trend data available.')),
      );
    }

    var maxY = 10.0;
    for (final p in points) {
      if (_showPositive && p.positive > maxY) maxY = p.positive.toDouble();
      if (_showNegative && p.negative > maxY) maxY = p.negative.toDouble();
      if (_showNeutral && p.neutral > maxY) maxY = p.neutral.toDouble();
    }
    maxY = (maxY * 1.15).ceilToDouble();

    final lineBars = <LineChartBarData>[
      if (_showPositive)
        _buildBar(
          spots: [
            for (var i = 0; i < points.length; i++)
              FlSpot(i.toDouble(), points[i].positive.toDouble()),
          ],
          color: AppColors.positive,
          fillOpacity: 0.08,
        ),
      if (_showNegative)
        _buildBar(
          spots: [
            for (var i = 0; i < points.length; i++)
              FlSpot(i.toDouble(), points[i].negative.toDouble()),
          ],
          color: AppColors.negative,
          fillOpacity: 0.05,
        ),
      if (_showNeutral)
        _buildBar(
          spots: [
            for (var i = 0; i < points.length; i++)
              FlSpot(i.toDouble(), points[i].neutral.toDouble()),
          ],
          color: AppColors.neutral,
          fillOpacity: 0.04,
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            _SeriesToggleChip(
              label: 'Positive',
              color: AppColors.positive,
              active: _showPositive,
              onTap: () => setState(() => _showPositive = !_showPositive),
            ),
            _SeriesToggleChip(
              label: 'Negative',
              color: AppColors.negative,
              active: _showNegative,
              onTap: () => setState(() => _showNegative = !_showNegative),
            ),
            _SeriesToggleChip(
              label: 'Neutral',
              color: AppColors.neutral,
              active: _showNeutral,
              onTap: () => setState(() => _showNeutral = !_showNeutral),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          height: widget.height,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: maxY,
              minX: 0,
              maxX: (points.length - 1).toDouble(),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY / 4,
                getDrawingHorizontalLine: (_) => FlLine(
                  color: semantic.border,
                  strokeWidth: 1,
                  dashArray: const [4, 4],
                ),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 44,
                    interval: maxY / 4,
                    getTitlesWidget: (value, meta) {
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(
                          value >= 1000
                              ? '${(value / 1000).toStringAsFixed(1)}k'
                              : value.round().toString(),
                          style: TextStyle(
                            fontSize: 11,
                            color: semantic.textMuted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    interval: points.length <= 6
                        ? 1
                        : ((points.length - 1) / 5).ceilToDouble(),
                    getTitlesWidget: (value, meta) {
                      final idx = value.round();
                      if ((value - idx).abs() > 0.05 ||
                          idx < 0 ||
                          idx >= points.length) {
                        return const SizedBox.shrink();
                      }
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(
                          points[idx].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: semantic.textMuted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                handleBuiltInTouches: true,
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => AppColors.navy900,
                  tooltipBorderRadius: BorderRadius.circular(8),
                  getTooltipItems: (touchedSpots) {
                    return touchedSpots.asMap().entries.map((entry) {
                      final spotIdx = entry.key;
                      final spot = entry.value;
                      final pointIdx = spot.x.round().clamp(0, points.length - 1);
                      final dateHeader = spotIdx == 0
                          ? '${points[pointIdx].label}\n'
                          : '';
                      final color = spot.bar.color ?? Colors.white;
                      final seriesName = color == AppColors.positive
                          ? 'Positive'
                          : color == AppColors.negative
                              ? 'Negative'
                              : 'Neutral';
                      return LineTooltipItem(
                        '$dateHeader$seriesName: ${AppFormatters.count(spot.y.round())}',
                        const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      );
                    }).toList();
                  },
                ),
              ),
              lineBarsData: lineBars,
            ),
          ),
        ),
      ],
    );
  }

  LineChartBarData _buildBar({
    required List<FlSpot> spots,
    required Color color,
    required double fillOpacity,
  }) {
    return LineChartBarData(
      spots: spots,
      isCurved: true,
      curveSmoothness: 0.32,
      color: color,
      barWidth: 2.5,
      isStrokeCapRound: true,
      dotData: const FlDotData(show: false),
      belowBarData: BarAreaData(
        show: true,
        color: color.withValues(alpha: fillOpacity),
      ),
    );
  }
}

class _SeriesToggleChip extends StatelessWidget {
  const _SeriesToggleChip({
    required this.label,
    required this.color,
    required this.active,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.1) : semantic.surfaceMuted,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? color.withValues(alpha: 0.4) : semantic.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: active ? color : semantic.textMuted,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: active ? semantic.textPrimary : semantic.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared FL Chart Donut Chart displaying Positive / Negative / Neutral percentages.
class SentimentDonutChart extends StatefulWidget {
  const SentimentDonutChart({
    super.key,
    required this.positiveCount,
    required this.negativeCount,
    required this.neutralCount,
    this.size = 188,
  });

  final int positiveCount;
  final int negativeCount;
  final int neutralCount;
  final double size;

  @override
  State<SentimentDonutChart> createState() => _SentimentDonutChartState();
}

class _SentimentDonutChartState extends State<SentimentDonutChart> {
  int _touchedIndex = -1;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    final total =
        widget.positiveCount + widget.negativeCount + widget.neutralCount;
    final safeTotal = total == 0 ? 1 : total;

    final posPct = (widget.positiveCount / safeTotal) * 100;
    final negPct = (widget.negativeCount / safeTotal) * 100;
    final neuPct = (widget.neutralCount / safeTotal) * 100;

    final sections = [
      PieChartSectionData(
        value: widget.positiveCount.toDouble(),
        color: AppColors.positive,
        radius: _touchedIndex == 0 ? 34 : 28,
        showTitle: false,
      ),
      PieChartSectionData(
        value: widget.negativeCount.toDouble(),
        color: AppColors.negative,
        radius: _touchedIndex == 1 ? 34 : 28,
        showTitle: false,
      ),
      PieChartSectionData(
        value: widget.neutralCount.toDouble(),
        color: AppColors.neutral,
        radius: _touchedIndex == 2 ? 34 : 28,
        showTitle: false,
      ),
    ];

    return Column(
      children: [
        SizedBox(
          height: widget.size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: widget.size * 0.30,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, response) {
                      setState(() {
                        if (!event.isInterestedForInteractions ||
                            response == null ||
                            response.touchedSection == null) {
                          _touchedIndex = -1;
                        } else {
                          _touchedIndex =
                              response.touchedSection!.touchedSectionIndex;
                        }
                      });
                    },
                  ),
                  sections: sections,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppFormatters.percentage(posPct),
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  Text(
                    'Positive',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: semantic.textMuted,
                        ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _DonutLegendRow(
          label: 'Positive',
          count: widget.positiveCount,
          percentage: posPct,
          color: AppColors.positive,
        ),
        const SizedBox(height: 8),
        _DonutLegendRow(
          label: 'Negative',
          count: widget.negativeCount,
          percentage: negPct,
          color: AppColors.negative,
        ),
        const SizedBox(height: 8),
        _DonutLegendRow(
          label: 'Neutral',
          count: widget.neutralCount,
          percentage: neuPct,
          color: AppColors.neutral,
        ),
      ],
    );
  }
}

class _DonutLegendRow extends StatelessWidget {
  const _DonutLegendRow({
    required this.label,
    required this.count,
    required this.percentage,
    required this.color,
  });

  final String label;
  final int count;
  final double percentage;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semanticColors;
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: semantic.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
          ),
        ),
        Text(
          AppFormatters.count(count),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: semantic.textMuted,
              ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 48,
          child: Text(
            AppFormatters.percentage(percentage),
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
      ],
    );
  }
}
