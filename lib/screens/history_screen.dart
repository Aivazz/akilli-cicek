import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/plant_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/ios_motion.dart';
import '../widgets/moisture_chart.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  HistoryPeriod _period = HistoryPeriod.weekly;
  HistoryMetric _metric = HistoryMetric.soilMoisture;

  List<HistoryPoint> _filteredPoints() {
    final all = widget.controller.history;
    if (all.isEmpty) return const [];
    final now = DateTime.now();
    Duration span;
    switch (_period) {
      case HistoryPeriod.daily:
        span = const Duration(hours: 24);
        break;
      case HistoryPeriod.weekly:
        span = const Duration(days: 7);
        break;
      case HistoryPeriod.monthly:
        span = const Duration(days: 30);
        break;
    }
    final cutoff = now.subtract(span);
    final filtered = all.where((p) => p.timestamp.isAfter(cutoff)).toList();
    return filtered.isNotEmpty ? filtered : all;
  }

  @override
  Widget build(BuildContext context) {
    final points = _filteredPoints();
    final logs = widget.controller.wateringLogs;
    final profile = widget.controller.activeProfile;
    final cfg = widget.controller.config;
    final reading = widget.controller.reading;
    final daysLeft = widget.controller.estimatedDaysRemaining;
    final remainMl = widget.controller.remainingWaterMl;
    final avgDailyMl = widget.controller.avgDailyWaterMl;
    final now = DateTime.now();
    final todayLogs = logs.where(
      (e) =>
          e.timestamp.year == now.year &&
          e.timestamp.month == now.month &&
          e.timestamp.day == now.day,
    );
    final todayCount = todayLogs.length;
    final todayMl = todayLogs.fold<int>(
      0,
      (sum, e) => sum + e.durationSec * cfg.pumpFlowMlPerSec,
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 114),
      children: [
        Text(
          'Geçmiş ve grafikler',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Nem eğrisi, sulama kayıtları ve kalan su tahmini.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        SlidingSegmentControl<HistoryPeriod>(
          items: const [
            (value: HistoryPeriod.daily, label: 'Günlük'),
            (value: HistoryPeriod.weekly, label: 'Haftalık'),
            (value: HistoryPeriod.monthly, label: 'Aylık'),
          ],
          selected: _period,
          onChanged: (p) => setState(() => _period = p),
        ),
        const SizedBox(height: 12),
        // Flat Chart Stage with integrated metric selector
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: AppShadows.surface,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _metricPill(HistoryMetric.soilMoisture, 'Toprak nemi'),
                    const SizedBox(width: 6),
                    _metricPill(HistoryMetric.temperature, 'Sıcaklık'),
                    const SizedBox(width: 6),
                    _metricPill(HistoryMetric.tankLevel, 'Su deposu'),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                _metricTitle(_metric),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              MoistureChart(
                points: points,
                metric: _metric,
                period: _period,
                thresholdPct: profile.moistureThresholdPct,
              ),
              if (_metric == HistoryMetric.soilMoisture) ...[
                const SizedBox(height: 10),
                const Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _LegendDot(
                      color: AppColors.waterBlue,
                      label: 'Mavi nokta: sulama anı',
                    ),
                    _LegendDot(
                      color: AppColors.alertRed,
                      label: 'Kesikli çizgi: sulama eşiği',
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Deep Obsidian Water Forecast Strip
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.obsidian,
            borderRadius: BorderRadius.circular(20),
            boxShadow: AppShadows.surface,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Su kaç gün yeter?',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textOnDark,
                          ),
                        ),
                        Text(
                          'Sensörsüz hesaplama',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textOnDarkMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _editTankDialog(context),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Depo ayarı',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.sproutLime,
                          ),
                        ),
                        SizedBox(width: 2),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 16,
                          color: AppColors.sproutLime,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  RollingNumber(
                    value: daysLeft,
                    builder: (_, val) => Text(
                      '~${val.toStringAsFixed(1)} gün',
                      style: const TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.9,
                        color: AppColors.waterBlueBright,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  Text(
                    '(${remainMl.round()} / ${cfg.tankCapacityMl} mL kaldı, %${reading.tankLevelPct.round()})',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppColors.textOnDarkMuted,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  GestureDetector(
                    onTap: widget.controller.isBusy
                        ? null
                        : () async {
                            HapticFeedback.lightImpact();
                            await widget.controller.markTankRefilled();
                            if (context.mounted) {
                              showTopToast(
                                context,
                                'Depo %100 olarak güncellendi.',
                                iconColor: AppColors.waterBlueBright,
                              );
                            }
                          },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Text(
                        'Depoyu doldurdum',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.waterBlueBright,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LiquidWaveBar(
                levelPct: reading.tankLevelPct,
                isActiveFlow: reading.pumpOn,
                color: reading.tankLevelPct <= 15
                    ? AppColors.alertRed
                    : AppColors.waterBlueBright,
                onDark: true,
                height: 10,
              ),
              const SizedBox(height: 10),
              Text(
                'Kalan su = depo hacmi − (pompa süresi × debi). Ortalama tüketim ~${avgDailyMl.round()} mL/gün.',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textOnDarkMuted,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (logs.isEmpty)
          InsetGroupedSection(
            header: 'Sulama günlüğü',
            children: const [
              Padding(
                padding: EdgeInsets.all(18),
                child: Text(
                  'Henüz sulama kaydı bulunmuyor.',
                  style: TextStyle(color: AppColors.textSecondary),
                ),
              ),
            ],
          )
        else
          InsetGroupedSection(
            header: 'Sulama günlüğü',
            trailingHeader: Text(
              'Bugün: $todayCount sulama · ~$todayMl mL',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            dividerIndent: 16,
            children: logs.take(20).map((entry) {
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_formatDateTime(entry.timestamp)}   ${entry.durationSec} sn',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 14.5,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Nem %${entry.moistureBeforePct.round()} → %${entry.moistureAfterPct.round()}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                    _TriggerBadge(trigger: entry.trigger),
                  ],
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  Widget _metricPill(HistoryMetric m, String label) {
    final selected = _metric == m;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      onTap: () {
        if (!selected) {
          HapticFeedback.selectionClick();
          setState(() => _metric = m);
        }
      },
      child: AnimatedContainer(
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppColors.obsidian : AppColors.well,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? AppColors.textOnDark : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  String _metricTitle(HistoryMetric m) {
    switch (m) {
      case HistoryMetric.soilMoisture:
        return 'Toprak nemi ve sulamalar';
      case HistoryMetric.temperature:
        return 'Sıcaklık değişimi (°C)';
      case HistoryMetric.tankLevel:
        return 'Su deposu seviyesi (%)';
    }
  }

  String _formatDateTime(DateTime dt) {
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$dd.$mm $hh:$min';
  }

  Future<void> _editTankDialog(BuildContext context) async {
    final result = await showDialog<({int cap, int flow, bool refill})>(
      context: context,
      builder: (_) => _TankSettingsDialog(
        initialCapacityMl: widget.controller.config.tankCapacityMl,
        initialFlowMlPerSec: widget.controller.config.pumpFlowMlPerSec,
        initiallyRefill: widget.controller.reading.tankLevelPct <= 10.0,
      ),
    );
    if (result != null) {
      await widget.controller.updateTankAndCalibration(
        tankCapacityMl: result.cap.clamp(200, 20000),
        pumpFlowMlPerSec: result.flow.clamp(2, 200),
        refillTankToFull: result.refill,
      );
      if (context.mounted) {
        showTopToast(
          context,
          result.refill
              ? 'Depo ayarlandı ve %100 dolduruldu.'
              : 'Depo ayarları güncellendi.',
        );
      }
    }
  }
}

class _TankSettingsDialog extends StatefulWidget {
  const _TankSettingsDialog({
    required this.initialCapacityMl,
    required this.initialFlowMlPerSec,
    required this.initiallyRefill,
  });

  final int initialCapacityMl;
  final int initialFlowMlPerSec;
  final bool initiallyRefill;

  @override
  State<_TankSettingsDialog> createState() => _TankSettingsDialogState();
}

class _TankSettingsDialogState extends State<_TankSettingsDialog> {
  late final TextEditingController _capCtrl;
  late final TextEditingController _flowCtrl;
  late bool _refillToFull;

  @override
  void initState() {
    super.initState();
    _capCtrl = TextEditingController(text: widget.initialCapacityMl.toString());
    _flowCtrl =
        TextEditingController(text: widget.initialFlowMlPerSec.toString());
    _refillToFull = widget.initiallyRefill;
  }

  @override
  void dispose() {
    _capCtrl.dispose();
    _flowCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: const Text('Depo ve pompa ayarları'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _capCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Depo hacmi (mL)',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _flowCtrl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Pompa debisi (mL/sn)',
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Depoyu %100 olarak doldur',
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500),
                ),
              ),
              Switch(
                value: _refillToFull,
                activeThumbColor: Colors.white,
                activeTrackColor: AppColors.waterBlue,
                onChanged: (v) => setState(() => _refillToFull = v),
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () {
            final cap =
                int.tryParse(_capCtrl.text.trim()) ?? widget.initialCapacityMl;
            final flow = int.tryParse(_flowCtrl.text.trim()) ??
                widget.initialFlowMlPerSec;
            Navigator.pop(
              context,
              (cap: cap, flow: flow, refill: _refillToFull),
            );
          },
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _TriggerBadge extends StatelessWidget {
  const _TriggerBadge({required this.trigger});

  final WateringTrigger trigger;

  @override
  Widget build(BuildContext context) {
    final String text;
    final Color bg;
    final Color fg;
    switch (trigger) {
      case WateringTrigger.auto:
        text = 'Otomatik';
        bg = AppColors.leafGreenSoft;
        fg = AppColors.leafGreen;
        break;
      case WateringTrigger.manual:
        text = 'Elle sulama';
        bg = AppColors.waterBlueSoft;
        fg = AppColors.waterBlue;
        break;
      case WateringTrigger.vacation:
        text = 'Tatil modu';
        bg = AppColors.warningSoft;
        fg = AppColors.warningAmber;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: fg,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
