import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/default_profiles.dart';
import '../models/plant_models.dart';
import 'plant_repository.dart';

class FirebaseRtdbRepository implements PlantRepository {
  FirebaseRtdbRepository({
    required this.connectionConfig,
    http.Client? client,
  }) : _client = client ?? http.Client();

  final FirebaseConnectionConfig connectionConfig;
  final http.Client _client;

  Uri _buildUri(String subpath) {
    var base = connectionConfig.databaseUrl.trim();
    if (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.isEmpty) {
      throw const FormatException(
        'Firebase Realtime Database URL adresi boş olamaz.',
      );
    }
    final cleanDevice = connectionConfig.deviceId.trim().isEmpty
        ? 'akilli-cicek-01'
        : connectionConfig.deviceId.trim();
    final cleanSub = subpath.isEmpty ? '' : '/$subpath';
    final path = '$base/devices/$cleanDevice$cleanSub.json';
    final uri = Uri.parse(path);
    final token = connectionConfig.authToken.trim();
    if (token.isNotEmpty) {
      return uri.replace(queryParameters: {'auth': token});
    }
    return uri;
  }

  @override
  Future<DeviceSnapshot> fetchSnapshot({
    bool includeHistory = true,
    DeviceSnapshot? previous,
  }) async {
    if (!includeHistory && previous != null) {
      final results = await Future.wait([
        _client.get(_buildUri('telemetry')).timeout(const Duration(seconds: 5)),
        _client.get(_buildUri('config')).timeout(const Duration(seconds: 5)),
      ]);
      final telRes = results[0];
      final cfgRes = results[1];
      _ensureSuccess(telRes);
      _ensureSuccess(cfgRes);

      final rawTelemetry = jsonDecode(telRes.body);
      final rawConfig = jsonDecode(cfgRes.body);

      final config = rawConfig is Map<String, dynamic>
          ? DeviceConfig.fromJson(
              rawConfig,
              fallbackCustomProfile: kDefaultCustomProfile,
            )
          : previous.config;

      final reading = rawTelemetry is Map<String, dynamic>
          ? SensorReading.fromJson(
              rawTelemetry,
              dryAdc: config.dryAdc,
              wetAdc: config.wetAdc,
            )
          : previous.reading;

      final isOnline = DateTime.now().difference(reading.lastSeen).inMinutes < 5;

      return DeviceSnapshot(
        reading: reading,
        config: config,
        history: previous.history,
        wateringLogs: previous.wateringLogs,
        isOnline: isOnline,
      );
    }

    final uri = _buildUri('');
    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    _ensureSuccess(response);

    final decoded = jsonDecode(response.body);
    if (decoded == null || decoded is! Map<String, dynamic>) {
      throw StateError(
        'Firebase üzerinde "${connectionConfig.deviceId}" cihazı için veri bulunamadı.',
      );
    }
    return parseDevicePayload(decoded);
  }

  /// Parses `/devices/{deviceId}` payload from Firebase RTDB.
  static DeviceSnapshot parseDevicePayload(Map<String, dynamic> root) {
    final rawConfig = root['config'];
    final config = rawConfig is Map<String, dynamic>
        ? DeviceConfig.fromJson(
            rawConfig,
            fallbackCustomProfile: kDefaultCustomProfile,
          )
        : const DeviceConfig(
            activeProfileId: 'menekse',
            customProfile: kDefaultCustomProfile,
            vacationMode: false,
            tankCapacityMl: 2000,
            pumpFlowMlPerSec: 18,
            dryAdc: 3500,
            wetAdc: 3000,
            doseRatePctPerSec: 1.8,
          );

    final rawTelemetry = root['telemetry'];
    final reading = rawTelemetry is Map<String, dynamic>
        ? SensorReading.fromJson(
            rawTelemetry,
            dryAdc: config.dryAdc,
            wetAdc: config.wetAdc,
          )
        : SensorReading(
            soilMoisturePct: 0,
            soilRaw: 0,
            temperatureC: 0,
            airHumidityPct: 0,
            tankLevelPct: 0,
            pumpOn: false,
            inCooldown: false,
            cooldownRemainingSec: 0,
            pumpElapsedSec: 0,
            lastSeen: DateTime.fromMillisecondsSinceEpoch(0),
          );

    final history = _parseListOrMap<HistoryPoint>(
      root['history'],
      (item, _) => HistoryPoint.fromJson(item),
    )..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final logs = _parseListOrMap<WateringLogEntry>(
      root['wateringLogs'],
      (item, key) => WateringLogEntry.fromJson(item, id: key),
    )..sort((a, b) => b.timestamp.compareTo(a.timestamp));

    // Slide 8: heartbeat check — offline if no signal in last 5 minutes.
    final isOnline = DateTime.now().difference(reading.lastSeen).inMinutes < 5;

    return DeviceSnapshot(
      reading: reading,
      config: config,
      history: history,
      wateringLogs: logs,
      isOnline: isOnline,
    );
  }

