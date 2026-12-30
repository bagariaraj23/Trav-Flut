import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tripthread/models/expense.dart';
import 'package:tripthread/utils/expense_analytics.dart';
import 'package:tripthread/utils/expense_category_style.dart';
import 'package:tripthread/utils/locale_dates.dart';
import 'package:tripthread/utils/money.dart';

class SpendBreakdown extends StatelessWidget {
  final List<TripExpense> expenses;
  final String currency;
  final String? selectedCategory;
  final ValueChanged<String?> onSelectCategory;
  final String Function(String userId) nameFor;

  const SpendBreakdown({
    super.key,
    required this.expenses,
    required this.currency,
    required this.selectedCategory,
    required this.onSelectCategory,
    required this.nameFor,
  });

  @override
  Widget build(BuildContext context) {
    if (expenses.isEmpty) return const SizedBox.shrink();

    final categories = spendByCategory(expenses);
    final payers = spendByPayer(expenses);
    final days = spendByDay(expenses);
    final total = expenseTotalMinor(expenses);
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Spend overview', style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 112,
                      height: 112,
                      child: CustomPaint(
                        painter: _DonutPainter(
                          slices: [
                            for (final row in categories)
                              _DonutSlice(
                                color: expenseCategoryStyle(row.category).color,
                                value: row.amountMinor.toDouble(),
                              ),
                          ],
                          trackColor: scheme.outlineVariant.withValues(alpha: 0.45),
                        ),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatMoneyMinor(total, currency: currency),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              Text(
                                '${expenses.length} ${expenses.length == 1 ? 'bill' : 'bills'}',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        children: [
                          for (final row in categories)
                            _CategoryLegendRow(
                              spend: row,
                              totalMinor: total,
                              currency: currency,
                              selected: selectedCategory == row.category,
                              onTap: () => onSelectCategory(
                                selectedCategory == row.category ? null : row.category,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (days.length > 1) ...[
                  const SizedBox(height: 16),
                  Text(
                    'By day',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 72,
                    child: _DayBars(days: days),
                  ),
                ],
              ],
            ),
          ),
        ),
        if (payers.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Who paid', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                children: [
                  for (final payer in payers)
                    _PayerBar(
                      name: nameFor(payer.userId),
                      amountMinor: payer.amountMinor,
                      count: payer.count,
                      totalMinor: total,
                      currency: currency,
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CategoryLegendRow extends StatelessWidget {
  final CategorySpend spend;
  final int totalMinor;
  final String currency;
  final bool selected;
  final VoidCallback onTap;

  const _CategoryLegendRow({
    required this.spend,
    required this.totalMinor,
    required this.currency,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final style = expenseCategoryStyle(spend.category);
    final pct = (spend.shareOf(totalMinor) * 100).round();
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: style.color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                style.label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
              ),
            ),
            Text(
              '$pct%',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(width: 8),
            Text(
              formatMoneyMinor(spend.amountMinor, currency: currency),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _PayerBar extends StatelessWidget {
  final String name;
  final int amountMinor;
  final int count;
  final int totalMinor;
  final String currency;

  const _PayerBar({
    required this.name,
    required this.amountMinor,
    required this.count,
    required this.totalMinor,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final fraction = totalMinor <= 0 ? 0.0 : amountMinor / totalMinor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name)),
              Text(
                formatMoneyMinor(amountMinor, currency: currency),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: fraction.clamp(0, 1),
              minHeight: 7,
              backgroundColor: Theme.of(context).colorScheme.outlineVariant.withValues(
                    alpha: 0.4,
                  ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$count ${count == 1 ? 'expense' : 'expenses'}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

class _DayBars extends StatelessWidget {
  final List<DaySpend> days;

  const _DayBars({required this.days});

  @override
  Widget build(BuildContext context) {
    final maxAmount = days.fold<int>(0, (max, day) => math.max(max, day.amountMinor));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final day in days)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: maxAmount <= 0 ? 0 : day.amountMinor / maxAmount,
                        widthFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary.withValues(
                                  alpha: 0.85,
                                ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    LocaleDates.monthDay(day.day),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _DonutSlice {
  final Color color;
  final double value;

  const _DonutSlice({required this.color, required this.value});
}

class _DonutPainter extends CustomPainter {
  final List<_DonutSlice> slices;
  final Color trackColor;

  const _DonutPainter({required this.slices, required this.trackColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2;
    final stroke = radius * 0.28;
    final rect = Rect.fromCircle(center: center, radius: radius - stroke / 2);
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);

    final total = slices.fold<double>(0, (sum, slice) => sum + slice.value);
    if (total <= 0) return;

    var start = -math.pi / 2;
    for (final slice in slices) {
      final sweep = (slice.value / total) * math.pi * 2;
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.slices != slices || oldDelegate.trackColor != trackColor;
  }
}
