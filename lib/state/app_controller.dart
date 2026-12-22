import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/default_profiles.dart';
import '../models/plant_models.dart';
import '../services/ble_plant_repository.dart';
import '../services/firebase_rtdb_repository.dart';
import '../services/plant_repository.dart';

class AppController extends ChangeNotifier {
  AppController({
    PlantRepository? repository,
    BlePlantRepository? bleRepository,
    this.enableAutoPolling = true,
  })  : _injectedRepository = repository,
        _bleRepository = bleRepository ?? BlePlantRepository();

  static const _prefsConnectionKey = 'akilli_cicek_firebase_config_v1';
  static const _prefsDeviceConfigKey = 'akilli_cicek_device_config_v1';

  final PlantRepository? _injectedRepository;
  final BlePlantRepository _bleRepository;
  final bool enableAutoPolling;

  late PlantRepository _repository;
  Timer? _pollingTimer;
  Timer? _pumpTickTimer;
  StreamSubscription<DeviceSnapshot>? _bleSub;
  Duration _currentPollInterval = const Duration(milliseconds: 1200);
  int _fastPollCounter = 0;
  bool _disposed = false;

  FirebaseConnectionConfig _connectionConfig =
      FirebaseConnectionConfig.defaults();
  DeviceSnapshot? _snapshot;
  final List<AppAlert> _alerts = [];
  bool _isLoading = true;
  bool _isBusy = false;
  bool _isScanningBle = false;
  List<BleScannedDevice> _scannedBleDevices = const [];
  String? _errorMessage;
  bool _prevPumpOn = false;
  bool _pendingPumpStart = false;
  bool _pendingPumpStop = false;
  DateTime? _pendingCommandAt;
  DateTime? _lastSyncedAt;
  int _livePumpElapsedSec = 0;
  int _lastServerPumpElapsedSec = -1;

  FirebaseConnectionConfig get connectionConfig => _connectionConfig;
  DeviceSnapshot? get snapshot => _snapshot;
  List<AppAlert> get alerts => List.unmodifiable(_alerts);
  int get unreadAlertCount => _alerts.where((a) => !a.isRead).length;
  bool get isLoading => _isLoading;
  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  bool get isInstantTestMode =>
      activeProfile.minIntervalHours <= 0 && !config.vacationMode;
  bool get hasSavedBluetoothDevice =>
      _connectionConfig.bluetoothDeviceId.trim().isNotEmpty;
  ConnectionTransport get transport => _connectionConfig.transport;
  bool get isBluetoothMode => transport == ConnectionTransport.bluetooth;
  bool get isBluetoothConnected => _bleRepository.isConnected;
  String get bluetoothDeviceName =>
      _bleRepository.connectedDeviceName ??
      _connectionConfig.bluetoothDeviceName;
  bool get isScanningBle => _isScanningBle;
  List<BleScannedDevice> get scannedBleDevices =>
      List.unmodifiable(_scannedBleDevices);
  bool get isPumpRunning => reading.pumpOn;
  bool get isStartingPump => _pendingPumpStart && !reading.pumpOn;
  bool get isStoppingPump => _pendingPumpStop && reading.pumpOn;
  int get displayPumpElapsedSec =>
      reading.pumpOn ? _livePumpElapsedSec.clamp(0, activeProfile.maxPumpSec) : 0;

  SensorReading get reading =>
      _snapshot?.reading ??
      SensorReading(
        soilMoisturePct: 0,
        soilRaw: 0,
        temperatureC: 0,
        airHumidityPct: 0,
        tankLevelPct: 0,
        pumpOn: false,
        inCooldown: false,
        cooldownRemainingSec: 0,
        pumpElapsedSec: 0,
        lastSeen: DateTime.now(),
      );

  DeviceConfig get config =>
      _snapshot?.config ??
      const DeviceConfig(
        activeProfileId: 'menekse',
        customProfile: kDefaultCustomProfile,
        vacationMode: false,
        tankCapacityMl: 2000,
        pumpFlowMlPerSec: 18,
        dryAdc: 3500,
        wetAdc: 3000,
        doseRatePctPerSec: 1.8,
      );

  PlantProfile get activeProfile =>
      resolveProfileById(config.activeProfileId, config.customProfile);

  List<HistoryPoint> get history => _snapshot?.history ?? const [];
  List<WateringLogEntry> get wateringLogs =>
      _snapshot?.wateringLogs ?? const [];
  bool get isOnline => _snapshot?.isOnline ?? false;

