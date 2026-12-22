import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/plant_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/ios_motion.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.controller,
    required this.onOpenHistory,
    required this.onOpenProfiles,
    this.onOpenSettings,
  });

  final AppController controller;
  final VoidCallback onOpenHistory;
  final VoidCallback onOpenProfiles;
  final VoidCallback? onOpenSettings;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String? _selectedGate;
  int? _selectedDoseSec;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final reading = c.reading;
    final profile = c.activeProfile;
    final conditions = c.wateringConditions;
    final cfg = c.config;
    final lastLog = c.wateringLogs.isNotEmpty ? c.wateringLogs.first : null;
    final hasUnreadAlert = c.alerts.isNotEmpty && !c.alerts.first.isRead;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return RefreshIndicator(
      color: AppColors.leafGreen,
      onRefresh: () => c.refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 114),
        children: [
          _TopHeader(
            controller: c,
            profile: profile,
            onOpenProfiles: widget.onOpenProfiles,
            onOpenSettings: widget.onOpenSettings,
          ),
          // Dynamic Live Activity strip (expands smoothly while pump runs)
          AnimatedSize(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            child: reading.pumpOn
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: _ActiveWateringBanner(
                      controller: c,
                      reading: reading,
                      profile: profile,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          const SizedBox(height: 14),
          AnimatedSize(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 220),
              child: hasUnreadAlert
                  ? Padding(
                      key: ValueKey(c.alerts.first.id),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _AlertStrip(
                        alert: c.alerts.first,
                        onDismiss: c.markAllAlertsRead,
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
          // Deep Obsidian Hero Stage
          _ObsidianHeroStage(
            controller: c,
            reading: reading,
            profile: profile,
            conditions: conditions,
            lastLog: lastLog,
            selectedGate: _selectedGate,
            onSelectGate: (gate) {
              HapticFeedback.selectionClick();
              setState(() {
                _selectedGate = _selectedGate == gate ? null : gate;
              });
            },
          ),
          const SizedBox(height: 12),
          // Asymmetric Bento Telemetry Row: Vertical Water Tank + Climate Stack
          _BentoTelemetryRow(
            controller: c,
            reading: reading,
            onOpenHistory: widget.onOpenHistory,
          ),
          const SizedBox(height: 14),
          _PrimaryWaterButton(
            controller: c,
            reading: reading,
            profile: profile,
            selectedDoseSec: _selectedDoseSec,
            onSelectDose: (sec) {
              HapticFeedback.selectionClick();
              setState(() => _selectedDoseSec = sec);
            },
          ),
          const SizedBox(height: 10),
          _VacationToggleRow(
            controller: c,
            vacationMode: cfg.vacationMode,
          ),
          if (c.errorMessage != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.alertSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                c.errorMessage!,
                style: const TextStyle(
                  color: AppColors.alertRed,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TopHeader extends StatelessWidget {
  const _TopHeader({
    required this.controller,
    required this.profile,
    required this.onOpenProfiles,
    this.onOpenSettings,
  });

  final AppController controller;
  final PlantProfile profile;
  final VoidCallback onOpenProfiles;
  final VoidCallback? onOpenSettings;

  Color _ledColor(LedStatus led) {
    switch (led) {
      case LedStatus.green:
        return AppColors.leafGreen;
      case LedStatus.yellow:
        return AppColors.warningAmber;
      case LedStatus.red:
        return AppColors.alertRed;
    }
  }

  @override
  Widget build(BuildContext context) {
    final unread = controller.unreadAlertCount;
    final ledColor = _ledColor(controller.ledStatus);
    final pumpRunning = controller.reading.pumpOn;
    final isBt = controller.isBluetoothMode;
    final btConnected = controller.isBluetoothConnected;
    final connLabel = pumpRunning
        ? 'Pompa çalışıyor'
        : isBt
            ? (btConnected ? 'Bluetooth' : 'BT bağlı değil')
            : (controller.isOnline ? 'Çevrimiçi' : 'Çevrimdışı');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Akıllı Çiçek',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 2),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TactilePress(
                    onTap: onOpenProfiles,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            profile.isCustom
                                ? profile.name
                                : '${profile.name} profili',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AppColors.leafGreen,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(
                          Icons.chevron_right_rounded,
                          size: 17,
                          color: AppColors.leafGreen,
                        ),
                      ],
                    ),
                  ),
                  if (controller.isInstantTestMode)
                    _HeaderModeBadge(
                      label: 'Anlık mod',
                      bg: AppColors.waterBlueSoft,
                      fg: AppColors.waterBlue,
                      onTap: onOpenProfiles,
                    )
                  else if (controller.config.vacationMode)
                    _HeaderModeBadge(
                      label: 'Tatil',
                      bg: AppColors.warningSoft,
                      fg: AppColors.warningAmber,
                      onTap: onOpenProfiles,
                    ),
                ],
              ),
            ],
          ),
        ),
        TactilePress(
          onTap: onOpenSettings,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: pumpRunning
                  ? AppColors.waterBlueSoft
                  : (isBt && btConnected
                      ? AppColors.waterBlueSoft
                      : AppColors.well),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (pumpRunning)
                  const _PulsingDot(color: AppColors.waterBlue, size: 8)
                else if (isBt)
                  Icon(
                    btConnected
                        ? Icons.bluetooth_connected_rounded
                        : Icons.bluetooth_disabled_rounded,
                    size: 14,
                    color: btConnected
                        ? AppColors.waterBlue
                        : AppColors.alertRed,
                  )
                else
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: ledColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 6),
                Text(
                  connLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: pumpRunning || (isBt && btConnected)
                        ? AppColors.waterBlue
                        : AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        TactilePress(
          onTap: () => _showAlertsSheet(context, controller),
          child: Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Icon(
                  Icons.notifications_none_rounded,
                  size: 20,
                  color: AppColors.textPrimary,
                ),
                if (unread > 0)
                  Positioned(
                    right: 8,
                    top: 8,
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
          ),
        ),
      ],
    );
  }
}

