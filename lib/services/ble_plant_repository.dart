import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../data/default_profiles.dart';
import '../models/plant_models.dart';
import 'plant_repository.dart';

const String kBleServiceUuid = '4fafc201-1fb5-459e-8fcc-c5c9c331914b';
const String kBleTelemetryCharUuid = 'beb5483e-36e1-4688-b7f5-ea07361b26a8';
const String kBleCommandCharUuid = '6e400002-b5a3-f393-e0a9-e50e24dcca9e';
const String kBleDeviceNamePrefix = 'Akilli-Cicek';

class BleScannedDevice {
  const BleScannedDevice({
    required this.id,
    required this.name,
    required this.rssi,
    required this.matchesService,
    this.rawDevice,
  });

  final String id;
  final String name;
  final int rssi;
  final bool matchesService;
  final BluetoothDevice? rawDevice;
}

class BlePlantRepository implements PlantRepository {
  BlePlantRepository();

  final StreamController<DeviceSnapshot> _snapshotCtrl =
      StreamController<DeviceSnapshot>.broadcast();

  BluetoothDevice? _device;
  BluetoothCharacteristic? _telChar;
  BluetoothCharacteristic? _cmdChar;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _connSub;

  bool _isConnected = false;
  DeviceSnapshot? _lastSnapshot;
  final List<HistoryPoint> _history = [];
  final List<WateringLogEntry> _wateringLogs = [];
  bool _prevPumpOn = false;
  double _moistureBeforeWatering = 50.0;
  DateTime? _pumpStartedAt;

  Stream<DeviceSnapshot> get snapshotStream => _snapshotCtrl.stream;
  bool get isConnected => _isConnected && _device != null;
  String? get connectedDeviceId => _device?.remoteId.str;
  String? get connectedDeviceName {
    final name = _device?.platformName.trim() ?? '';
    return name.isEmpty ? null : name;
  }

