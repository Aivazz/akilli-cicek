import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Visual-only spring press scale using raw pointer events so it never competes
/// in the gesture arena with child Material/Cupertino buttons.
class PressScale extends StatefulWidget {
  const PressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scaleDown = 0.965,
    this.haptic = true,
  });

  final Widget child;
  final bool enabled;
  final double scaleDown;
  final bool haptic;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled && value) return;
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : (_pressed
            ? const Duration(milliseconds: 100)
            : const Duration(milliseconds: 220));

    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enabled
          ? (_) {
              _setPressed(true);
              if (widget.haptic) {
                HapticFeedback.lightImpact();
              }
            }
          : null,
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: (_pressed && widget.enabled) ? widget.scaleDown : 1.0,
        duration: duration,
        curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Tactile iOS spring-like press feedback + subtle haptic impact.
class TactilePress extends StatefulWidget {
  const TactilePress({
    super.key,
    required this.child,
    this.onTap,
    this.scaleDown = 0.965,
    this.haptic = true,
    this.borderRadius,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double scaleDown;
  final bool haptic;
  final BorderRadius? borderRadius;

  @override
  State<TactilePress> createState() => _TactilePressState();
}

class _TactilePressState extends State<TactilePress> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (widget.onTap == null) return;
    if (_pressed != value) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion
        ? Duration.zero
        : (_pressed
            ? const Duration(milliseconds: 100)
            : const Duration(milliseconds: 220));

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _setPressed(true),
      onTapUp: (_) => _setPressed(false),
      onTapCancel: () => _setPressed(false),
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) {
                HapticFeedback.lightImpact();
              }
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _pressed ? widget.scaleDown : 1.0,
        duration: duration,
        curve: _pressed ? Curves.easeOutCubic : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

/// Smooth rolling telemetry figure with tabular numerals.
class RollingNumber extends StatelessWidget {
  const RollingNumber({
    super.key,
    required this.value,
    required this.builder,
    this.duration = const Duration(milliseconds: 420),
  });

  final double value;
  final Widget Function(BuildContext context, double animatedValue) builder;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: value),
      duration: reduceMotion ? Duration.zero : duration,
      curve: Curves.easeOutCubic,
      builder: (context, val, _) => builder(context, val),
    );
  }
}

/// Authentic iOS grouped section with optional external header/trailing action,
/// crisp white group surface, and 0.5px indented hairlines.
class InsetGroupedSection extends StatelessWidget {
  const InsetGroupedSection({
    super.key,
    required this.children,
    this.header,
    this.trailingHeader,
    this.footer,
    this.padding = EdgeInsets.zero,
    this.dividerIndent = 16,
    this.radius = 16,
  });

  final List<Widget> children;
  final String? header;
  final Widget? trailingHeader;
  final String? footer;
  final EdgeInsetsGeometry padding;
  final double dividerIndent;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1) {
        items.add(
          Divider(
            height: 1,
            thickness: 0.6,
            indent: dividerIndent,
            endIndent: 0,
            color: AppColors.hairline,
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null || trailingHeader != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 4, 8),
            child: Row(
              children: [
                if (header != null)
                  Expanded(
                    child: Text(
                      header!,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ?trailingHeader,
              ],
            ),
          ),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            boxShadow: AppShadows.surface,
          ),
          child: Material(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(radius),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: padding,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: items,
              ),
            ),
          ),
        ),
        if (footer != null && footer!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 8, 6, 0),
            child: Text(
              footer!,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppColors.textSecondary,
                height: 1.35,
              ),
            ),
          ),
      ],
    );
  }
}

/// Inline borderless iOS Settings row with left label and right/full input.
class SettingsFieldRow extends StatelessWidget {
  const SettingsFieldRow({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.obscureText = false,
    this.keyboardType,
    this.textAlign = TextAlign.end,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final bool obscureText;
  final TextInputType? keyboardType;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: controller,
              obscureText: obscureText,
              keyboardType: keyboardType,
              textAlign: textAlign,
              style: const TextStyle(
                fontSize: 14.5,
                color: AppColors.textSecondary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: const TextStyle(
                  fontSize: 14,
                  color: AppColors.textTertiary,
                ),
                filled: false,
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Authentic iOS Settings full-width tappable action row.
class SettingsActionRow extends StatelessWidget {
  const SettingsActionRow({
    super.key,
    required this.label,
    required this.onTap,
    this.color = AppColors.waterBlue,
    this.loading = false,
    this.showChevron = false,
    this.trailingText,
  });

  final String label;
  final VoidCallback? onTap;
  final Color color;
  final bool loading;
  final bool showChevron;
  final String? trailingText;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: loading ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13.5),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: loading ? AppColors.textTertiary : color,
                ),
              ),
            ),
            if (loading)
              const CupertinoActivityIndicator(radius: 9)
            else if (trailingText != null)
              Text(
                trailingText!,
                style: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textTertiary,
                ),
              )
            else if (showChevron)
              const Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: AppColors.textTertiary,
              ),
          ],
        ),
      ),
    );
  }
}