class _PulsingDot extends StatefulWidget {
  const _PulsingDot({required this.color, this.size = 8});

  final Color color;
  final double size;

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion) {
      _ctrl.stop();
      _ctrl.value = 1.0;
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.color,
          shape: BoxShape.circle,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_ctrl.value);
        final scale = 0.85 + 0.3 * t;
        final opacity = 0.5 + 0.5 * t;
        return Transform.scale(
          scale: scale,
          child: Opacity(
            opacity: opacity,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ActiveWateringBanner extends StatelessWidget {
  const _ActiveWateringBanner({
    required this.controller,
    required this.reading,
    required this.profile,
  });

  final AppController controller;
  final SensorReading reading;
  final PlantProfile profile;

  @override
  Widget build(BuildContext context) {
    final elapsed = controller.displayPumpElapsedSec;
    final stopping = controller.isStoppingPump;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.obsidian,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.waterBlueBright.withValues(alpha: 0.32),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              const _PulsingDot(color: AppColors.waterBlueBright, size: 9),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pompa çalışıyor',
                      style: TextStyle(
                        color: AppColors.textOnDark,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '$elapsed / ${profile.maxPumpSec} sn',
                      style: const TextStyle(
                        color: AppColors.waterBlueBright,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              TactilePress(
                onTap: stopping ? null : controller.stopWatering,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.alertRed,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (stopping) ...[
                        const CupertinoActivityIndicator(
                          color: Colors.white,
                          radius: 7,
                        ),
                        const SizedBox(width: 6),
                      ] else ...[
                        const Icon(
                          Icons.stop_rounded,
                          size: 15,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        stopping ? 'Durduruluyor...' : 'Durdur',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          LiquidWaveBar(
            levelPct: (elapsed / profile.maxPumpSec.clamp(1, 60)) * 100,
            isActiveFlow: true,
            color: AppColors.waterBlueBright,
            onDark: true,
            height: 7,
          ),
        ],
      ),
    );
  }
}

class _ObsidianHeroStage extends StatelessWidget {
  const _ObsidianHeroStage({
    required this.controller,
    required this.reading,
    required this.profile,
    required this.conditions,
    required this.lastLog,
    required this.selectedGate,
    required this.onSelectGate,
  });

  final AppController controller;
  final SensorReading reading;
  final PlantProfile profile;
  final WateringConditions conditions;
  final WateringLogEntry? lastLog;
  final String? selectedGate;
  final ValueChanged<String> onSelectGate;

  String _formatFreshness() {
    if (!controller.isOnline) return 'Çevrimdışı';
    final synced = controller.lastSyncedAt;
    if (synced == null) return '';
    final diffSec = DateTime.now().difference(synced).inSeconds;
    if (diffSec < 3) return 'Az önce';
    if (diffSec < 60) return '$diffSec sn önce';
    return '${(diffSec / 60).floor()} dk önce';
  }

  String _formatLastWatering(WateringLogEntry? log) {
    if (log == null) return 'Henüz sulama kaydı yok';
    final now = DateTime.now();
    final hh = log.timestamp.hour.toString().padLeft(2, '0');
    final mm = log.timestamp.minute.toString().padLeft(2, '0');
    final isToday = log.timestamp.year == now.year &&
        log.timestamp.month == now.month &&
        log.timestamp.day == now.day;
    final yesterday = now.subtract(const Duration(days: 1));
    final isYesterday = log.timestamp.year == yesterday.year &&
        log.timestamp.month == yesterday.month &&
        log.timestamp.day == yesterday.day;

    if (isToday) return 'Son sulama bugün $hh:$mm';
    if (isYesterday) return 'Son sulama dün $hh:$mm';
    final dd = log.timestamp.day.toString().padLeft(2, '0');
    final mo = log.timestamp.month.toString().padLeft(2, '0');
    return 'Son sulama $dd.$mo $hh:$mm';
  }

  String? _reasonFor(String? gate) {
    switch (gate) {
      case 'Toprak':
        return conditions.soilReason;
      case 'Saat':
        return conditions.timeReason;
      case 'Hava':
        return conditions.weatherReason;
      case 'Depo':
        return conditions.tankReason;
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final selectedReason = _reasonFor(selectedGate);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
      decoration: BoxDecoration(
        color: AppColors.obsidian,
        borderRadius: BorderRadius.circular(26),
        boxShadow: AppShadows.surface,
      ),
      child: Column(
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  controller.statusHeadline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: reading.pumpOn
                        ? AppColors.waterBlueBright
                        : AppColors.sproutLime,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _formatLastWatering(lastLog),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        color: AppColors.textOnDarkMuted,
                        fontSize: 12,
                      ),
                    ),
                    if (_formatFreshness().isNotEmpty)
                      Text(
                        _formatFreshness(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: controller.isOnline
                              ? AppColors.textOnDarkMuted.withValues(alpha: 0.72)
                              : AppColors.alertRed,
                          fontSize: 10.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MoistureRingGauge(
            moisturePct: reading.soilMoisturePct,
            thresholdPct: conditions.effectiveThresholdPct,
            targetPct: profile.targetMoisturePct,
            isWatering: reading.pumpOn,
            isFault: reading.isSensorFault,
            size: 160,
            onDark: true,
          ),
          Text(
            reading.isSensorFault
                ? 'Ham değer ${reading.soilRaw} sınır dışında'
                : 'Eşik %${conditions.effectiveThresholdPct}   Hedef %${profile.targetMoisturePct}',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: reading.isSensorFault
                  ? AppColors.alertRed
                  : AppColors.textOnDarkMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                _DarkGatePill(
                  label: 'Toprak',
                  ready: conditions.soilDry,
                  selected: selectedGate == 'Toprak',
                  onTap: () => onSelectGate('Toprak'),
                ),
                _DarkGatePill(
                  label: 'Saat',
                  ready: conditions.timeSuitable,
                  selected: selectedGate == 'Saat',
                  onTap: () => onSelectGate('Saat'),
                ),
                _DarkGatePill(
                  label: 'Hava',
                  ready: conditions.weatherSuitable,
                  selected: selectedGate == 'Hava',
                  onTap: () => onSelectGate('Hava'),
                ),
                _DarkGatePill(
                  label: 'Depo',
                  ready: conditions.tankHasWater,
                  selected: selectedGate == 'Depo',
                  onTap: () => onSelectGate('Depo'),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            child: selectedReason == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$selectedGate: $selectedReason',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textOnDark,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DarkGatePill extends StatelessWidget {
  const _DarkGatePill({
    required this.label,
    required this.ready,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool ready;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final isSoil = label == 'Toprak';
    final dotColor = isSoil
        ? (ready ? AppColors.warningYellow : AppColors.sproutLime)
        : (ready ? AppColors.sproutLime : AppColors.alertRed);

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? AppColors.textOnDark
                        : AppColors.textOnDarkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BentoTelemetryRow extends StatelessWidget {
  const _BentoTelemetryRow({
    required this.controller,
    required this.reading,
    required this.onOpenHistory,
  });

  final AppController controller;
  final SensorReading reading;
  final VoidCallback onOpenHistory;

  String _tempStatus(double tempC) {
    if (tempC <= 8.0) return 'Çok soğuk (kapalı)';
    if (tempC >= 28.0) return 'Sıcak (+%5 eşik)';
    return 'Sıcaklık uygun';
  }

  @override
  Widget build(BuildContext context) {
    final daysLeft = controller.estimatedDaysRemaining;
    final remainMl = controller.remainingWaterMl.round();
    final lowTank = reading.tankLevelPct <= 20.0;
    final emptyTank = reading.tankLevelPct <= 5.0;
    final tankColor = emptyTank
        ? AppColors.alertRed
        : (lowTank ? AppColors.warningAmber : AppColors.waterBlue);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Left: Vertical Water Tank Vessel (software-estimated, with refill button)
          Expanded(
            flex: 11,
            child: TactilePress(
              onTap: onOpenHistory,
              child: Container(
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: AppShadows.surface,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: VerticalLiquidTank(
                        levelPct: reading.tankLevelPct,
                        isActiveFlow: reading.pumpOn,
                        color: tankColor,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Su deposu',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    Text(
                                      'Tahmini',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: AppColors.textTertiary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              GestureDetector(
                                onTap: controller.isBusy
                                    ? null
                                    : () async {
                                        HapticFeedback.lightImpact();
                                        await controller.markTankRefilled();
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
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.waterBlueSoft,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Text(
                                    'Doldurdum',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.waterBlue,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              RollingNumber(
                                value: reading.tankLevelPct,
                                builder: (_, val) => Text(
                                  '%${val.round()}',
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -1.0,
                                    height: 1.0,
                                    color: AppColors.textPrimary,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '$remainMl mL kaldı',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: AppColors.textPrimary,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                              Text(
                                '~${daysLeft.toStringAsFixed(1)} gün yeter',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          // Right: Stacked DHT11 Climate Tiles (Sıcaklık & Ortam nemi)
          Expanded(
            flex: 10,
            child: Column(
              children: [
                TactilePress(
                  onTap: onOpenHistory,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: AppShadows.surface,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Sıcaklık',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        RollingNumber(
                          value: reading.temperatureC,
                          builder: (_, val) => Text(
                            '${val.toStringAsFixed(1)} °C',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.6,
                              color: AppColors.textPrimary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          _tempStatus(reading.temperatureC),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: reading.temperatureC <= 8.0
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: reading.temperatureC <= 8.0
                                ? AppColors.alertRed
                                : (reading.temperatureC >= 28.0
                                    ? AppColors.warningAmber
                                    : AppColors.textTertiary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TactilePress(
                  onTap: onOpenHistory,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: AppShadows.surface,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Ortam nemi',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        RollingNumber(
                          value: reading.airHumidityPct,
                          builder: (_, val) => Text(
                            '%${val.round()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.6,
                              color: AppColors.textPrimary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'DHT11 sensörü',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderModeBadge extends StatelessWidget {
  const _HeaderModeBadge({
    required this.label,
    required this.bg,
    required this.fg,
    required this.onTap,
  });

  final String label;
  final Color bg;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      ),
    );
  }
}

class _PrimaryWaterButton extends StatelessWidget {
  const _PrimaryWaterButton({
    required this.controller,
    required this.reading,
    required this.profile,
    required this.selectedDoseSec,
    required this.onSelectDose,
  });

  final AppController controller;
  final SensorReading reading;
  final PlantProfile profile;
  final int? selectedDoseSec;
  final ValueChanged<int?> onSelectDose;

  @override
  Widget build(BuildContext context) {
    if (reading.pumpOn) {
      final stopping = controller.isStoppingPump;
      final elapsed = controller.displayPumpElapsedSec;
      return PressScale(
        enabled: !stopping,
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.alertRed,
              disabledBackgroundColor: AppColors.alertRed.withValues(alpha: 0.72),
              disabledForegroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: stopping ? null : controller.stopWatering,
            icon: stopping
                ? const CupertinoActivityIndicator(
                    color: Colors.white,
                    radius: 9,
                  )
                : const Icon(Icons.stop_circle_rounded, size: 20),
            label: Text(
              stopping
                  ? 'Pompa durduruluyor...'
                  : 'Pompa çalışıyor ($elapsed/${profile.maxPumpSec} sn) · Durdur',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    }

    if (controller.isStartingPump) {
      return PressScale(
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.waterBlue,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: controller.stopWatering,
            icon: const CupertinoActivityIndicator(
              color: Colors.white,
              radius: 9,
            ),
            label: const Text(
              'Pompa başlatılıyor... · İptal',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    }

    if (controller.isOnline && reading.tankLevelPct <= 5.0) {
      return PressScale(
        enabled: !controller.isBusy,
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.waterBlue,
              padding: const EdgeInsets.symmetric(vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
            onPressed: controller.isBusy
                ? null
                : () async {
                    HapticFeedback.lightImpact();
                    await controller.markTankRefilled();
                    if (context.mounted) {
                      showTopToast(
                        context,
                        'Depo %100 olarak güncellendi.',
                        iconColor: AppColors.waterBlueBright,
                      );
                    }
                  },
            icon: const Icon(Icons.water_drop_outlined, size: 19),
            label: const Text(
              'Depo boş · Doldurdum (%100)',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      );
    }

    final canWater =
        !reading.inCooldown && reading.tankLevelPct > 5.0 && controller.isOnline;
    final effectiveDose =
        (selectedDoseSec ?? controller.recommendedDoseSec).clamp(2, profile.maxPumpSec);

    final label = !controller.isOnline
        ? 'Cihaz çevrimdışı'
        : reading.inCooldown
            ? 'Bekleme (${reading.cooldownRemainingSec} sn)'
            : 'Şimdi sula ($effectiveDose sn)';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canWater) ...[
          Row(
            children: [
              _DoseChip(
                label: 'Oto (${controller.recommendedDoseSec} sn)',
                selected: selectedDoseSec == null,
                onTap: () => onSelectDose(null),
              ),
              const SizedBox(width: 6),
              _DoseChip(
                label: '3 sn',
                selected: selectedDoseSec == 3,
                onTap: () => onSelectDose(3),
              ),
              const SizedBox(width: 6),
              _DoseChip(
                label: '5 sn',
                selected: selectedDoseSec == 5,
                onTap: () => onSelectDose(5),
              ),
              const SizedBox(width: 6),
              _DoseChip(
                label: '10 sn',
                selected: selectedDoseSec == 10,
                onTap: () => onSelectDose(10),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        PressScale(
          enabled: canWater && !controller.isBusy,
          child: SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.leafGreen,
                disabledBackgroundColor: AppColors.wellPressed,
                disabledForegroundColor: AppColors.textTertiary,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              onPressed: (!canWater || controller.isBusy)
                  ? null
                  : () => controller.triggerManualWatering(
                        durationSec: effectiveDose,
                      ),
              icon: const Icon(Icons.water_drop_rounded, size: 19),
              label: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DoseChip extends StatelessWidget {
  const _DoseChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration:
              reduceMotion ? Duration.zero : const Duration(milliseconds: 160),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppColors.obsidian : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            boxShadow: selected ? null : AppShadows.surface,
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? AppColors.sproutLime : AppColors.textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _VacationToggleRow extends StatelessWidget {
  const _VacationToggleRow({
    required this.controller,
    required this.vacationMode,
  });

  final AppController controller;
  final bool vacationMode;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return InsetGroupedSection(
      radius: 16,
      footer: vacationMode
          ? 'Tatil modunda doz %30 azaltılır ve sulama yalnızca 06:00–11:00 arasında yapılır.'
          : null,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: controller.isBusy
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          controller.toggleVacationMode(!vacationMode);
                        },
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AnimatedDefaultTextStyle(
                        duration: reduceMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: vacationMode
                              ? AppColors.leafGreen
                              : AppColors.textPrimary,
                        ),
                        child: Text(
                          vacationMode ? 'Tatil modu: Açık' : 'Tatil modu',
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        vacationMode
                            ? 'Yumuşak doz, günde en fazla 1 sulama'
                            : 'Uzaktayken suyu idareli kullanır',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              CupertinoSwitch(
                value: vacationMode,
                activeTrackColor: AppColors.leafGreen,
                onChanged: controller.isBusy
                    ? null
                    : (val) {
                        HapticFeedback.selectionClick();
                        controller.toggleVacationMode(val);
                      },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AlertStrip extends StatelessWidget {
  const _AlertStrip({
    required this.alert,
    required this.onDismiss,
  });

  final AppAlert alert;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final isCritical = alert.severity == AlertSeverity.critical;
    final bg = isCritical ? AppColors.alertSoft : AppColors.warningSoft;
    final fg = isCritical ? AppColors.alertRed : AppColors.warningAmber;

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            isCritical
                ? Icons.error_outline_rounded
                : Icons.warning_amber_rounded,
            color: fg,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alert.title,
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  alert.message,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onDismiss,
            child: const Text('Tamam'),
          ),
        ],
      ),
    );
  }
}

void _showAlertsSheet(BuildContext context, AppController controller) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      final alerts = controller.alerts;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Bildirimler',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (alerts.isNotEmpty)
                    TextButton(
                      onPressed: () {
                        controller.markAllAlertsRead();
                        Navigator.pop(ctx);
                      },
                      child: const Text('Okundu işaretle'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (alerts.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(
                    child: Text(
                      'Aktif uyarı yok. Tüm sensörler normal.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: alerts.length,
                    separatorBuilder: (_, _) => const Divider(height: 16),
                    itemBuilder: (_, index) {
                      final a = alerts[index];
                      final color = a.severity == AlertSeverity.critical
                          ? AppColors.alertRed
                          : (a.severity == AlertSeverity.warning
                              ? AppColors.warningAmber
                              : AppColors.leafGreen);
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 3,
                            height: 36,
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  a.message,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
