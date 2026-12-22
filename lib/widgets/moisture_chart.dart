import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/plant_models.dart';
import '../theme/app_theme.dart';

class MoistureChart extends StatefulWidget {
  const MoistureChart({
    super.key,
    required this.points,
    required this.metric,
    required this.period,
    required this.thresholdPct,
  });

  final List<HistoryPoint> points;
  final HistoryMetric metric;
  final HistoryPeriod period;
  final int thresholdPct;

  @override
  State<MoistureChart> createState() => _MoistureChartState();
}

class _MoistureChartState extends State<MoistureChart> {
  int? _selectedIndex;

  double _valueFor(HistoryPoint p) {
    switch (widget.metric) {
      case HistoryMetric.soilMoisture:
        return p.soilMoisturePct;
      case HistoryMetric.temperature:
        return p.temperatureC;
      case HistoryMetric.tankLevel:
        return p.tankLevelPct;
    }
  }

  String _unitLabel() {
    switch (widget.metric) {
      case HistoryMetric.soilMoisture:
        return '%';
      case HistoryMetric.temperature:
        return '°C';
      case HistoryMetric.tankLevel:
        return '%';
    }
  }

  Color _lineColor() {
    switch (widget.metric) {
      case HistoryMetric.soilMoisture:
        return AppColors.leafGreen;
      case HistoryMetric.temperature:
        return const Color(0xFFD97724);
      case HistoryMetric.tankLevel:
        return AppColors.waterBlue;
    }
  }

