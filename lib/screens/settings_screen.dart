import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/default_profiles.dart';
import '../models/plant_models.dart';
import '../services/ble_plant_repository.dart';
import '../state/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/ios_motion.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _urlController;
  late TextEditingController _deviceIdController;
  late TextEditingController _tokenController;
  late TextEditingController _dryAdcController;
  late TextEditingController _wetAdcController;

  String? _connectionResult;
  String? _bleStatusMessage;
  bool _testing = false;
  bool _showAdvancedFirebase = false;
  bool _showManualAdc = false;

  @override
  void initState() {
    super.initState();
    final conn = widget.controller.connectionConfig;
    final cfg = widget.controller.config;
    _urlController = TextEditingController(text: conn.databaseUrl);
    _deviceIdController = TextEditingController(text: conn.deviceId);
    _tokenController = TextEditingController(text: conn.authToken);
    _dryAdcController = TextEditingController(text: cfg.dryAdc.toString());
    _wetAdcController = TextEditingController(text: cfg.wetAdc.toString());
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final cfg = widget.controller.config;
    if (oldWidget.controller.config.dryAdc != cfg.dryAdc &&
        _dryAdcController.text != cfg.dryAdc.toString()) {
      _dryAdcController.text = cfg.dryAdc.toString();
    }
    if (oldWidget.controller.config.wetAdc != cfg.wetAdc &&
        _wetAdcController.text != cfg.wetAdc.toString()) {
      _wetAdcController.text = cfg.wetAdc.toString();
    }
  }

  @override
  void dispose() {
    _urlController.dispose();
    _deviceIdController.dispose();
    _tokenController.dispose();
    _dryAdcController.dispose();
    _wetAdcController.dispose();
    super.dispose();
  }

  Future<void> _saveConnection() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final next = widget.controller.connectionConfig.copyWith(
      transport: ConnectionTransport.firebase,
      databaseUrl: _urlController.text.trim(),
      deviceId: _deviceIdController.text.trim().isEmpty
          ? 'akilli-cicek-01'
          : _deviceIdController.text.trim(),
      authToken: _tokenController.text.trim(),
    );
    await widget.controller.updateConnectionConfig(next);
    if (mounted) {
      setState(() {
        _connectionResult = 'Firebase bağlantısı kaydedildi.';
      });
    }
  }

  Future<void> _calibrateCurrent({required bool isDry}) async {
    HapticFeedback.selectionClick();
    final raw = widget.controller.reading.soilRaw;
    final cfg = widget.controller.config;
    if (isDry) {
      final dry = raw.clamp(500, 4095);
      if (dry <= cfg.wetAdc + 100) {
        if (mounted) {
          showTopToast(
            context,
            'Kuru değer ($dry) ıslak değerinden (${cfg.wetAdc}) büyük olmalı.',
            icon: Icons.warning_amber_rounded,
            iconColor: AppColors.warningAmber,
          );
        }
        return;
      }
      _dryAdcController.text = dry.toString();
      await widget.controller.updateTankAndCalibration(dryAdc: dry);
      if (mounted) {
        showTopToast(context, 'Kuru eşiği ($dry) kaydedildi.');
      }
    } else {
      final wet = raw.clamp(200, 4095);
      if (wet >= cfg.dryAdc - 100) {
        if (mounted) {
          showTopToast(
            context,
            'Sensör henüz ıslak okumuyor (ADC: $wet). Suya batırıp tekrar deneyin.',
            icon: Icons.warning_amber_rounded,
            iconColor: AppColors.warningAmber,
          );
        }
        return;
      }
      _wetAdcController.text = wet.toString();
      await widget.controller.updateTankAndCalibration(wetAdc: wet);
      if (mounted) {
        showTopToast(
          context,
          'Islak eşiği ($wet) kaydedildi.',
          iconColor: AppColors.waterBlueBright,
        );
      }
    }
  }

  Future<void> _openTankDialog(BuildContext context) async {
    final c = widget.controller;
    final res = await showDialog<({int cap, int flow, bool refill})>(
      context: context,
      builder: (_) => _SettingsTankDialog(
        initialCapacityMl: c.config.tankCapacityMl,
        initialFlowMlPerSec: c.config.pumpFlowMlPerSec,
        initiallyRefill: c.reading.tankLevelPct <= 10.0,
      ),
    );
    if (res != null) {
      await c.updateTankAndCalibration(
        tankCapacityMl: res.cap.clamp(200, 20000),
        pumpFlowMlPerSec: res.flow.clamp(2, 200),
        refillTankToFull: res.refill,
      );
      if (context.mounted) {
        showTopToast(
          context,
          res.refill
              ? 'Depo ayarlandı ve %100 dolduruldu.'
              : 'Depo ayarları güncellendi.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final cfg = c.config;
    final reading = c.reading;
    final alerts = c.alerts;
    final isBle = c.isBluetoothMode;
    final devices = c.scannedBleDevices;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final animDur =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220);

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 114),
      children: [
        Text(
          'Ayarlar ve uyarılar',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Bağlantı, tek dokunuşla sensör kalibrasyonu ve depo ayarları.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        SlidingSegmentControl<ConnectionTransport>(
          items: const [
            (value: ConnectionTransport.firebase, label: 'Firebase (Wi-Fi)'),
            (value: ConnectionTransport.bluetooth, label: 'Bluetooth (BLE)'),
          ],
          selected: c.transport,
          onChanged: (mode) => c.setTransport(mode),
        ),
        const SizedBox(height: 16),
        if (isBle) ...[
          InsetGroupedSection(
            header: 'Bluetooth bağlantısı (ESP32 BLE)',
            footer: _bleStatusMessage ??
                'Doğrudan düşük gecikmeli bağlantı (~50 ms). ESP32 adı: Akilli-Cicek.',
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Icon(
                      c.isBluetoothConnected
                          ? Icons.bluetooth_connected_rounded
                          : Icons.bluetooth_rounded,
                      size: 20,
                      color: c.isBluetoothConnected
                          ? AppColors.leafGreen
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        c.isBluetoothConnected
                            ? 'Bağlı: ${c.bluetoothDeviceName}'
                            : 'Bağlı cihaz yok',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: c.isBluetoothConnected
                              ? AppColors.leafGreen
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (!c.isBluetoothConnected && c.hasSavedBluetoothDevice)
                SettingsActionRow(
                  label: 'Son cihaza bağlan (${c.connectionConfig.bluetoothDeviceName})',
                  color: AppColors.leafGreen,
                  loading: c.isBusy,
                  onTap: () async {
                    setState(() => _bleStatusMessage = 'Yeniden bağlanıyor...');
                    final err = await c.reconnectSavedBluetooth();
                    if (context.mounted) {
                      setState(() {
                        _bleStatusMessage =
                            err ?? '${c.bluetoothDeviceName} bağlandı.';
                      });
                      if (err == null) {
                        showTopToast(context, 'Bluetooth bağlandı.');
                      }
                    }
                  },
                ),
              SettingsActionRow(
                label: c.isScanningBle
                    ? 'Cihazlar taranıyor...'
                    : 'Bluetooth Cihazlarını Tara',
                loading: c.isScanningBle,
                color: AppColors.waterBlue,
                onTap: () async {
                  setState(() => _bleStatusMessage = null);
                  final err = await c.scanBluetoothDevices();
                  if (mounted && err != null) {
                    setState(() => _bleStatusMessage = err);
                  }
                },
              ),
              if (c.isBluetoothConnected)
                SettingsActionRow(
                  label: 'Bağlantıyı Kes',
                  color: AppColors.alertRed,
                  onTap: () async {
                    await c.disconnectBluetooth();
                    if (context.mounted) {
                      setState(() {
                        _bleStatusMessage = 'Bluetooth bağlantısı kesildi.';
                      });
                      showTopToast(
                        context,
                        'Bluetooth bağlantısı kesildi.',
                        icon: Icons.bluetooth_disabled_rounded,
                        iconColor: AppColors.warningAmber,
                      );
                    }
                  },
                ),
            ],
          ),
          if (devices.isNotEmpty) ...[
            const SizedBox(height: 14),
            InsetGroupedSection(
              header: 'Bulunan cihazlar',
              children: devices.map((d) {
                final connected = c.isBluetoothConnected &&
                    c.connectionConfig.bluetoothDeviceId == d.id;
                return _BleDeviceRow(
                  device: d,
                  connected: connected,
                  busy: c.isBusy,
                  onTap: () async {
                    setState(() => _bleStatusMessage = '${d.name} bağlanıyor...');
                    final err = await c.connectBluetoothDevice(d);
                    if (context.mounted) {
                      setState(() {
                        _bleStatusMessage =
                            err ?? '${d.name} ile Bluetooth bağlantısı kuruldu.';
                      });
                      if (err == null) {
                        showTopToast(context, '${d.name} bağlandı.');
                      }
                    }
                  },
                );
              }).toList(),
            ),
          ],
        ] else ...[
          InsetGroupedSection(
            header: 'Bulut bağlantısı (ESP32)',
            footer: _connectionResult,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: c.isOnline
                            ? AppColors.leafGreen
                            : AppColors.alertRed,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.connectionConfig.deviceId,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            c.isOnline
                                ? 'Firebase üzerinden bağlı'
                                : 'Cihazdan yanıt bekleniyor',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.isOnline
                            ? AppColors.leafGreenSoft
                            : AppColors.alertSoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        c.isOnline ? 'Çevrimiçi' : 'Çevrimdışı',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: c.isOnline
                              ? AppColors.leafGreen
                              : AppColors.alertRed,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SettingsActionRow(
                label:
                    _testing ? 'Bağlantı test ediliyor...' : 'Bağlantıyı Test Et',
                loading: _testing,
                onTap: () async {
                  await _saveConnection();
                  setState(() => _testing = true);
                  final res = await c.testFirebaseConnection();
                  if (context.mounted) {
                    setState(() {
                      _testing = false;
                      _connectionResult = res;
                    });
                    showTopToast(context, res);
                  }
                },
              ),
              InkWell(
                onTap: () => setState(
                  () => _showAdvancedFirebase = !_showAdvancedFirebase,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 13.5,
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Gelişmiş sunucu ayarları',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      AnimatedRotation(
                        turns: _showAdvancedFirebase ? 0.25 : 0.0,
                        duration: animDur,
                        child: const Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: AppColors.textTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedSize(
                duration: animDur,
                curve: Curves.easeOutCubic,
                child: Offstage(
                  offstage: !_showAdvancedFirebase,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Divider(height: 1, indent: 16),
                      SettingsFieldRow(
                        label: 'Veritabanı URL',
                        controller: _urlController,
                        hint: 'https://...-rtdb.firebaseio.com',
                        keyboardType: TextInputType.url,
                      ),
                      const Divider(height: 1, indent: 16),
                      SettingsFieldRow(
                        label: 'Cihaz ID',
                        controller: _deviceIdController,
                        hint: 'akilli-cicek-01',
                      ),
                      const Divider(height: 1, indent: 16),
                      SettingsFieldRow(
                        label: 'Auth Token',
                        controller: _tokenController,
                        hint: 'İsteğe bağlı',
                        obscureText: true,
                      ),
                      const Divider(height: 1, indent: 16),
                      SettingsActionRow(
                        label: 'Sunucu Ayarlarını Kaydet',
                        color: AppColors.leafGreen,
                        onTap: () async {
                          await _saveConnection();
                          if (context.mounted) {
                            showTopToast(context, 'Firebase ayarları kaydedildi.');
                          }
                        },
                      ),
                      const Divider(height: 1, indent: 16),
                      SettingsActionRow(
                        label: 'ESP32 Firebase JSON şeması',
                        color: AppColors.textPrimary,
                        showChevron: true,
                        onTap: () => _showSchemaSheet(context),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        InsetGroupedSection(
          header: 'Sensör kalibrasyonu (Tek dokunuş)',
          footer:
              'Aktif eşikler: Kuru (DRY_ON) ${cfg.dryAdc} · Islak (WET_OFF) ${cfg.wetAdc}',
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Anlık sensör (ADC)',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${reading.soilRaw}  (%${reading.soilMoisturePct.round()})',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.leafGreen,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: PressScale(
                      enabled: !c.isBusy,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.warningSoft,
                          foregroundColor: AppColors.warningAmber,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: c.isBusy
                            ? null
                            : () => _calibrateCurrent(isDry: true),
                        child: const Text(
                          'Şu an kuru',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PressScale(
                      enabled: !c.isBusy,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.waterBlueSoft,
                          foregroundColor: AppColors.waterBlue,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: c.isBusy
                            ? null
                            : () => _calibrateCurrent(isDry: false),
                        child: const Text(
                          'Şu an ıslak',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SettingsActionRow(
              label: 'Varsayılan değerlere dön (3500 / 3000)',
              color: AppColors.textSecondary,
              onTap: c.isBusy
                  ? null
                  : () async {
                      _dryAdcController.text = '3500';
                      _wetAdcController.text = '3000';
                      await c.updateTankAndCalibration(
                        dryAdc: 3500,
                        wetAdc: 3000,
                      );
                      if (context.mounted) {
                        showTopToast(context, 'Varsayılan ADC geri yüklendi.');
                      }
                    },
            ),
            InkWell(
              onTap: () => setState(() => _showManualAdc = !_showManualAdc),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 13,
                ),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Elle ADC değerleri',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    AnimatedRotation(
                      turns: _showManualAdc ? 0.25 : 0.0,
                      duration: animDur,
                      child: const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedSize(
              duration: animDur,
              curve: Curves.easeOutCubic,
              child: Offstage(
                offstage: !_showManualAdc,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(height: 1, indent: 16),
                    SettingsFieldRow(
                      label: 'DRY_ON (Kuru ADC)',
                      controller: _dryAdcController,
                      keyboardType: TextInputType.number,
                    ),
                    const Divider(height: 1, indent: 16),
                    SettingsFieldRow(
                      label: 'WET_OFF (Islak ADC)',
                      controller: _wetAdcController,
                      keyboardType: TextInputType.number,
                    ),
                    const Divider(height: 1, indent: 16),
                    SettingsActionRow(
                      label: 'Kalibrasyonu Kaydet',
                      color: AppColors.leafGreen,
                      onTap: () async {
                        FocusManager.instance.primaryFocus?.unfocus();
                        final dry = (int.tryParse(_dryAdcController.text.trim()) ?? 3500)
                            .clamp(500, 4095);
                        final wet = (int.tryParse(_wetAdcController.text.trim()) ?? 3000)
                            .clamp(200, 4095);
                        if (dry <= wet + 50) {
                          if (context.mounted) {
                            showTopToast(
                              context,
                              'DRY_ON değeri WET_OFF değerinden en az 50 büyük olmalı.',
                              icon: Icons.warning_amber_rounded,
                              iconColor: AppColors.warningAmber,
                            );
                          }
                          return;
                        }
                        await c.updateTankAndCalibration(
                          dryAdc: dry,
                          wetAdc: wet,
                        );
                        if (context.mounted) {
                          showTopToast(context, 'ADC kalibrasyonu güncellendi.');
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        InsetGroupedSection(
          header: 'Su deposu ve pompa',
          children: [
            SettingsActionRow(
              label: 'Depo hacmi ve pompa debisi',
              color: AppColors.textPrimary,
              trailingText: '${cfg.tankCapacityMl} mL · ${cfg.pumpFlowMlPerSec} mL/sn',
              onTap: () => _openTankDialog(context),
            ),
            SettingsActionRow(
              label: 'Depoyu doldurdum (%100)',
              color: AppColors.waterBlue,
              onTap: c.isBusy
                  ? null
                  : () async {
                      HapticFeedback.lightImpact();
                      await c.markTankRefilled();
                      if (context.mounted) {
                        showTopToast(
                          context,
                          'Depo %100 olarak güncellendi.',
                          iconColor: AppColors.waterBlueBright,
                        );
                      }
                    },
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (alerts.isEmpty)
          InsetGroupedSection(
            header: 'Uyarı geçmişi',
            children: const [
              Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Kayıtlı uyarı yok — sistem normal çalışıyor.',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          )
        else
          InsetGroupedSection(
            header: 'Uyarı geçmişi',
            trailingHeader: TextButton(
              onPressed: c.markAllAlertsRead,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text('Okundu işaretle'),
            ),
            dividerIndent: 30,
            children: alerts.map((a) {
              final color = a.severity == AlertSeverity.critical
                  ? AppColors.alertRed
                  : (a.severity == AlertSeverity.warning
                      ? AppColors.warningAmber
                      : AppColors.leafGreen);
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 3,
                      height: 34,
                      margin: const EdgeInsets.only(top: 2),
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
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  void _showSchemaSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => const _JsonSchemaSheet(),
    );
  }
}

class _SettingsTankDialog extends StatefulWidget {
  const _SettingsTankDialog({
    required this.initialCapacityMl,
    required this.initialFlowMlPerSec,
    required this.initiallyRefill,
  });

  final int initialCapacityMl;
  final int initialFlowMlPerSec;
  final bool initiallyRefill;

  @override
  State<_SettingsTankDialog> createState() => _SettingsTankDialogState();
}

class _SettingsTankDialogState extends State<_SettingsTankDialog> {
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
              CupertinoSwitch(
                value: _refillToFull,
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

class _JsonSchemaSheet extends StatefulWidget {
  const _JsonSchemaSheet();

  @override
  State<_JsonSchemaSheet> createState() => _JsonSchemaSheetState();
}

class _JsonSchemaSheetState extends State<_JsonSchemaSheet> {
  bool _copied = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'ESP32 Firebase JSON şeması',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    Clipboard.setData(
                      const ClipboardData(text: kFirebaseSchemaExample),
                    );
                    _timer?.cancel();
                    setState(() => _copied = true);
                    _timer = Timer(const Duration(milliseconds: 2500), () {
                      if (mounted) setState(() => _copied = false);
                    });
                  },
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 16,
                  ),
                  label: Text(_copied ? 'Kopyalandı' : 'Kopyala'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: SingleChildScrollView(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.obsidian,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const SelectableText(
                    kFirebaseSchemaExample,
                    style: TextStyle(
                      color: AppColors.sproutLime,
                      fontSize: 11.5,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BleDeviceRow extends StatelessWidget {
  const _BleDeviceRow({
    required this.device,
    required this.connected,
    required this.busy,
    required this.onTap,
  });

  final BleScannedDevice device;
  final bool connected;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final signalColor = device.rssi >= -70
        ? AppColors.leafGreen
        : (device.rssi >= -85 ? AppColors.warningAmber : AppColors.alertRed);
    return InkWell(
      onTap: busy ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(
              device.matchesService
                  ? Icons.spa_rounded
                  : Icons.bluetooth_rounded,
              size: 19,
              color: connected
                  ? AppColors.leafGreen
                  : (device.matchesService
                      ? AppColors.waterBlue
                      : AppColors.textSecondary),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    device.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.signal_cellular_alt_rounded,
                        size: 12,
                        color: signalColor,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '${device.rssi} dBm · ${device.id}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textTertiary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              connected ? 'Bağlı' : 'Bağlan',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: connected ? AppColors.leafGreen : AppColors.waterBlue,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
