// The Weight page's charts (3c, D-102), drawn with CustomPaint: one series
// each, in the theme's primary colour; grid, axes and words in the text
// colours. A tap picks a dot or a bar; the page shows its numbers above the
// chart (the phone's stand-in for a hover tooltip).

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../domain/body/trend.dart';
import '../../domain/body/weight.dart';
import '../../domain/planner/day.dart';

const _chartHeight = 180.0;
const _left = 40.0;
const _bottom = 22.0;
const _top = 8.0;
const _right = 8.0;

/// Round steps for an axis: 0.5, 1, 2, 5, 10, … about [span] / 3 apart.
double niceStep(double span) {
  final raw = span / 3;
  final mag = pow(10, (log(raw) / ln10).floor()).toDouble();
  for (final m in const [1.0, 2.0, 5.0, 10.0]) {
    if (raw <= m * mag) return m * mag;
  }
  return 10 * mag;
}

String _tick(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

TextPainter _text(String s, TextStyle? style) => TextPainter(
  text: TextSpan(text: s, style: style),
  textDirection: TextDirection.ltr,
)..layout();

/// Weight over [from]..[to]: a dot for each weigh-in, the trend as a line.
class WeightChart extends StatelessWidget {
  const WeightChart({
    super.key,
    required this.points,
    required this.from,
    required this.to,
    required this.unit,
    this.selected,
    this.onSelect,
  });

  /// Oldest first, within [from]..[to].
  final List<TrendPoint> points;
  final Day from;
  final Day to;
  final WeightUnit unit;
  final int? selected;
  final ValueChanged<int>? onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final painter = _WeightPainter(
          points: points,
          from: from,
          to: to,
          unit: unit,
          selected: selected,
          colors: theme.colorScheme,
          label: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        );
        return Semantics(
          label: 'Weight chart, ${points.length} weigh-ins',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: points.isEmpty || onSelect == null
                ? null
                : (d) => onSelect!(
                    painter.nearest(d.localPosition.dx, box.maxWidth),
                  ),
            child: CustomPaint(
              size: Size(box.maxWidth, _chartHeight),
              painter: painter,
            ),
          ),
        );
      },
    );
  }
}

class _WeightPainter extends CustomPainter {
  _WeightPainter({
    required this.points,
    required this.from,
    required this.to,
    required this.unit,
    required this.selected,
    required this.colors,
    required this.label,
  });

  final List<TrendPoint> points;
  final Day from;
  final Day to;
  final WeightUnit unit;
  final int? selected;
  final ColorScheme colors;
  final TextStyle? label;

  int get _days => max(1, to.difference(from));

  double _x(Day d, double width) =>
      _left + (width - _left - _right) * d.difference(from) / _days;

