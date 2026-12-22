import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/default_profiles.dart';
import '../models/plant_models.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/ios_motion.dart';

class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  late int _threshold;
  late int _target;
  late int _minInterval;
  late int _maxPump;
  late PlantProfile _syncedProfile;

  @override
  void initState() {
    super.initState();
    _syncFromCustom();
  }

  @override
  void didUpdateWidget(covariant ProfilesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cur = widget.controller.config.customProfile;
    if (cur.moistureThresholdPct != _syncedProfile.moistureThresholdPct ||
        cur.targetMoisturePct != _syncedProfile.targetMoisturePct ||
        cur.minIntervalHours != _syncedProfile.minIntervalHours ||
        cur.maxPumpSec != _syncedProfile.maxPumpSec) {
      _syncFromCustom();
    }
  }

  void _syncFromCustom() {
    final c = widget.controller.config.customProfile;
    _syncedProfile = c;
    _threshold = c.moistureThresholdPct;
    _target = c.targetMoisturePct;
    _minInterval = c.minIntervalHours;
    _maxPump = c.maxPumpSec;
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.controller;
    final activeId = ctrl.config.activeProfileId;
    final active = ctrl.activeProfile;
    final customCfg = ctrl.config.customProfile;
    final doseRate = ctrl.config.doseRatePctPerSec;
    final nextDoseSec = ctrl.recommendedDoseSec;
    final isDirty = activeId != 'custom' ||
        _threshold != customCfg.moistureThresholdPct ||
        _target != customCfg.targetMoisturePct ||
        _minInterval != customCfg.minIntervalHours ||
        _maxPump != customCfg.maxPumpSec;

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 114),
      children: [
        Text(
          'Bitki profilleri',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Seçtiğiniz profilin eşiği ve süresi doğrudan ESP32 cihazına yazılır.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        // 2x2 Bento Profile Grid
        GridView(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            mainAxisExtent: 122,
          ),
          children: kPresetPlantProfiles.map((profile) {
            final selected = activeId == profile.id;
            return _BentoProfileTile(
              profile: profile,
              selected: selected,
              onTap: () {
                HapticFeedback.selectionClick();
                ctrl.selectProfile(profile.id);
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        InsetGroupedSection(
          radius: 16,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: ctrl.isBusy
                          ? null
                          : () async {
                              HapticFeedback.selectionClick();
                              final next = !ctrl.isInstantTestMode;
                              await ctrl.setInstantTestMode(next);
                              if (context.mounted) {
                                showTopToast(
                                  context,
                                  next
                                      ? 'Anlık mod açıldı (bekleme arası kapalı).'
                                      : 'Anlık mod kapatıldı.',
                                  iconColor: next
                                      ? AppColors.waterBlueBright
                                      : AppColors.sproutLime,
                                );
                              }
                            },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ctrl.isInstantTestMode
                                ? 'Test / Anlık mod: Açık'
                                : 'Test / Anlık mod',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: ctrl.isInstantTestMode
                                  ? AppColors.waterBlue
                                  : AppColors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'Bekleme arası olmadan sensöre anında tepki verir',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  CupertinoSwitch(
                    value: ctrl.isInstantTestMode,
                    activeTrackColor: AppColors.waterBlue,
                    onChanged: ctrl.isBusy
                        ? null
                        : (val) async {
                            HapticFeedback.selectionClick();
                            await ctrl.setInstantTestMode(val);
                            if (context.mounted) {
                              showTopToast(
                                context,
                                val
                                    ? 'Anlık mod açıldı (bekleme arası kapalı).'
                                    : 'Anlık mod kapatıldı.',
                                iconColor: val
                                    ? AppColors.waterBlueBright
                                    : AppColors.sproutLime,
                              );
                            }
                          },
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        InsetGroupedSection(
          header: 'Özel profil',
          footer: _minInterval == 0
              ? 'En kısa ara kapalı: toprak kuruduğunda beklemeden sulanır (test/demo için ideal).'
              : null,
          trailingHeader: activeId == 'custom'
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.leafGreenSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Aktif',
                    style: TextStyle(
                      color: AppColors.leafGreen,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              : null,
          children: [
            _CupertinoSliderRow(
              label: 'Sulama eşiği',
              valueLabel: '%$_threshold',
              value: _threshold.toDouble(),
              min: 10,
              max: 75,
              onChanged: (v) {
                setState(() {
                  _threshold = v.round();
                  if (_target <= _threshold) {
                    _target = (_threshold + 10).clamp(15, 90);
                  }
                });
              },
            ),
            _CupertinoSliderRow(
              label: 'Hedef nem',
              valueLabel: '%$_target',
              value: _target.toDouble(),
              min: (_threshold + 5).toDouble().clamp(20, 85),
              max: 90,
              onChanged: (v) => setState(() => _target = v.round()),
            ),
            _CupertinoSliderRow(
              label: 'En kısa ara',
              valueLabel: _minInterval == 0
                  ? 'Kapalı (anlık)'
                  : '$_minInterval sa',
              value: _minInterval.toDouble(),
              min: 0,
              max: 72,
              onChanged: (v) => setState(() => _minInterval = v.round()),
            ),
            _CupertinoSliderRow(
              label: 'Emniyet sınırı',
              valueLabel: '$_maxPump sn',
              value: _maxPump.toDouble(),
              min: 5,
              max: 35,
              onChanged: (v) => setState(() => _maxPump = v.round()),
            ),
            if (isDirty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                child: PressScale(
                  enabled: !ctrl.isBusy,
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.leafGreen,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: ctrl.isBusy
                          ? null
                          : () async {
                              await ctrl.saveCustomProfile(
                                kDefaultCustomProfile.copyWith(
                                  moistureThresholdPct: _threshold,
                                  targetMoisturePct: _target,
                                  minIntervalHours: _minInterval,
                                  maxPumpSec: _maxPump,
                                ),
                              );
                              if (context.mounted) {
                                showTopToast(
                                  context,
                                  'Özel profil kaydedildi ve cihaza gönderildi.',
                                );
                              }
                            },
                      child: const Text('Özel Profili Uygula'),
                    ),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.check_circle_rounded,
                      size: 17,
                      color: AppColors.leafGreen,
                    ),
                    SizedBox(width: 7),
                    Text(
                      'Özel profil aktif',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.leafGreen,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        // Tonal recessed well for Akıllı doz
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.well,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Akıllı doz',
                      style: TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    '+%${doseRate.toStringAsFixed(1)} / sn',
                    style: const TextStyle(
                      color: AppColors.leafGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '${active.name} için hesaplanan sonraki doz: $nextDoseSec sn (üst sınır ${active.maxPumpSec} sn).',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Kısa darbe ile başlar, 2–3 dakika bekler, nem artışını ölçer ve katsayıyı her sulamadan sonra günceller.',
                style: TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BentoProfileTile extends StatelessWidget {
  const _BentoProfileTile({
    required this.profile,
    required this.selected,
    required this.onTap,
  });

  final PlantProfile profile;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return TactilePress(
      onTap: onTap,
      child: AnimatedContainer(
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: selected ? AppColors.obsidian : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          boxShadow: AppShadows.surface,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? AppColors.textOnDark
                          : AppColors.textPrimary,
                    ),
                  ),
                ),
                AnimatedScale(
                  scale: selected ? 1.0 : 0.75,
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  curve: Curves.easeOutBack,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? AppColors.sproutLime : AppColors.well,
                    ),
                    child: selected
                        ? const Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: AppColors.obsidian,
                          )
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              profile.subtitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: selected
                    ? AppColors.textOnDarkMuted
                    : AppColors.textSecondary,
                height: 1.25,
              ),
            ),
            const Spacer(),
            Text(
              'Eşik %${profile.moistureThresholdPct}  Hedef %${profile.targetMoisturePct}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? AppColors.sproutLime : AppColors.leafGreen,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CupertinoSliderRow extends StatelessWidget {
  const _CupertinoSliderRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              Text(
                valueLabel,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: AppColors.leafGreen,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          SizedBox(
            width: double.infinity,
            child: CupertinoSlider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              activeColor: AppColors.leafGreen,
              thumbColor: Colors.white,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