  static List<T> _parseListOrMap<T>(
    dynamic raw,
    T Function(Map<String, dynamic> item, String? key) builder,
  ) {
    final result = <T>[];
    if (raw is Map<String, dynamic>) {
      raw.forEach((key, value) {
        if (value is Map<String, dynamic>) {
          result.add(builder(value, key));
        }
      });
    } else if (raw is List) {
      for (int i = 0; i < raw.length; i++) {
        final item = raw[i];
        if (item is Map<String, dynamic>) {
          result.add(builder(item, i.toString()));
        }
      }
    }
    return result;
  }

  @override
  Future<void> updateConfig(DeviceConfig config) async {
    final activeProfile =
        resolveProfileById(config.activeProfileId, config.customProfile);
    final uri = _buildUri('config');
    final response = await _client
        .patch(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(config.toJson(activeProfile: activeProfile)),
        )
        .timeout(const Duration(seconds: 8));
    _ensureSuccess(response);
  }

  @override
  Future<void> triggerManualWatering({required int durationSec}) async {
    final uri = _buildUri('commands/manualWater');
    final response = await _client
        .put(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'active': true,
            'durationSec': durationSec,
            'requestedAtMs': DateTime.now().millisecondsSinceEpoch,
          }),
        )
        .timeout(const Duration(seconds: 8));
    _ensureSuccess(response);
  }

  @override
  Future<void> stopWatering() async {
    final uri = _buildUri('commands/manualWater');
    final response = await _client
        .put(
          uri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'active': false,
            'durationSec': 0,
            'requestedAtMs': DateTime.now().millisecondsSinceEpoch,
          }),
        )
        .timeout(const Duration(seconds: 8));
    _ensureSuccess(response);
  }

  @override
  Future<void> markTankRefilled() async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final telemetryUri = _buildUri('telemetry');
    final telemetryRes = await _client
        .patch(
          telemetryUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'tankLevelPct': 100.0}),
        )
        .timeout(const Duration(seconds: 8));
    _ensureSuccess(telemetryRes);

    final cmdUri = _buildUri('commands/tankRefill');
    final cmdRes = await _client
        .put(
          cmdUri,
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refilledAtMs': nowMs}),
        )
        .timeout(const Duration(seconds: 8));
    _ensureSuccess(cmdRes);
  }

  @override
  Future<String> testConnection() async {
    final uri = _buildUri('');
    final response = await _client.get(uri).timeout(const Duration(seconds: 8));
    _ensureSuccess(response);
    final decoded = jsonDecode(response.body);
    if (decoded == null) {
      return 'Bağlantı kuruldu, ESP32 cihazından veri bekleniyor.';
    }
    return 'Bağlantı başarılı — "${connectionConfig.deviceId}" cihaz verisi okundu.';
  }

  void _ensureSuccess(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return;
    }
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw StateError(
        'Firebase erişim izni reddedildi (${response.statusCode}). Auth Token veya kuralları kontrol edin.',
      );
    }
    if (response.statusCode == 404) {
      throw StateError(
        'Firebase yolu bulunamadı (404). Database URL adresini kontrol edin.',
      );
    }
    throw StateError(
      'Firebase sunucu hatası (${response.statusCode}): ${response.body}',
    );
  }
}