  @override
  void didUpdateWidget(covariant MoistureChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.metric != widget.metric ||
        oldWidget.period != widget.period) {
      _selectedIndex = null;
    } else if (_selectedIndex != null &&
        _selectedIndex! >= widget.points.length) {
      _selectedIndex = null;
    }
  }

  void _selectAt(Offset localPos, double width) {
    if (widget.points.isEmpty) return;
    const leftPad = 40.0;
    const rightPad = 12.0;
    final plotWidth = math.max(1.0, width - leftPad - rightPad);
    final t = ((localPos.dx - leftPad) / plotWidth).clamp(0.0, 1.0);
    final idx = (t * (widget.points.length - 1)).round();
    if (_selectedIndex != idx) {
      HapticFeedback.selectionClick();
      setState(() => _selectedIndex = idx);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.points.isEmpty) {
      return Container(
        height: 210,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.well,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          'Seçili aralıkta henüz ölçüm yok.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    final values = widget.points.map(_valueFor).toList();
    double minY;
    double maxY;
    switch (widget.metric) {
      case HistoryMetric.soilMoisture:
      case HistoryMetric.tankLevel:
        minY = 0;
        maxY = 100;
        break;
      case HistoryMetric.temperature:
        minY = (values.reduce(math.min) - 3).floorToDouble().clamp(-10, 40);
        maxY = (values.reduce(math.max) + 3).ceilToDouble().clamp(10, 55);
        break;
    }

    final selectedPoint =
        _selectedIndex != null ? widget.points[_selectedIndex!] : null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AnimatedSwitcher(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          child: selectedPoint == null
              ? const Padding(
                  key: ValueKey('chart_hint'),
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Detay görmek için grafiğe dokunun veya kaydırın',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textTertiary,
                    ),
                  ),
                )
              : GestureDetector(
                  key: ValueKey(_selectedIndex),
                  onTap: () => setState(() => _selectedIndex = null),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.obsidian,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _selectedSummary(selectedPoint),
                            style: const TextStyle(
                              color: AppColors.textOnDark,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        if (selectedPoint.watered)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.waterBlue,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Sulandı',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            return GestureDetector(
              onTapDown: (d) => _selectAt(d.localPosition, constraints.maxWidth),
              onHorizontalDragUpdate: (d) =>
                  _selectAt(d.localPosition, constraints.maxWidth),
              child: SizedBox(
                height: 215,
                width: double.infinity,
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('${widget.metric.name}_${widget.period.name}'),
                  tween: Tween<double>(begin: 0.0, end: 1.0),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 480),
                  curve: Curves.easeOutCubic,
                  builder: (context, reveal, _) {
                    return CustomPaint(
                      painter: _ChartPainter(
                        points: widget.points,
                        values: values,
                        minY: minY,
                        maxY: maxY,
                        unit: _unitLabel(),
                        lineColor: _lineColor(),
                        showThresholdAndWaterDots:
                            widget.metric == HistoryMetric.soilMoisture,
                        thresholdPct: widget.thresholdPct.toDouble(),
                        selectedIndex: _selectedIndex,
                        reveal: reveal,
                      ),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  String _selectedSummary(HistoryPoint p) {
    final base = '${_formatFullTime(p.timestamp)}   ${_formatValue(_valueFor(p))}';
    if (widget.metric == HistoryMetric.soilMoisture) {
      return '$base   ·   ${p.temperatureC.toStringAsFixed(1)} °C';
    }
    return base;
  }

  String _formatValue(double v) {
    if (widget.metric == HistoryMetric.temperature) {
      return '${v.toStringAsFixed(1)} ${_unitLabel()}';
    }
    return '%${v.round()}';
  }

  String _formatFullTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd.$mm $hh:$min';
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.points,
    required this.values,
    required this.minY,
    required this.maxY,
    required this.unit,
    required this.lineColor,
    required this.showThresholdAndWaterDots,
    required this.thresholdPct,
    required this.selectedIndex,
    required this.reveal,
  });

  final List<HistoryPoint> points;
  final List<double> values;
  final double minY;
  final double maxY;
  final String unit;
  final Color lineColor;
  final bool showThresholdAndWaterDots;
  final double thresholdPct;
  final int? selectedIndex;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    const leftPad = 40.0;
    const rightPad = 12.0;
    const topPad = 12.0;
    const bottomPad = 24.0;

    final plotRect = Rect.fromLTWH(
      leftPad,
      topPad,
      math.max(1.0, size.width - leftPad - rightPad),
      math.max(1.0, size.height - topPad - bottomPad),
    );

    final gridPaint = Paint()
      ..color = AppColors.hairline
      ..strokeWidth = 0.8;

    const textStyle = TextStyle(
      color: AppColors.textTertiary,
      fontSize: 10.5,
      fontFeatures: [FontFeature.tabularFigures()],
    );

    const steps = 4;
    for (int i = 0; i <= steps; i++) {
      final frac = i / steps;
      final y = plotRect.bottom - frac * plotRect.height;
      canvas.drawLine(
        Offset(plotRect.left, y),
        Offset(plotRect.right, y),
        gridPaint,
      );
      final val = minY + frac * (maxY - minY);
      final label = unit == '%' ? '%${val.round()}' : val.toStringAsFixed(0);
      final tp = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: leftPad - 6);
      tp.paint(canvas, Offset(leftPad - tp.width - 6, y - tp.height / 2));
    }

    if (points.length >= 2) {
      final indices = [0, points.length ~/ 2, points.length - 1];
      for (final idx in indices) {
        final x =
            plotRect.left + (idx / (points.length - 1)) * plotRect.width;
        final dt = points[idx].timestamp;
        final spanHours =
            points.last.timestamp.difference(points.first.timestamp).inHours;
        final lbl = spanHours <= 36
            ? '${dt.hour.toString().padLeft(2, '0')}:00'
            : '${dt.day.toString().padLeft(2, '0')}.${dt.month.toString().padLeft(2, '0')}';
        final tp = TextPainter(
          text: TextSpan(text: lbl, style: textStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final dx = (x - tp.width / 2).clamp(
          plotRect.left,
          plotRect.right - tp.width,
        );
        tp.paint(canvas, Offset(dx, plotRect.bottom + 6));
      }
    }

    if (showThresholdAndWaterDots &&
        thresholdPct >= minY &&
        thresholdPct <= maxY) {
      final frac = (thresholdPct - minY) / (maxY - minY);
      final ty = plotRect.bottom - frac * plotRect.height;
      final dashPaint = Paint()
        ..color = AppColors.alertRed.withValues(alpha: 0.65)
        ..strokeWidth = 1.2;
      const dashW = 5.0;
      const gapW = 4.0;
      double x = plotRect.left;
      while (x < plotRect.right) {
        final end = math.min(x + dashW, plotRect.right);
        canvas.drawLine(Offset(x, ty), Offset(end, ty), dashPaint);
        x += dashW + gapW;
      }

      final tp = TextPainter(
        text: TextSpan(
          text: 'eşik %${thresholdPct.round()}',
          style: const TextStyle(
            color: AppColors.alertRed,
            fontSize: 10,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(plotRect.right - tp.width, ty - tp.height - 2));
    }

    final coords = <Offset>[];
    final yRange = math.max(0.001, maxY - minY);
    for (int i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? plotRect.center.dx
          : plotRect.left + (i / (values.length - 1)) * plotRect.width;
      final normY = ((values[i] - minY) / yRange).clamp(0.0, 1.0);
      final y = plotRect.bottom - (normY * reveal) * plotRect.height;
      coords.add(Offset(x, y));
    }

    if (coords.length >= 2) {
      final linePath = Path()..moveTo(coords.first.dx, coords.first.dy);
      for (int i = 1; i < coords.length; i++) {
        final prev = coords[i - 1];
        final curr = coords[i];
        final midX = (prev.dx + curr.dx) / 2;
        linePath.cubicTo(midX, prev.dy, midX, curr.dy, curr.dx, curr.dy);
      }

      final fillPath = Path.from(linePath)
        ..lineTo(coords.last.dx, plotRect.bottom)
        ..lineTo(coords.first.dx, plotRect.bottom)
        ..close();

      final fillPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            lineColor.withValues(alpha: 0.18),
            lineColor.withValues(alpha: 0.0),
          ],
        ).createShader(plotRect);
      canvas.drawPath(fillPath, fillPaint);

      final strokePaint = Paint()
        ..color = lineColor
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(linePath, strokePaint);
    }

    if (showThresholdAndWaterDots) {
      final dotFill = Paint()..color = AppColors.waterBlue;
      final dotBorder = Paint()
        ..color = Colors.white
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke;

      for (int i = 0; i < points.length; i++) {
        if (points[i].watered) {
          canvas.drawCircle(coords[i], 4.5, dotFill);
          canvas.drawCircle(coords[i], 4.5, dotBorder);
        }
      }
    }

    if (selectedIndex != null &&
        selectedIndex! >= 0 &&
        selectedIndex! < coords.length) {
      final pt = coords[selectedIndex!];
      canvas.drawLine(
        Offset(pt.dx, plotRect.top),
        Offset(pt.dx, plotRect.bottom),
        Paint()
          ..color = AppColors.obsidian.withValues(alpha: 0.25)
          ..strokeWidth = 1.1,
      );
      canvas.drawCircle(pt, 6, Paint()..color = AppColors.obsidian);
      canvas.drawCircle(pt, 2.8, Paint()..color = AppColors.sproutLime);
    }
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.thresholdPct != thresholdPct ||
        oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.lineColor != lineColor ||
        oldDelegate.reveal != reveal;
  }
}
