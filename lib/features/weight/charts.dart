// The Weight page's charts (3c, D-102, D-103), drawn with CustomPaint: one
// line each, in the theme's primary colour; grid, axes and words in the text
// colours. A tap picks the nearest point; the page shows its numbers above
// the chart (the phone's stand-in for a hover tooltip).

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;

import '../../domain/body/series.dart';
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

/// The first and last day under a plot.
void _dayEnds(Canvas canvas, Size size, Day from, Day to, TextStyle? label) {
  final f = DateFormat('d MMM');
  final a = _text(f.format(from.localMidnight), label);
  a.paint(canvas, Offset(_left, size.height - a.height));
  final b = _text(f.format(to.localMidnight), label);
  b.paint(
    canvas,
    Offset(size.width - _right - b.width, size.height - b.height),
  );
}

/// Where [d] sits across a plot of [width] from [from] to [to].
double _xOf(Day d, Day from, Day to, double width) =>
    _left +
    (width - _left - _right) * d.difference(from) / max(1, to.difference(from));

/// The index of the day in [days] closest to [x]; -1 for none.
int _nearest(Iterable<Day> days, double x, double Function(Day) xOf) {
  var best = -1;
  var gap = double.infinity;
  for (final (i, d) in days.indexed) {
    final g = (xOf(d) - x).abs();
    if (g < gap) {
      best = i;
      gap = g;
    }
  }
  return best;
}

/// The picked point: a line down the plot and a full dot with a ring of
/// the surface around it.
void _picked(
  Canvas canvas,
  Offset o,
  double top,
  double bottom,
  ColorScheme c,
) {
  canvas.drawLine(
    Offset(o.dx, top),
    Offset(o.dx, bottom),
    Paint()
      ..color = c.outline
      ..strokeWidth = 1,
  );
  canvas.drawCircle(o, 6.5, Paint()..color = c.surface);
  canvas.drawCircle(o, 5, Paint()..color = c.primary);
}

Paint _linePaint(ColorScheme c) => Paint()
  ..color = c.primary
  ..style = PaintingStyle.stroke
  ..strokeWidth = 2
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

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

  double _x(Day d, double width) => _xOf(d, from, to, width);

  /// The weigh-in closest to [x].
  int nearest(double x, double width) =>
      _nearest(points.map((p) => p.day), x, (d) => _x(d, width));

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
    _dayEnds(canvas, size, from, to, label);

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
      canvas.drawPath(path, _linePaint(colors));
    }
    if (selected case final i? when i < points.length) {
      final p = points[i];
      _picked(
        canvas,
        Offset(_x(p.day, size.width), y(p.grams / unit.grams)),
        _top,
        _top + plotH,
        colors,
      );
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

/// A line of one number a day (calories, protein, fat or carbs) from [from]
/// to [to], broken where a day (or week) has nothing, with [target] as a
/// dashed line. The scale starts at 0.
class DayLineChart extends StatelessWidget {
  const DayLineChart({
    super.key,
    required this.points,
    required this.from,
    required this.to,
    this.target,
    this.selected,
    this.onSelect,
    required this.semanticLabel,
  });

  /// Oldest first, within [from]..[to].
  final List<SeriesPoint> points;
  final Day from;
  final Day to;
  final double? target;

  /// The picked point's [SeriesPoint.day]; the same day is picked on every
  /// chart of the page.
  final Day? selected;
  final ValueChanged<Day>? onSelect;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) => Semantics(
        label: semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: points.isEmpty || onSelect == null
              ? null
              : (d) {
                  final i = _nearest(
                    points.map((p) => p.day),
                    d.localPosition.dx,
                    (day) => _xOf(day, from, to, box.maxWidth),
                  );
                  onSelect!(points[i].day);
                },
          child: CustomPaint(
            size: Size(box.maxWidth, _chartHeight * 0.8),
            painter: _LinePainter(
              points: points,
              from: from,
              to: to,
              target: target,
              selected: selected,
              colors: theme.colorScheme,
              label: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter({
    required this.points,
    required this.from,
    required this.to,
    required this.target,
    required this.selected,
    required this.colors,
    required this.label,
  });

  final List<SeriesPoint> points;
  final Day from;
  final Day to;
  final double? target;
  final Day? selected;
  final ColorScheme colors;
  final TextStyle? label;

  @override
  void paint(Canvas canvas, Size size) {
    final top = [for (final p in points) p.value, ?target].fold(0.0, max);
    final step = niceStep(max(top, 1) * 1.1);
    final hi = max(step, (top * 1.1 / step).ceil() * step);
    final plotH = size.height - _top - _bottom;
    double y(double v) => _top + plotH * (1 - v / hi);
    double x(Day d) => _xOf(d, from, to, size.width);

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
    _dayEnds(canvas, size, from, to, label);

    // The target: a dashed line in the axis colour, under the data.
    final targetY = switch (target) {
      final t? when t > 0 => y(t),
      _ => null,
    };
    if (targetY != null) {
      final line = Paint()
        ..color = colors.onSurfaceVariant
        ..strokeWidth = 1.5;
      for (var dx = _left; dx < size.width - _right; dx += 8) {
        canvas.drawLine(
          Offset(dx, targetY),
          Offset(min(dx + 4, size.width - _right), targetY),
          line,
        );
      }
    }

    // The line, broken at each gap.
    final path = Path();
    for (final p in points) {
      final o = Offset(x(p.day), y(p.value));
      p.gapBefore || p == points.first
          ? path.moveTo(o.dx, o.dy)
          : path.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(path, _linePaint(colors));
    // A dot on each point while there's room (31 points at most: a month
    // of days, 3 months of weeks), and always on one with no neighbour,
    // which has no line to show it.
    final dot = Paint()..color = colors.primary;
    final few = points.length <= 31;
    for (final (i, p) in points.indexed) {
      final alone =
          (i == 0 || p.gapBefore) &&
          (i == points.length - 1 || points[i + 1].gapBefore);
      if (few || alone) {
        canvas.drawCircle(Offset(x(p.day), y(p.value)), 3, dot);
      }
    }
    for (final p in points) {
      if (p.day == selected) {
        _picked(
          canvas,
          Offset(x(p.day), y(p.value)),
          _top,
          _top + plotH,
          colors,
        );
      }
    }
    // The target's name at its right end, last, so nothing crosses it.
    if (targetY != null) {
      final name = _text('Target', label);
      final at = Offset(
        size.width - _right - name.width,
        targetY - name.height - 1,
      );
      canvas.drawRect(
        (at & Size(name.width, name.height)).inflate(2),
        Paint()..color = colors.surfaceContainerHigh,
      );
      name.paint(canvas, at);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.points != points ||
      old.from != from ||
      old.to != to ||
      old.target != target ||
      old.selected != selected ||
      old.colors != colors;
}