/// Authentic iOS sliding-capsule segmented control.
class SlidingSegmentControl<T> extends StatelessWidget {
  const SlidingSegmentControl({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
  });

  final List<({T value, String label})> items;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final selectedIdx =
        items.indexWhere((e) => e.value == selected).clamp(0, items.length - 1);
    final count = items.length;
    final alignX =
        count <= 1 ? 0.0 : -1.0 + (2.0 * selectedIdx / (count - 1));

    return Container(
      height: 40,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.well,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(alignX, 0),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 1 / count,
              heightFactor: 1,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: AppShadows.pillThumb,
                ),
              ),
            ),
          ),
          Row(
            children: items.map((item) {
              final isActive = item.value == selected;
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (!isActive) {
                      HapticFeedback.selectionClick();
                      onChanged(item.value);
                    }
                  },
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            isActive ? FontWeight.w600 : FontWeight.w500,
                        color: isActive
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                        letterSpacing: -0.1,
                      ),
                      child: Text(
                        item.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

/// Vertical water tank vessel filling from the bottom up with a calm wave surface.
class VerticalLiquidTank extends StatefulWidget {
  const VerticalLiquidTank({
    super.key,
    required this.levelPct,
    this.isActiveFlow = false,
    this.color = AppColors.waterBlue,
  });

  final double levelPct;
  final bool isActiveFlow;
  final Color color;

  @override
  State<VerticalLiquidTank> createState() => _VerticalLiquidTankState();
}

class _VerticalLiquidTankState extends State<VerticalLiquidTank>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveCtrl;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
    _waveCtrl.value = 0.25;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncAnimation(initial: false);
  }

  @override
  void didUpdateWidget(covariant VerticalLiquidTank oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActiveFlow != widget.isActiveFlow ||
        (oldWidget.levelPct - widget.levelPct).abs() > 0.5) {
      _syncAnimation(initial: false);
    }
  }

  void _syncAnimation({required bool initial}) {
    if (_reduceMotion) {
      if (_waveCtrl.isAnimating) _waveCtrl.stop();
      return;
    }
    if (widget.isActiveFlow) {
      if (!_waveCtrl.isAnimating) _waveCtrl.repeat();
    } else if (!initial && _waveCtrl.isAnimating) {
      _waveCtrl.animateTo(
        1.0,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _waveCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fraction = (widget.levelPct / 100.0).clamp(0.0, 1.0);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: fraction),
      duration:
          _reduceMotion ? Duration.zero : const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (context, animFraction, _) {
        return AnimatedBuilder(
          animation: _waveCtrl,
          builder: (context, _) {
            final phase =
                _reduceMotion ? 0.0 : _waveCtrl.value * math.pi * 2.0;
            return CustomPaint(
              painter: _VerticalTankPainter(
                fraction: animFraction,
                phase: phase,
                color: widget.color,
                amplitude: widget.isActiveFlow ? 4.0 : 2.2,
              ),
            );
          },
        );
      },
    );
  }
}

class _VerticalTankPainter extends CustomPainter {
  _VerticalTankPainter({
    required this.fraction,
    required this.phase,
    required this.color,
    required this.amplitude,
  });

  final double fraction;
  final double phase;
  final Color color;
  final double amplitude;

  @override
  void paint(Canvas canvas, Size size) {
    if (fraction <= 0.005) return;

    final fillH = (size.height * fraction).clamp(6.0, size.height);
    final topY = size.height - fillH;

    final path = Path()..moveTo(0, size.height);
    if (fraction >= 0.99) {
      path.lineTo(0, 0);
      path.lineTo(size.width, 0);
    } else {
      const steps = 24;
      for (int i = 0; i <= steps; i++) {
        final t = i / steps;
        final x = t * size.width;
        final wave = math.sin(phase + t * math.pi * 2.0) * amplitude;
        final y = (topY + wave).clamp(0.0, size.height);
        path.lineTo(x, y);
      }
    }
    path.lineTo(size.width, size.height);
    path.close();

    final gradient = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        color.withValues(alpha: 0.22),
        color.withValues(alpha: 0.36),
      ],
    ).createShader(Rect.fromLTWH(0, topY, size.width, fillH));

    canvas.drawPath(path, Paint()..shader = gradient);

    // Subtle crest highlight line on the water surface
    if (fraction < 0.99) {
      final linePath = Path();
      const steps = 24;
      for (int i = 0; i <= steps; i++) {
        final t = i / steps;
        final x = t * size.width;
        final wave = math.sin(phase + t * math.pi * 2.0) * amplitude;
        final y = (topY + wave).clamp(0.0, size.height);
        if (i == 0) {
          linePath.moveTo(x, y);
        } else {
          linePath.lineTo(x, y);
        }
      }
      canvas.drawPath(
        linePath,
        Paint()
          ..color = color.withValues(alpha: 0.55)
          ..strokeWidth = 1.6
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VerticalTankPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.phase != phase ||
        oldDelegate.color != color;
  }
}