  WateringConditions get wateringConditions => WateringConditions.evaluate(
        reading: reading,
        profile: activeProfile,
        config: config,
        now: DateTime.now(),
        lastWateringTime:
            wateringLogs.isNotEmpty ? wateringLogs.first.timestamp : null,
      );

  /// Slide 10: Smart adaptive dose calculation.
  int get recommendedDoseSec {
    final deficit =
        (activeProfile.targetMoisturePct - reading.soilMoisturePct)
            .clamp(3.0, 60.0);
    final rate = config.doseRatePctPerSec.clamp(0.4, 5.0);
    var seconds = (deficit / rate).round();
    if (config.vacationMode) {
      seconds = (seconds * 0.7).round();
    }
    return seconds.clamp(3, activeProfile.maxPumpSec);
  }

  /// Slide 12: Kalan su = depo hacmi - (pompa süresi × debi)
  double get remainingWaterMl =>
      (config.tankCapacityMl * (reading.tankLevelPct / 100.0))
          .clamp(0.0, config.tankCapacityMl.toDouble());

  double get avgDailyWaterMl {
    if (wateringLogs.isEmpty) {
      return (recommendedDoseSec * config.pumpFlowMlPerSec).toDouble();
    }
    final now = DateTime.now();
    final recent = wateringLogs.where(
      (l) => now.difference(l.timestamp).inDays <= 7,
    );
    final source = recent.isNotEmpty ? recent.toList() : wateringLogs;
    final totalMl = source.fold<double>(
      0.0,
      (sum, entry) => sum + (entry.durationSec * config.pumpFlowMlPerSec),
    );
    final oldest = source.last.timestamp;
    final spanDays = now.difference(oldest).inHours / 24.0;
    final days = spanDays.clamp(1.0, 7.0);
    return (totalMl / days).clamp(40.0, 2000.0);
  }

  double get estimatedDaysRemaining =>
      (remainingWaterMl / avgDailyWaterMl).clamp(0.0, 99.0);

  /// Slide 11: LED status (Yeşil = normal, Sarı = uyarı, Kırmızı = hata).
  LedStatus get ledStatus {
    if (!isOnline ||
        reading.isSensorFault ||
        reading.tankLevelPct <= 5.0 ||
        reading.inCooldown) {
      return LedStatus.red;
    }
    if (reading.tankLevelPct <= 20.0 || config.vacationMode) {
      return LedStatus.yellow;
    }
    return LedStatus.green;
  }

  String get statusHeadline {
    if (!isOnline) return 'Bağlantı koptu';
    if (reading.isSensorFault) return 'Sensör arızası';
    if (reading.inCooldown) {
      return 'Emniyet duruşu (${reading.cooldownRemainingSec} sn)';
    }
    if (reading.pumpOn) {
      return 'Pompa çalışıyor ($displayPumpElapsedSec sn)';
    }
    if (reading.tankLevelPct <= 5.0) return 'Depo boş';
    if (reading.tankLevelPct <= 20.0) return 'Depo az kaldı';
    if (config.vacationMode) return 'Tatil modu aktif';
    if (wateringConditions.soilDry) return 'Sulama bekleniyor';
    return 'Normal';
  }

  Future<void> initialize() async {
    _isLoading = true;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final connStr = prefs.getString(_prefsConnectionKey);
      if (connStr != null && connStr.isNotEmpty) {
        final decoded = jsonDecode(connStr);
        if (decoded is Map<String, dynamic>) {
          _connectionConfig = FirebaseConnectionConfig.fromJson(decoded);
        }
      }
    } catch (_) {
      // Ignore corrupted preferences and start with defaults.
    }