  /// The weigh-in closest to [x].
  int nearest(double x, double width) {
    var best = 0;
    for (var i = 1; i < points.length; i++) {
      if ((_x(points[i].day, width) - x).abs() <
          (_x(points[best].day, width) - x).abs()) {
        best = i;
      }
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final values = [
      for (final p in points) ...[p.grams / unit.grams, p.trend / unit.grams],
    ];
    if (values.isEmpty) return;
    var lo = values.reduce(min);
    var hi = values.reduce(max);
    // At least 2 lb or 1 kg tall, so a small wobble doesn't fill the chart.
    final least = unit == WeightUnit.lb ? 2.0 : 1.0;
    if (hi - lo < least) {
      final mid = (hi + lo) / 2;
      lo = mid - least / 2;
      hi = mid + least / 2;
    }
    final step = niceStep(hi - lo);
    lo = (lo / step).floor() * step;
    hi = (hi / step).ceil() * step;
    final plotH = size.height - _top - _bottom;
    double y(double v) => _top + plotH * (1 - (v - lo) / (hi - lo));

    // Grid and its numbers, quiet.
    final grid = Paint()
      ..color = colors.outlineVariant
      ..strokeWidth = 1;
    for (var v = lo; v <= hi + step / 2; v += step) {
      canvas.drawLine(
        Offset(_left, y(v)),
        Offset(size.width - _right, y(v)),
        grid,
      );
      final t = _text(_tick(v), label);
      t.paint(canvas, Offset(_left - 6 - t.width, y(v) - t.height / 2));
    }
    // The first and last day under the plot.
    final f = DateFormat('d MMM');
    final a = _text(f.format(from.localMidnight), label);
    a.paint(canvas, Offset(_left, size.height - a.height));
    final b = _text(f.format(to.localMidnight), label);
    b.paint(
      canvas,
      Offset(size.width - _right - b.width, size.height - b.height),
    );

    // Each weigh-in: a dot in a lighter tint, so the trend reads first.
    final dot = Paint()..color = colors.primary.withValues(alpha: 0.45);
    for (final p in points) {
      canvas.drawCircle(
        Offset(_x(p.day, size.width), y(p.grams / unit.grams)),
        3.5,
        dot,
      );
    }
    // The trend: one 2 dp line.
    if (points.length > 1) {
      final path = Path();
      for (final (i, p) in points.indexed) {
        final o = Offset(_x(p.day, size.width), y(p.trend / unit.grams));
        i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors.primary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    // The picked one: a full dot with a ring of the surface around it.
    if (selected case final i? when i < points.length) {
      final p = points[i];
      final o = Offset(_x(p.day, size.width), y(p.grams / unit.grams));
      canvas.drawLine(
        Offset(o.dx, _top),
        Offset(o.dx, _top + plotH),
        grid..color = colors.outline,
      );
      canvas.drawCircle(o, 6.5, Paint()..color = colors.surface);
      canvas.drawCircle(o, 5, Paint()..color = colors.primary);
    }
  }

  @override
  bool shouldRepaint(_WeightPainter old) =>
      old.points != points ||
      old.from != from ||
      old.to != to ||
      old.unit != unit ||
      old.selected != selected ||
      old.colors != colors;
}

/// A bar a day for [days], [values] null where there's nothing to show,
/// and [target] as a dashed line.
class DayBarChart extends StatelessWidget {
  const DayBarChart({
    super.key,
    required this.days,
    required this.values,
    required this.today,
    this.target,
    this.selected,
    this.onSelect,
    required this.semanticLabel,
  });

  final List<Day> days;
  final List<double?> values;
  final Day today;
  final double? target;
  final int? selected;
  final ValueChanged<int>? onSelect;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final slot = (box.maxWidth - _left - _right) / days.length;
        return Semantics(
          label: semanticLabel,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: onSelect == null
                ? null
                : (d) {
                    final i = ((d.localPosition.dx - _left) / slot).floor();
                    if (i >= 0 && i < days.length && values[i] != null) {
                      onSelect!(i);
                    }
                  },
            child: CustomPaint(
              size: Size(box.maxWidth, _chartHeight * 0.8),
              painter: _BarPainter(
                days: days,
                values: values,
                today: today,
                target: target,
                selected: selected,
                colors: theme.colorScheme,
                label: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _BarPainter extends CustomPainter {
  _BarPainter({
    required this.days,
    required this.values,
    required this.today,
    required this.target,
    required this.selected,
    required this.colors,
    required this.label,
  });

  final List<Day> days;
  final List<double?> values;
  final Day today;
  final double? target;
  final int? selected;
  final ColorScheme colors;
  final TextStyle? label;

  @override
  void paint(Canvas canvas, Size size) {
    final top = [...values.whereType<double>(), ?target].fold(0.0, max);
    final step = niceStep(max(top, 1) * 1.1);
    final hi = max(step, (top * 1.1 / step).ceil() * step);
    final plotH = size.height - _top - _bottom;
    double y(double v) => _top + plotH * (1 - v / hi);
    final slot = (size.width - _left - _right) / days.length;

    final grid = Paint()
      ..color = colors.outlineVariant
      ..strokeWidth = 1;
    for (var v = 0.0; v <= hi + step / 2; v += step) {
      canvas.drawLine(
        Offset(_left, y(v)),
        Offset(size.width - _right, y(v)),
        grid,
      );
      final t = _text(NumberFormat.decimalPattern().format(v.round()), label);
      t.paint(canvas, Offset(_left - 6 - t.width, y(v) - t.height / 2));
    }

    for (final (i, d) in days.indexed) {
      final x = _left + slot * i;
      final letter = _text(
        DateFormat('EEEEE').format(d.localMidnight),
        d == today ? label?.copyWith(fontWeight: FontWeight.w800) : label,
      );
      letter.paint(
        canvas,
        Offset(x + (slot - letter.width) / 2, size.height - letter.height),
      );
      final v = values[i];
      if (v == null || v <= 0) continue;
      // 2 dp of surface between bars at the least; 4 dp round tops.
      final w = min(28.0, slot - 8);
      final rect = Rect.fromLTRB(
        x + (slot - w) / 2,
        y(v),
        x + (slot + w) / 2,
        y(0),
      );
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(4),
        ),
        Paint()
          ..color = selected == null || selected == i
              ? colors.primary
              : colors.primary.withValues(alpha: 0.45),
      );
    }

    // The target: a dashed line in the axis colour, named at its right end.
    if (target case final t? when t > 0) {
      final line = Paint()
        ..color = colors.onSurfaceVariant
        ..strokeWidth = 1.5;
      for (var x = _left; x < size.width - _right; x += 8) {
        canvas.drawLine(
          Offset(x, y(t)),
          Offset(min(x + 4, size.width - _right), y(t)),
          line,
        );
      }
      final name = _text('Target', label);
      final at = Offset(
        size.width - _right - name.width,
        y(t) - name.height - 1,
      );
      canvas.drawRect(
        (at & Size(name.width, name.height)).inflate(2),
        Paint()..color = colors.surfaceContainerHigh,
      );
      name.paint(canvas, at);
    }
  }

  @override
  bool shouldRepaint(_BarPainter old) =>
      old.days != days ||
      old.values != values ||
      old.target != target ||
      old.selected != selected ||
      old.colors != colors ||
      old.today != today;
}