/// Horizontal living liquid wave bar.
class LiquidWaveBar extends StatefulWidget {
  const LiquidWaveBar({
    super.key,
    required this.levelPct,
    this.isActiveFlow = false,
    this.color = AppColors.waterBlue,
    this.height = 14,
    this.onDark = false,
  });

  final double levelPct;
  final bool isActiveFlow;
  final Color color;
  final double height;
  final bool onDark;

  @override
  State<LiquidWaveBar> createState() => _LiquidWaveBarState();
}

class _LiquidWaveBarState extends State<LiquidWaveBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _waveCtrl;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _waveCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
    _waveCtrl.value = 0.25;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncAnimation(initial: false);
  }

  @override
  void didUpdateWidget(covariant LiquidWaveBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActiveFlow != widget.isActiveFlow ||
        (oldWidget.levelPct - widget.levelPct).abs() > 0.5) {
      _syncAnimation(initial: false);
    }
  }

  void _syncAnimation({required bool initial}) {
    if (_reduceMotion) {
      if (_waveCtrl.isAnimating) _waveCtrl.stop();
      return;
    }
    if (widget.isActiveFlow) {
      if (!_waveCtrl.isAnimating) _waveCtrl.repeat();
    } else if (!initial && _waveCtrl.isAnimating) {
      _waveCtrl.animateTo(
        1.0,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  void dispose() {
    _waveCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fraction = (widget.levelPct / 100.0).clamp(0.0, 1.0);

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: fraction),
      duration:
          _reduceMotion ? Duration.zero : const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder: (context, animFraction, _) {
        return AnimatedBuilder(
          animation: _waveCtrl,
          builder: (context, _) {
            final phase =
                _reduceMotion ? 0.0 : _waveCtrl.value * math.pi * 2.0;
            return ClipRRect(
              borderRadius: BorderRadius.circular(widget.height / 2),
              child: SizedBox(
                height: widget.height,
                width: double.infinity,
                child: CustomPaint(
                  painter: _LiquidBarPainter(
                    fraction: animFraction,
                    phase: phase,
                    color: widget.color,
                    trackColor: widget.onDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : AppColors.well,
                    amplitude: widget.isActiveFlow ? 2.2 : 1.0,
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _LiquidBarPainter extends CustomPainter {
  _LiquidBarPainter({
    required this.fraction,
    required this.phase,
    required this.color,
    required this.trackColor,
    required this.amplitude,
  });

  final double fraction;
  final double phase;
  final Color color;
  final Color trackColor;
  final double amplitude;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = trackColor,
    );

    if (fraction <= 0.005) return;

    final fillW = (size.width * fraction).clamp(4.0, size.width);
    final path = Path()..moveTo(0, 0);

    if (fraction >= 0.99) {
      path.lineTo(size.width, 0);
      path.lineTo(size.width, size.height);
    } else {
      const steps = 16;
      for (int i = 0; i <= steps; i++) {
        final t = i / steps;
        final y = t * size.height;
        final ripple = math.sin(phase + t * math.pi * 2.5) * amplitude;
        final x = (fillW + ripple).clamp(0.0, size.width);
        path.lineTo(x, y);
      }
    }
    path.lineTo(0, size.height);
    path.close();

    final gradient = LinearGradient(
      colors: [
        color.withValues(alpha: 0.8),
        color,
      ],
    ).createShader(Rect.fromLTWH(0, 0, fillW, size.height));

    canvas.drawPath(path, Paint()..shader = gradient);
  }

  @override
  bool shouldRepaint(covariant _LiquidBarPainter oldDelegate) {
    return oldDelegate.fraction != fraction ||
        oldDelegate.phase != phase ||
        oldDelegate.color != color ||
        oldDelegate.trackColor != trackColor;
  }
}

/// 240-degree precision botanical instrument gauge (supports light & dark obsidian surfaces).
class MoistureRingGauge extends StatelessWidget {
  const MoistureRingGauge({
    super.key,
    required this.moisturePct,
    required this.thresholdPct,
    required this.targetPct,
    required this.isWatering,
    required this.isFault,
    this.size = 162,
    this.onDark = true,
  });

  final double moisturePct;
  final int thresholdPct;
  final int targetPct;
  final bool isWatering;
  final bool isFault;
  final double size;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final displayPct = isFault ? 0.0 : moisturePct.clamp(0.0, 100.0);

    final activeColor = isFault
        ? AppColors.alertRed
        : (isWatering
            ? (onDark ? AppColors.waterBlueBright : AppColors.waterBlue)
            : (onDark ? AppColors.sproutLime : AppColors.leafGreen));

    final valueColor = isFault
        ? AppColors.alertRed
        : (onDark ? AppColors.textOnDark : AppColors.textPrimary);

    final labelColor =
        onDark ? AppColors.textOnDarkMuted : AppColors.textSecondary;

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: displayPct),
      duration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      builder: (context, animPct, _) {
        return SizedBox(
          width: size,
          height: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: Size(size, size),
                painter: _RingGaugePainter(
                  moisturePct: animPct,
                  thresholdPct: thresholdPct.toDouble(),
                  targetPct: targetPct.toDouble(),
                  activeColor: activeColor,
                  onDark: onDark,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    isFault ? 'Hata' : '%${animPct.round()}',
                    style: TextStyle(
                      fontSize: isFault ? 28 : 40,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -1.6,
                      height: 1.0,
                      color: valueColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    'Toprak nemi',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: labelColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RingGaugePainter extends CustomPainter {
  _RingGaugePainter({
    required this.moisturePct,
    required this.thresholdPct,
    required this.targetPct,
    required this.activeColor,
    required this.onDark,
  });

  final double moisturePct;
  final double thresholdPct;
  final double targetPct;
  final Color activeColor;
  final bool onDark;

  static const double _startAngle = 150 * math.pi / 180;
  static const double _sweepTotal = 240 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 11;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackColor =
        onDark ? Colors.white.withValues(alpha: 0.12) : AppColors.well;

    final trackPaint = Paint()
      ..color = trackColor
      ..strokeWidth = 12
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _startAngle, _sweepTotal, false, trackPaint);

    final thStart = _startAngle + (thresholdPct / 100.0).clamp(0, 1) * _sweepTotal;
    final tgEnd = _startAngle + (targetPct / 100.0).clamp(0, 1) * _sweepTotal;
    if (tgEnd > thStart) {
      final zonePaint = Paint()
        ..color = activeColor.withValues(alpha: onDark ? 0.22 : 0.14)
        ..strokeWidth = 12
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, thStart, tgEnd - thStart, false, zonePaint);
    }

    final pctSweep = (moisturePct / 100.0).clamp(0.0, 1.0) * _sweepTotal;
    if (pctSweep > 0.01) {
      final activePaint = Paint()
        ..color = activeColor
        ..strokeWidth = 12
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(rect, _startAngle, pctSweep, false, activePaint);
    }

    final tickAngle =
        _startAngle + (thresholdPct / 100.0).clamp(0.0, 1.0) * _sweepTotal;
    final inner = Offset(
      center.dx + (radius - 8) * math.cos(tickAngle),
      center.dy + (radius - 8) * math.sin(tickAngle),
    );
    final outer = Offset(
      center.dx + (radius + 8) * math.cos(tickAngle),
      center.dy + (radius + 8) * math.sin(tickAngle),
    );
    canvas.drawLine(
      inner,
      outer,
      Paint()
        ..color = onDark ? Colors.white.withValues(alpha: 0.78) : AppColors.alertRed
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingGaugePainter oldDelegate) {
    return oldDelegate.moisturePct != moisturePct ||
        oldDelegate.thresholdPct != thresholdPct ||
        oldDelegate.targetPct != targetPct ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.onDark != onDark;
  }
}

class IslandNavItem {
  const IslandNavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.showBadge = false,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool showBadge;
}

/// Floating frosted-glass Dynamic Island style bottom navigation bar.
class FloatingNavIsland extends StatefulWidget {
  const FloatingNavIsland({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelect,
  });

  final List<IslandNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;

  @override
  State<FloatingNavIsland> createState() => _FloatingNavIslandState();
}

class _FloatingNavIslandState extends State<FloatingNavIsland> {
  int? _pressedIndex;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final count = widget.items.length;
    final alignX = count <= 1
        ? 0.0
        : -1.0 + (2.0 * widget.currentIndex / (count - 1));

    return RepaintBoundary(
      child: Container(
        height: 68,
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xF515261D),
              Color(0xF20F1C15),
            ],
          ),
          borderRadius: BorderRadius.circular(34),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
            width: 1,
          ),
          boxShadow: AppShadows.island,
        ),
        child: Stack(
          children: [
            AnimatedAlign(
              alignment: Alignment(alignX, 0),
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / count,
                heightFactor: 1,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.13),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.08),
                      width: 0.8,
                    ),
                  ),
                ),
              ),
            ),
            Row(
              children: List.generate(count, (index) {
                final item = widget.items[index];
                final selected = index == widget.currentIndex;
                final pressing = _pressedIndex == index;
                final fg = selected
                    ? AppColors.sproutLime
                    : AppColors.textOnDarkMuted;

                return Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapDown: (_) => setState(() => _pressedIndex = index),
                    onTapUp: (_) => setState(() => _pressedIndex = null),
                    onTapCancel: () => setState(() => _pressedIndex = null),
                    onTap: () {
                      if (index != widget.currentIndex) {
                        HapticFeedback.selectionClick();
                        widget.onSelect(index);
                      }
                    },
                    child: AnimatedScale(
                      scale: pressing ? 0.90 : (selected ? 1.0 : 0.97),
                      duration: reduceMotion
                          ? Duration.zero
                          : Duration(milliseconds: pressing ? 100 : 200),
                      curve: pressing
                          ? Curves.easeOutCubic
                          : Curves.easeOutBack,
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AnimatedSwitcher(
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 180),
                                child: Icon(
                                  selected ? item.selectedIcon : item.icon,
                                  key: ValueKey(selected),
                                  size: 21,
                                  color: fg,
                                ),
                              ),
                              if (item.showBadge)
                                Positioned(
                                  right: -4,
                                  top: -2,
                                  child: Container(
                                    width: 7,
                                    height: 7,
                                    decoration: const BoxDecoration(
                                      color: AppColors.alertRed,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: selected
                                  ? AppColors.textOnDark
                                  : AppColors.textOnDarkMuted,
                              letterSpacing: -0.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ],
        ),
      ),
    );
  }
}

OverlayEntry? _activeTopToast;

/// Floating iOS Dynamic Island-style top toast so notifications never overlap
/// the bottom floating navigation island.
void showTopToast(
  BuildContext context,
  String message, {
  IconData icon = Icons.check_circle_rounded,
  Color iconColor = AppColors.sproutLime,
  Duration duration = const Duration(milliseconds: 2300),
}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  if (_activeTopToast != null && _activeTopToast!.mounted) {
    _activeTopToast!.remove();
  }
  _activeTopToast = null;

  late final OverlayEntry entry;
  void dismiss() {
    if (_activeTopToast == entry) {
      if (entry.mounted) {
        entry.remove();
      }
      _activeTopToast = null;
    }
  }

  entry = OverlayEntry(
    builder: (ctx) => _TopToastView(
      message: message,
      icon: icon,
      iconColor: iconColor,
      duration: duration,
      onDismiss: dismiss,
    ),
  );

  _activeTopToast = entry;
  overlay.insert(entry);
}

class _TopToastView extends StatefulWidget {
  const _TopToastView({
    required this.message,
    required this.icon,
    required this.iconColor,
    required this.duration,
    required this.onDismiss,
  });

  final String message;
  final IconData icon;
  final Color iconColor;
  final Duration duration;
  final VoidCallback onDismiss;

  @override
  State<_TopToastView> createState() => _TopToastViewState();
}

class _TopToastViewState extends State<_TopToastView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  Timer? _dismissTimer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    );
    final curve = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _fade = curve;
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(curve);
    _ctrl.forward();
    _dismissTimer = Timer(widget.duration, widget.onDismiss);
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 0,
      left: 16,
      right: 16,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Center(
            child: SlideTransition(
              position: _slide,
              child: FadeTransition(
                opacity: _fade,
                child: Material(
                  color: Colors.transparent,
                  child: GestureDetector(
                    onTap: widget.onDismiss,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xF50F1C15),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                          boxShadow: AppShadows.island,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.icon,
                              color: widget.iconColor,
                              size: 18,
                            ),
                            const SizedBox(width: 9),
                            Flexible(
                              child: Text(
                                widget.message,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppColors.textOnDark,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -0.1,
                                ),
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
          ),
        ),
      ),
    );
  }
}