    _rebuildRepository();
    await refresh();
    _startPolling();
    _isLoading = false;
    _safeNotify();
  }

  void _rebuildRepository() {
    if (_injectedRepository != null) {
      _repository = _injectedRepository;
      return;
    }
    if (isBluetoothMode) {
      _repository = _bleRepository;
      _bleSub ??= _bleRepository.snapshotStream.listen((snap) {
        _snapshot = snap;
        if (snap.isOnline) {
          _errorMessage = null;
          _lastSyncedAt = DateTime.now();
        }
        _evaluateAlerts(snap);
        _syncPumpTimers();
        _safeNotify();
      });
    } else {
      _bleSub?.cancel();
      _bleSub = null;
      _repository = FirebaseRtdbRepository(connectionConfig: _connectionConfig);
    }
  }

  bool get _shouldPollHttp =>
      enableAutoPolling && (_injectedRepository != null || !isBluetoothMode);

  Duration get _desiredPollDuration =>
      (reading.pumpOn || _pendingPumpStart || _pendingPumpStop)
          ? const Duration(milliseconds: 650)
          : const Duration(milliseconds: 1200);

  void _startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    if (!_shouldPollHttp) return;
    _currentPollInterval = _desiredPollDuration;
    _pollingTimer = Timer.periodic(_currentPollInterval, (_) {
      refresh(silent: true);
    });
  }

  void _updatePollingCadence() {
    if (!_shouldPollHttp) {
      _pollingTimer?.cancel();
      _pollingTimer = null;
      return;
    }
    final desired = _desiredPollDuration;
    if (_pollingTimer == null || desired != _currentPollInterval) {
      _pollingTimer?.cancel();
      _currentPollInterval = desired;
      _pollingTimer = Timer.periodic(desired, (_) {
        refresh(silent: true);
      });
    }
  }

  void _syncPumpTimers() {
    if (_pendingCommandAt != null &&
        DateTime.now().difference(_pendingCommandAt!).inSeconds >= 10) {
      _pendingPumpStart = false;
      _pendingPumpStop = false;
      _pendingCommandAt = null;
    }

    if (reading.pumpOn) {
      _pendingPumpStart = false;
      if (reading.pumpElapsedSec != _lastServerPumpElapsedSec) {
        _lastServerPumpElapsedSec = reading.pumpElapsedSec;
        _livePumpElapsedSec = reading.pumpElapsedSec;
      }
      _pumpTickTimer ??= Timer.periodic(const Duration(seconds: 1), (_) {
        if (_disposed || !reading.pumpOn) return;
        _livePumpElapsedSec =
            (_livePumpElapsedSec + 1).clamp(0, activeProfile.maxPumpSec);
        _safeNotify();
      });
    } else {
      _pendingPumpStop = false;
      _pumpTickTimer?.cancel();
      _pumpTickTimer = null;
      _livePumpElapsedSec = 0;
      _lastServerPumpElapsedSec = -1;
    }

    _updatePollingCadence();
  }

  Future<void> refresh({bool silent = false, bool forceFull = false}) async {
    if (!silent) {
      _errorMessage = null;
    }
    if (_injectedRepository == null &&
        isBluetoothMode &&
        !_bleRepository.isConnected) {
      if (_snapshot != null) {
        _snapshot = DeviceSnapshot(
          reading: _snapshot!.reading,
          config: _snapshot!.config,
          history: _snapshot!.history,
          wateringLogs: _snapshot!.wateringLogs,
          isOnline: false,
        );
      }
      _syncPumpTimers();
      _safeNotify();
      return;
    }
    try {
      final includeHistory =
          forceFull || !silent || _snapshot == null || (_fastPollCounter % 8 == 0);
      _fastPollCounter++;
      final fetched = await _repository.fetchSnapshot(
        includeHistory: includeHistory,
        previous: _snapshot,
      );
      _snapshot = fetched;
      _errorMessage = null;
      _lastSyncedAt = DateTime.now();
      _evaluateAlerts(fetched);
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Bad state: ', '');
      if (_snapshot != null) {
        _snapshot = DeviceSnapshot(
          reading: _snapshot!.reading,
          config: _snapshot!.config,
          history: _snapshot!.history,
          wateringLogs: _snapshot!.wateringLogs,
          isOnline: false,
        );
      }
      _addAlertIfMissing(
        type: AlertType.connectionLost,
        severity: AlertSeverity.critical,
        title: 'Bağlantı koptu',
        message: _errorMessage ?? 'ESP32 cihazından veri alınamıyor.',
      );
    }
    _syncPumpTimers();
    _safeNotify();
  }

  void _evaluateAlerts(DeviceSnapshot snap) {
    final r = snap.reading;

    if (!snap.isOnline) {
      _addAlertIfMissing(
        type: AlertType.connectionLost,
        severity: AlertSeverity.critical,
        title: 'Bağlantı koptu',
        message: 'Cihazdan 5 dakikadır yaşam sinyali gelmiyor.',
      );
    }

    if (r.tankLevelPct <= 5.0) {
      _addAlertIfMissing(
        type: AlertType.tankEmpty,
        severity: AlertSeverity.critical,
        title: 'Depo boş',
        message: 'Pompayı susuz çalışmaktan korumak için sulama durduruldu.',
      );
    } else if (r.tankLevelPct <= 20.0) {
      _addAlertIfMissing(
        type: AlertType.tankLow,
        severity: AlertSeverity.warning,
        title: 'Su deposu az kaldı',
        message: 'Depo seviyesi %${r.tankLevelPct.round()}. Yakında su ekleyin.',
      );
    }

    if (r.isSensorFault) {
      _addAlertIfMissing(
        type: AlertType.sensorFault,
        severity: AlertSeverity.critical,
        title: 'Sensör arızası',
        message:
            'Toprak nem sensörü uç değer (${r.soilRaw}) okuyor. Kablo bağlantısını kontrol edin.',
      );
    }

    if (r.inCooldown) {
      _addAlertIfMissing(
        type: AlertType.wateringTooLong,
        severity: AlertSeverity.warning,
        title: 'Sulama normalden uzun sürdü',
        message:
            'Emniyet sınırı aşıldığı için pompa durduruldu ve bekleme moduna geçti.',
      );
    }

    if (_prevPumpOn && !r.pumpOn && !r.inCooldown && r.tankLevelPct > 5.0) {
      _alerts.insert(
        0,
        AppAlert(
          id: 'watered_${DateTime.now().millisecondsSinceEpoch}',
          type: AlertType.watered,
          severity: AlertSeverity.info,
          title: 'Çiçek sulandı',
          message:
              'Toprak nemi %${r.soilMoisturePct.round()} seviyesine ulaştı.',
          timestamp: DateTime.now(),
        ),
      );
    }
    _prevPumpOn = r.pumpOn;
  }

  void _addAlertIfMissing({
    required AlertType type,
    required AlertSeverity severity,
    required String title,
    required String message,
  }) {
    final recentlyAdded = _alerts.any(
      (a) =>
          a.type == type &&
          DateTime.now().difference(a.timestamp).inMinutes < 10,
    );
    if (recentlyAdded) return;
    _alerts.insert(
      0,
      AppAlert(
        id: '${type.name}_${DateTime.now().millisecondsSinceEpoch}',
        type: type,
        severity: severity,
        title: title,
        message: message,
        timestamp: DateTime.now(),
      ),
    );
  }

  void markAllAlertsRead() {
    for (int i = 0; i < _alerts.length; i++) {
      _alerts[i] = _alerts[i].copyWith(isRead: true);
    }
    _safeNotify();
  }

  Future<void> selectProfile(String profileId) async {
    await _updateAndPersistConfig(config.copyWith(activeProfileId: profileId));
  }

  Future<void> saveCustomProfile(PlantProfile profile) async {
    await _updateAndPersistConfig(
      config.copyWith(
        activeProfileId: 'custom',
        customProfile: profile.copyWith(id: 'custom', isCustom: true),
      ),
    );
  }

  Future<void> setInstantTestMode(bool enabled) async {
    if (enabled) {
      final base = activeProfile;
      await saveCustomProfile(
        base.copyWith(
          id: 'custom',
          name: 'Özel profil',
          isCustom: true,
          minIntervalHours: 0,
        ),
      );
      if (config.vacationMode) {
        await toggleVacationMode(false);
      }
    } else if (config.activeProfileId == 'custom' &&
        config.customProfile.minIntervalHours <= 0) {
      await saveCustomProfile(
        config.customProfile.copyWith(minIntervalHours: 18),
      );
    }
  }

  Future<void> toggleVacationMode([bool? enabled]) async {
    final nextVal = enabled ?? !config.vacationMode;
    await _updateAndPersistConfig(config.copyWith(vacationMode: nextVal));
  }

  Future<void> updateTankAndCalibration({
    int? tankCapacityMl,
    int? pumpFlowMlPerSec,
    int? dryAdc,
    int? wetAdc,
    bool refillTankToFull = false,
  }) async {
    await _updateAndPersistConfig(
      config.copyWith(
        tankCapacityMl: tankCapacityMl ?? config.tankCapacityMl,
        pumpFlowMlPerSec: pumpFlowMlPerSec ?? config.pumpFlowMlPerSec,
        dryAdc: dryAdc ?? config.dryAdc,
        wetAdc: wetAdc ?? config.wetAdc,
      ),
    );
    if (refillTankToFull) {
      await markTankRefilled();
    }
  }

  Future<void> _updateAndPersistConfig(DeviceConfig nextConfig) async {
    _isBusy = true;
    _safeNotify();
    try {
      await _repository.updateConfig(nextConfig);
      if (_snapshot != null) {
        _snapshot = DeviceSnapshot(
          reading: _snapshot!.reading,
          config: nextConfig,
          history: _snapshot!.history,
          wateringLogs: _snapshot!.wateringLogs,
          isOnline: _snapshot!.isOnline,
        );
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsDeviceConfigKey,
        jsonEncode(nextConfig.toJson()),
      );
      await refresh(silent: true);
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Bad state: ', '');
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> triggerManualWatering({int? durationSec}) async {
    final dose = (durationSec ?? recommendedDoseSec)
        .clamp(2, activeProfile.maxPumpSec);
    _pendingPumpStart = true;
    _pendingPumpStop = false;
    _pendingCommandAt = DateTime.now();
    _isBusy = true;
    _updatePollingCadence();
    _safeNotify();
    try {
      await _repository.triggerManualWatering(durationSec: dose);
      await refresh(silent: true);
    } catch (e) {
      _pendingPumpStart = false;
      _errorMessage = e.toString().replaceFirst('Bad state: ', '');
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> stopWatering() async {
    _pendingPumpStop = true;
    _pendingPumpStart = false;
    _pendingCommandAt = DateTime.now();
    _isBusy = true;
    _updatePollingCadence();
    _safeNotify();
    try {
      await _repository.stopWatering();
      await refresh(silent: true, forceFull: true);
    } catch (e) {
      _pendingPumpStop = false;
      _errorMessage = e.toString().replaceFirst('Bad state: ', '');
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> markTankRefilled() async {
    _isBusy = true;
    _safeNotify();
    try {
      await _repository.markTankRefilled();
      _alerts.removeWhere(
        (a) => a.type == AlertType.tankEmpty || a.type == AlertType.tankLow,
      );
      await refresh(silent: true, forceFull: true);
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Bad state: ', '');
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> updateConnectionConfig(FirebaseConnectionConfig next) async {
    _connectionConfig = next;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsConnectionKey, jsonEncode(next.toJson()));
    _rebuildRepository();
    _startPolling();
    await refresh(forceFull: true);
  }

  Future<void> setTransport(ConnectionTransport next) async {
    if (_connectionConfig.transport == next) return;
    _errorMessage = null;
    await updateConnectionConfig(_connectionConfig.copyWith(transport: next));
  }

  Future<String?> scanBluetoothDevices() async {
    _isScanningBle = true;
    _safeNotify();
    try {
      final ok = await _bleRepository.ensurePermissions();
      if (!ok) {
        return 'Bluetooth izni verilmedi. Lütfen uygulama izinlerini açın.';
      }
      _scannedBleDevices = await _bleRepository.scan();
      if (_scannedBleDevices.isEmpty) {
        return 'Yakında Akilli-Cicek Bluetooth cihazı bulunamadı.';
      }
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Bad state: ', '');
    } finally {
      _isScanningBle = false;
      _safeNotify();
    }
  }

  Future<String?> connectBluetoothDevice(BleScannedDevice scanned) async {
    _isBusy = true;
    _safeNotify();
    try {
      if (scanned.rawDevice != null) {
        await _bleRepository.connect(scanned.rawDevice!);
      } else {
        await _bleRepository.connectById(scanned.id);
      }
      await updateConnectionConfig(
        _connectionConfig.copyWith(
          transport: ConnectionTransport.bluetooth,
          bluetoothDeviceId: scanned.id,
          bluetoothDeviceName: scanned.name,
        ),
      );
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Bad state: ', '');
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<String?> reconnectSavedBluetooth() async {
    final savedId = _connectionConfig.bluetoothDeviceId.trim();
    if (savedId.isEmpty) {
      return 'Kayıtlı Bluetooth cihazı yok. Lütfen önce tarayın.';
    }
    _isBusy = true;
    _safeNotify();
    try {
      final ok = await _bleRepository.ensurePermissions();
      if (!ok) {
        return 'Bluetooth izni verilmedi. Lütfen uygulama izinlerini açın.';
      }
      await _bleRepository.connectById(savedId);
      await updateConnectionConfig(
        _connectionConfig.copyWith(transport: ConnectionTransport.bluetooth),
      );
      return null;
    } catch (e) {
      return e.toString().replaceFirst('Bad state: ', '');
    } finally {
      _isBusy = false;
      _safeNotify();
    }
  }

  Future<void> disconnectBluetooth() async {
    await _bleRepository.disconnect();
    _safeNotify();
  }

  Future<String> testFirebaseConnection() async {
    try {
      return await _repository.testConnection();
    } catch (e) {
      return 'Hata: ${e.toString().replaceFirst('Bad state: ', '')}';
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pollingTimer?.cancel();
    _pumpTickTimer?.cancel();
    _bleSub?.cancel();
    _bleRepository.dispose();
    super.dispose();
  }
}

