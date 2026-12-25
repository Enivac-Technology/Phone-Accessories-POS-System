import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';

enum RevenuePeriod {
  daily('Daily'),
  monthly('Monthly'),
  yearly('Yearly');

  final String label;
  const RevenuePeriod(this.label);
}

class RevenueEntry {
  final DateTime date;
  final double amount;

  const RevenueEntry({required this.date, required this.amount});
}

class RevenueChartCard extends StatefulWidget {
  final String title;
  final String subtitle;
  final List<RevenueEntry> entries;
  final Color primaryColor;
  final Color accentColor;

  const RevenueChartCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.entries,
    this.primaryColor = AppTheme.primary,
    this.accentColor = AppTheme.secondary,
  });

  @override
  State<RevenueChartCard> createState() => _RevenueChartCardState();
}

class _RevenueChartCardState extends State<RevenueChartCard> {
  RevenuePeriod _period = RevenuePeriod.daily;

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  String _compactAmount(double value) {
    if (value <= 0) return '';
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1)}M';
    }
    if (value >= 1000) {
      final k = value / 1000;
      return k >= 10 ? '${k.toStringAsFixed(0)}k' : '${k.toStringAsFixed(1)}k';
    }
    return value.toStringAsFixed(0);
  }

  List<({String label, String tooltipLabel, double total, bool isCurrent})>
      _buildBuckets() {
    final now = DateTime.now();

    switch (_period) {
      case RevenuePeriod.daily:
        return List.generate(7, (i) {
          final d = DateTime(now.year, now.month, now.day)
              .subtract(Duration(days: 6 - i));
          final total = widget.entries
              .where((e) => _isSameDay(e.date, d))
              .fold<double>(0, (sum, e) => sum + e.amount);
          return (
            label: DateFormat('EEE').format(d),
            tooltipLabel: Formatters.date(d),
            total: total,
            isCurrent: _isSameDay(d, now),
          );
        });

      case RevenuePeriod.monthly:
        return List.generate(12, (i) {
          final offset = 11 - i;
          final m = DateTime(now.year, now.month - offset, 1);
          final total = widget.entries
              .where((e) => e.date.year == m.year && e.date.month == m.month)
              .fold<double>(0, (sum, e) => sum + e.amount);
          return (
            label: DateFormat('MMM').format(m),
            tooltipLabel: DateFormat('MMMM yyyy').format(m),
            total: total,
            isCurrent: m.year == now.year && m.month == now.month,
          );
        });

      case RevenuePeriod.yearly:
        return List.generate(5, (i) {
          final y = now.year - (4 - i);
          final total = widget.entries
              .where((e) => e.date.year == y)
              .fold<double>(0, (sum, e) => sum + e.amount);
          return (
            label: '$y',
            tooltipLabel: 'Year $y',
            total: total,
            isCurrent: y == now.year,
          );
        });
    }
  }

  String _periodHint() {
    switch (_period) {
      case RevenuePeriod.daily:
        return 'Last 7 days';
      case RevenuePeriod.monthly:
        return 'Last 12 months';
      case RevenuePeriod.yearly:
        return 'Last 5 years';
    }
  }

  @override
  Widget build(BuildContext context) {
    final buckets = _buildBuckets();
    final periodTotal = buckets.fold<double>(0, (sum, b) => sum + b.total);
    final maxVal = buckets.fold<double>(
      0,
      (max, b) => b.total > max ? b.total : max,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.subtitle} • ${_periodHint()}',
                      style: TextStyle(
                        color: Colors.grey.shade600,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ...RevenuePeriod.values.map((p) {
                      final selected = _period == p;
                      return ChoiceChip(
                        label: Text(
                          p.label,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: selected
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        visualDensity: VisualDensity.compact,
                        selected: selected,
                        onSelected: (_) => setState(() => _period = p),
                      );
                    }),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: widget.primaryColor.withValues(alpha: 0.09),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        Formatters.currency(periodTotal),
                        style: TextStyle(
                          color: widget.primaryColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 175,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: buckets.map((b) {
                  final ratio = maxVal > 0 ? (b.total / maxVal) : 0.0;
                  final barHeight =
                      maxVal > 0 ? (110 * ratio).clamp(6.0, 110.0) : 6.0;
                  final compact = _compactAmount(b.total);

                  return Expanded(
                    child: Tooltip(
                      message:
                          '${b.tooltipLabel}: ${Formatters.currency(b.total)}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (compact.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                compact,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: b.isCurrent
                                      ? widget.primaryColor
                                      : Colors.grey.shade700,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            width: _period == RevenuePeriod.monthly ? 18 : 26,
                            height: barHeight,
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: b.isCurrent
                                    ? [widget.accentColor, widget.primaryColor]
                                    : [
                                        widget.primaryColor
                                            .withValues(alpha: 0.72),
                                        widget.primaryColor
                                            .withValues(alpha: 0.35),
                                      ],
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            b.label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: b.isCurrent
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: b.isCurrent
                                  ? widget.primaryColor
                                  : Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