  Future<bool> ensurePermissions() async {
    if (kIsWeb || !Platform.isAndroid) {
      return true;
    }
    try {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.locationWhenInUse,
      ].request();

      final scanOk = statuses[Permission.bluetoothScan]?.isGranted ?? false;
      final connectOk = statuses[Permission.bluetoothConnect]?.isGranted ?? false;
      final locOk = statuses[Permission.locationWhenInUse]?.isGranted ?? false;
      // Android 12+ requires scan+connect; Android <=11 grants location instead.
      return (scanOk && connectOk) || locOk;
    } catch (_) {
      return false;
    }
  }

  Future<List<BleScannedDevice>> scan({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final adapterState = await FlutterBluePlus.adapterState.first.timeout(
      const Duration(seconds: 3),
      onTimeout: () => BluetoothAdapterState.unknown,
    );
    if (adapterState != BluetoothAdapterState.on) {
      throw StateError(
        'Bluetooth kapalı. Lütfen telefonunuzdan Bluetooth\'u açın.',
      );
    }

    final found = <String, BleScannedDevice>{};
    final sub = FlutterBluePlus.scanResults.listen((results) {
      for (final r in results) {
        final advName = r.advertisementData.advName.trim();
        final platName = r.device.platformName.trim();
        final name = advName.isNotEmpty
            ? advName
            : (platName.isNotEmpty ? platName : 'Bilinmeyen cihaz');

        final matchesUuid = r.advertisementData.serviceUuids.any(
          (g) => g.str.toLowerCase() == kBleServiceUuid,
        );
        final matchesName =
            name.toLowerCase().contains(kBleDeviceNamePrefix.toLowerCase());
        final matchesService = matchesUuid || matchesName;

        if (!matchesService && advName.isEmpty && platName.isEmpty) {
          continue;
        }

        found[r.device.remoteId.str] = BleScannedDevice(
          id: r.device.remoteId.str,
          name: name,
          rssi: r.rssi,
          matchesService: matchesService,
          rawDevice: r.device,
        );
      }
    });

    try {
      await FlutterBluePlus.startScan(timeout: timeout);
      await Future<void>.delayed(timeout);
    } finally {
      await FlutterBluePlus.stopScan();
      await sub.cancel();
    }

    final list = found.values.toList()
      ..sort((a, b) {
        if (a.matchesService != b.matchesService) {
          return a.matchesService ? -1 : 1;
        }
        return b.rssi.compareTo(a.rssi);
      });
    return list;
  }

  Future<void> connectById(String remoteId) async {
    final device = BluetoothDevice.fromId(remoteId);
    await connect(device);
  }

  Future<void> connect(BluetoothDevice device) async {
    await disconnect();

    await device.connect(
      timeout: const Duration(seconds: 10),
      autoConnect: false,
    );
    _device = device;
    _isConnected = true;

    try {
      if (!kIsWeb && Platform.isAndroid) {
        await device.requestMtu(256);
      }
    } catch (_) {
      // MTU negotiation is optional on some stacks.
    }

    final services = await device.discoverServices();
    BluetoothCharacteristic? telChar;
    BluetoothCharacteristic? cmdChar;

    for (final s in services) {
      if (s.serviceUuid.str.toLowerCase() == kBleServiceUuid) {
        for (final c in s.characteristics) {
          final cuuid = c.characteristicUuid.str.toLowerCase();
          if (cuuid == kBleTelemetryCharUuid) {
            telChar = c;
          } else if (cuuid == kBleCommandCharUuid) {
            cmdChar = c;
          }
        }
      }
    }

    if (telChar == null || cmdChar == null) {
      await disconnect();
      throw StateError(
        'Akıllı Çiçek BLE servisi bulunamadı. Doğru ESP32 cihazını seçtiğinizden emin olun.',
      );
    }

    _telChar = telChar;
    _cmdChar = cmdChar;

    _connSub = device.connectionState.listen((state) {
      final nowConnected = state == BluetoothConnectionState.connected;
      if (!nowConnected && _isConnected) {
        _isConnected = false;
        if (_lastSnapshot != null && !_snapshotCtrl.isClosed) {
          _snapshotCtrl.add(
            DeviceSnapshot(
              reading: _lastSnapshot!.reading,
              config: _lastSnapshot!.config,
              history: _lastSnapshot!.history,
              wateringLogs: _lastSnapshot!.wateringLogs,
              isOnline: false,
            ),
          );
        }
      }
    });

    _notifySub = telChar.onValueReceived.listen((bytes) {
      _handleIncomingBytes(bytes);
    });
    await telChar.setNotifyValue(true);

    try {
      final initialBytes = await telChar.read();
      _handleIncomingBytes(initialBytes);
    } catch (_) {
      // Notifications will populate shortly if immediate read fails.
    }
  }

  Future<void> disconnect() async {
    await _notifySub?.cancel();
    _notifySub = null;
    await _connSub?.cancel();
    _connSub = null;
    final dev = _device;
    _device = null;
    _telChar = null;
    _cmdChar = null;
    _isConnected = false;
    if (dev != null) {
      try {
        await dev.disconnect();
      } catch (_) {
        // Ignore disconnect errors if already disconnected.
      }
    }
  }

  void _handleIncomingBytes(List<int> bytes) {
    if (bytes.isEmpty) return;
    try {
      final rawJson = utf8.decode(bytes);
      final snap = parseBleTelemetryPayload(rawJson);
      if (!_snapshotCtrl.isClosed) {
        _snapshotCtrl.add(snap);
      }
    } catch (_) {
      // Ignore malformed/partial BLE packet.
    }
  }

  DeviceSnapshot parseBleTelemetryPayload(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('BLE JSON payload must be an object.');
    }

    final prevCfg = _lastSnapshot?.config ??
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

    final activeProfileId =
        (decoded['pid'] as String?) ?? prevCfg.activeProfileId;
    final threshold =
        (decoded['th'] as num?)?.toInt() ?? prevCfg.customProfile.moistureThresholdPct;
    final target =
        (decoded['tg'] as num?)?.toInt() ?? prevCfg.customProfile.targetMoisturePct;
    final minInt =
        (decoded['mi'] as num?)?.toInt() ?? prevCfg.customProfile.minIntervalHours;
    final maxPump =
        (decoded['mp'] as num?)?.toInt() ?? prevCfg.customProfile.maxPumpSec;
    final vacationMode = decoded['v'] == true || decoded['v'] == 1;
    final tankCap =
        (decoded['tc'] as num?)?.toInt() ?? prevCfg.tankCapacityMl;
    final pumpFlow =
        (decoded['pf'] as num?)?.toInt() ?? prevCfg.pumpFlowMlPerSec;
    final dryAdc = (decoded['da'] as num?)?.toInt() ?? prevCfg.dryAdc;
    final wetAdc = (decoded['wa'] as num?)?.toInt() ?? prevCfg.wetAdc;
    final doseRate =
        (decoded['dr'] as num?)?.toDouble() ?? prevCfg.doseRatePctPerSec;

    final updatedCustom = activeProfileId == 'custom'
        ? prevCfg.customProfile.copyWith(
            moistureThresholdPct: threshold,
            targetMoisturePct: target,
            minIntervalHours: minInt,
            maxPumpSec: maxPump,
          )
        : prevCfg.customProfile;

    final config = DeviceConfig(
      activeProfileId: activeProfileId,
      customProfile: updatedCustom,
      vacationMode: vacationMode,
      tankCapacityMl: tankCap,
      pumpFlowMlPerSec: pumpFlow,
      dryAdc: dryAdc,
      wetAdc: wetAdc,
      doseRatePctPerSec: doseRate,
    );

    final rawAdc = ((decoded['r'] as num?)?.toInt() ?? 2650).clamp(0, 4095);
    final explicitPct = (decoded['m'] as num?)?.toDouble();
    final moisturePct = (explicitPct ??
            adcToMoisturePercent(rawAdc, dryAdc: dryAdc, wetAdc: wetAdc))
        .clamp(0.0, 100.0);
    final tempC = (decoded['t'] as num?)?.toDouble() ??
        _lastSnapshot?.reading.temperatureC ??
        0.0;
    final airHum = (decoded['h'] as num?)?.toDouble() ??
        _lastSnapshot?.reading.airHumidityPct ??
        0.0;
    final tankPct =
        ((decoded['tk'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 100.0);
    final pumpOn = decoded['p'] == true || decoded['p'] == 1;
    final inCooldown = decoded['cd'] == true || decoded['cd'] == 1;
    final cooldownRem = (decoded['cr'] as num?)?.toInt() ?? 0;
    final pumpElapsed = (decoded['pe'] as num?)?.toInt() ?? 0;

    final now = DateTime.now();
    final reading = SensorReading(
      soilMoisturePct: moisturePct,
      soilRaw: rawAdc,
      temperatureC: tempC,
      airHumidityPct: airHum,
      tankLevelPct: tankPct,
      pumpOn: pumpOn,
      inCooldown: inCooldown,
      cooldownRemainingSec: cooldownRem,
      pumpElapsedSec: pumpElapsed,
      lastSeen: now,
    );

    if (!_prevPumpOn && pumpOn) {
      _moistureBeforeWatering = moisturePct;
      _pumpStartedAt = now;
    } else if (_prevPumpOn && !pumpOn) {
      final elapsedSec = _pumpStartedAt != null
          ? now.difference(_pumpStartedAt!).inSeconds.clamp(1, maxPump)
          : pumpElapsed.clamp(1, maxPump);
      _wateringLogs.insert(
        0,
        WateringLogEntry(
          id: 'ble_${now.millisecondsSinceEpoch}',
          timestamp: now,
          durationSec: elapsedSec,
          moistureBeforePct: _moistureBeforeWatering,
          moistureAfterPct: moisturePct,
          trigger: vacationMode ? WateringTrigger.vacation : WateringTrigger.auto,
        ),
      );
      if (_wateringLogs.length > 50) {
        _wateringLogs.removeRange(50, _wateringLogs.length);
      }
      _history.add(
        HistoryPoint(
          timestamp: now,
          soilMoisturePct: moisturePct,
          temperatureC: tempC,
          tankLevelPct: tankPct,
          watered: true,
        ),
      );
    }
    _prevPumpOn = pumpOn;

    if (_history.isEmpty ||
        now.difference(_history.last.timestamp).inSeconds >= 60) {
      _history.add(
        HistoryPoint(
          timestamp: now,
          soilMoisturePct: moisturePct,
          temperatureC: tempC,
          tankLevelPct: tankPct,
        ),
      );
    }
    if (_history.length > 200) {
      _history.removeRange(0, _history.length - 200);
    }

    final snap = DeviceSnapshot(
      reading: reading,
      config: config,
      history: List.unmodifiable(_history),
      wateringLogs: List.unmodifiable(_wateringLogs),
      isOnline: _device != null ? _isConnected : true,
    );
    _lastSnapshot = snap;
    return snap;
  }

  Future<void> _sendCommand(Map<String, dynamic> cmd) async {
    final char = _cmdChar;
    if (!isConnected || char == null) {
      throw StateError(
        'Bluetooth cihazı bağlı değil. Ayarlar > Bluetooth bölümünden bağlanın.',
      );
    }
    final bytes = utf8.encode(jsonEncode(cmd));
    await char.write(bytes, withoutResponse: false);
  }

  @override
  Future<DeviceSnapshot> fetchSnapshot({
    bool includeHistory = true,
    DeviceSnapshot? previous,
  }) async {
    final char = _telChar;
    if (!isConnected || char == null) {
      throw StateError(
        'Bluetooth cihazı bağlı değil. Ayarlar > Bluetooth bölümünden ESP32\'ye bağlanın.',
      );
    }
    if (_lastSnapshot != null && !includeHistory) {
      return _lastSnapshot!;
    }
    final bytes = await char.read();
    return parseBleTelemetryPayload(utf8.decode(bytes));
  }

  @override
  Future<void> updateConfig(DeviceConfig config) async {
    final active =
        resolveProfileById(config.activeProfileId, config.customProfile);
    await _sendCommand({
      'cmd': 'cfg',
      'pid': config.activeProfileId,
      'th': active.moistureThresholdPct,
      'tg': active.targetMoisturePct,
      'mi': active.minIntervalHours,
      'mp': active.maxPumpSec,
      'v': config.vacationMode ? 1 : 0,
      'tc': config.tankCapacityMl,
      'pf': config.pumpFlowMlPerSec,
      'da': config.dryAdc,
      'wa': config.wetAdc,
    });
    if (_lastSnapshot != null) {
      _lastSnapshot = DeviceSnapshot(
        reading: _lastSnapshot!.reading,
        config: config,
        history: _lastSnapshot!.history,
        wateringLogs: _lastSnapshot!.wateringLogs,
        isOnline: _lastSnapshot!.isOnline,
      );
      if (!_snapshotCtrl.isClosed) {
        _snapshotCtrl.add(_lastSnapshot!);
      }
    }
  }

  @override
  Future<void> triggerManualWatering({required int durationSec}) async {
    await _sendCommand({'cmd': 'water', 'sec': durationSec});
  }

  @override
  Future<void> stopWatering() async {
    await _sendCommand({'cmd': 'stop'});
  }

  @override
  Future<void> markTankRefilled() async {
    await _sendCommand({'cmd': 'refill'});
  }

  @override
  Future<String> testConnection() async {
    if (!isConnected) {
      return 'Bluetooth cihazı bağlı değil.';
    }
    return 'Bluetooth bağlı — ${connectedDeviceName ?? "Akilli-Cicek"} (${connectedDeviceId ?? ""})';
  }

  Future<void> dispose() async {
    await disconnect();
    await _snapshotCtrl.close();
  }
}

