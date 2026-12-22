enum LedStatus { green, yellow, red }

enum WateringTrigger { auto, manual, vacation }

enum ConnectionTransport { firebase, bluetooth }

enum AlertType {
  tankEmpty,
  tankLow,
  sensorFault,
  wateringTooLong,
  connectionLost,
  watered,
}

enum AlertSeverity { info, warning, critical }

enum HistoryPeriod { daily, weekly, monthly }

enum HistoryMetric { soilMoisture, temperature, tankLevel }

double adcToMoisturePercent(int rawAdc, {int dryAdc = 3500, int wetAdc = 3000}) {
  if (dryAdc <= wetAdc + 50) {
    dryAdc = 3500;
    wetAdc = 3000;
  }
  final pct = ((dryAdc - rawAdc) / (dryAdc - wetAdc)) * 100.0;
  return pct.clamp(0.0, 100.0);
}

int moisturePercentToAdc(double pct, {int dryAdc = 3500, int wetAdc = 3000}) {
  if (dryAdc <= wetAdc + 50) {
    dryAdc = 3500;
    wetAdc = 3000;
  }
  final clamped = pct.clamp(0.0, 100.0);
  return (dryAdc - (clamped / 100.0) * (dryAdc - wetAdc))
      .round()
      .clamp(0, 4095);
}

class SensorReading {
  const SensorReading({
    required this.soilMoisturePct,
    required this.soilRaw,
    required this.temperatureC,
    required this.airHumidityPct,
    required this.tankLevelPct,
    required this.pumpOn,
    required this.inCooldown,
    required this.cooldownRemainingSec,
    required this.pumpElapsedSec,
    required this.lastSeen,
  });

  final double soilMoisturePct;
  final int soilRaw;
  final double temperatureC;
  final double airHumidityPct;
  final double tankLevelPct;
  final bool pumpOn;
  final bool inCooldown;
  final int cooldownRemainingSec;
  final int pumpElapsedSec;
  final DateTime lastSeen;

  bool get isSensorFault => soilRaw <= 20;

  SensorReading copyWith({
    double? soilMoisturePct,
    int? soilRaw,
    double? temperatureC,
    double? airHumidityPct,
    double? tankLevelPct,
    bool? pumpOn,
    bool? inCooldown,
    int? cooldownRemainingSec,
    int? pumpElapsedSec,
    DateTime? lastSeen,
  }) {
    return SensorReading(
      soilMoisturePct: soilMoisturePct ?? this.soilMoisturePct,
      soilRaw: soilRaw ?? this.soilRaw,
      temperatureC: temperatureC ?? this.temperatureC,
      airHumidityPct: airHumidityPct ?? this.airHumidityPct,
      tankLevelPct: tankLevelPct ?? this.tankLevelPct,
      pumpOn: pumpOn ?? this.pumpOn,
      inCooldown: inCooldown ?? this.inCooldown,
      cooldownRemainingSec: cooldownRemainingSec ?? this.cooldownRemainingSec,
      pumpElapsedSec: pumpElapsedSec ?? this.pumpElapsedSec,
      lastSeen: lastSeen ?? this.lastSeen,
    );
  }

  factory SensorReading.fromJson(
    Map<String, dynamic> json, {
    int dryAdc = 3500,
    int wetAdc = 3000,
  }) {
    final raw = (json['soilRaw'] as num?)?.toInt() ?? 2650;
    final explicitPct = (json['soilMoisturePct'] as num?)?.toDouble();
    final moisturePct =
        explicitPct ?? adcToMoisturePercent(raw, dryAdc: dryAdc, wetAdc: wetAdc);

    final lastSeenMs = (json['lastSeenMs'] as num?)?.toInt();
    final lastSeenIso = json['lastSeen'] as String?;
    final lastSeen = lastSeenMs != null
        ? DateTime.fromMillisecondsSinceEpoch(lastSeenMs)
        : (lastSeenIso != null
            ? (DateTime.tryParse(lastSeenIso) ?? DateTime.now())
            : DateTime.now());

    return SensorReading(
      soilMoisturePct: moisturePct.clamp(0.0, 100.0),
      soilRaw: raw.clamp(0, 4095),
      temperatureC: (json['temperatureC'] as num?)?.toDouble() ?? 23.5,
      airHumidityPct: (json['airHumidityPct'] as num?)?.toDouble() ?? 52.0,
      tankLevelPct: ((json['tankLevelPct'] as num?)?.toDouble() ?? 75.0)
          .clamp(0.0, 100.0),
      pumpOn: (json['pumpOn'] as bool?) ?? false,
      inCooldown: (json['inCooldown'] as bool?) ?? false,
      cooldownRemainingSec:
          (json['cooldownRemainingSec'] as num?)?.toInt() ?? 0,
      pumpElapsedSec: (json['pumpElapsedSec'] as num?)?.toInt() ?? 0,
      lastSeen: lastSeen,
    );
  }

  Map<String, dynamic> toJson() => {
        'soilMoisturePct': double.parse(soilMoisturePct.toStringAsFixed(1)),
        'soilRaw': soilRaw,
        'temperatureC': double.parse(temperatureC.toStringAsFixed(1)),
        'airHumidityPct': double.parse(airHumidityPct.toStringAsFixed(1)),
        'tankLevelPct': double.parse(tankLevelPct.toStringAsFixed(1)),
        'pumpOn': pumpOn,
        'inCooldown': inCooldown,
        'cooldownRemainingSec': cooldownRemainingSec,
        'pumpElapsedSec': pumpElapsedSec,
        'lastSeenMs': lastSeen.millisecondsSinceEpoch,
      };
}

class PlantProfile {
  const PlantProfile({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.moistureThresholdPct,
    required this.targetMoisturePct,
    required this.minIntervalHours,
    required this.maxPumpSec,
    this.isCustom = false,
  });

  final String id;
  final String name;
  final String subtitle;
  final int moistureThresholdPct;
  final int targetMoisturePct;
  final int minIntervalHours;
  final int maxPumpSec;
  final bool isCustom;

  PlantProfile copyWith({
    String? id,
    String? name,
    String? subtitle,
    int? moistureThresholdPct,
    int? targetMoisturePct,
    int? minIntervalHours,
    int? maxPumpSec,
    bool? isCustom,
  }) {
    return PlantProfile(
      id: id ?? this.id,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      moistureThresholdPct: moistureThresholdPct ?? this.moistureThresholdPct,
      targetMoisturePct: targetMoisturePct ?? this.targetMoisturePct,
      minIntervalHours: minIntervalHours ?? this.minIntervalHours,
      maxPumpSec: maxPumpSec ?? this.maxPumpSec,
      isCustom: isCustom ?? this.isCustom,
    );
  }

  factory PlantProfile.fromJson(Map<String, dynamic> json) {
    return PlantProfile(
      id: (json['id'] as String?) ?? 'custom',
      name: (json['name'] as String?) ?? 'Özel profil',
      subtitle: (json['subtitle'] as String?) ?? 'Kullanıcı tanımlı ayarlar',
      moistureThresholdPct:
          (json['moistureThresholdPct'] as num?)?.toInt() ?? 45,
      targetMoisturePct: (json['targetMoisturePct'] as num?)?.toInt() ?? 60,
      minIntervalHours: (json['minIntervalHours'] as num?)?.toInt() ?? 18,
      maxPumpSec: (json['maxPumpSec'] as num?)?.toInt() ?? 20,
      isCustom: (json['isCustom'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'subtitle': subtitle,
        'moistureThresholdPct': moistureThresholdPct,
        'targetMoisturePct': targetMoisturePct,
        'minIntervalHours': minIntervalHours,
        'maxPumpSec': maxPumpSec,
        'isCustom': isCustom,
      };
}

class WateringLogEntry {
  const WateringLogEntry({
    required this.id,
    required this.timestamp,
    required this.durationSec,
    required this.moistureBeforePct,
    required this.moistureAfterPct,
    required this.trigger,
  });

  final String id;
  final DateTime timestamp;
  final int durationSec;
  final double moistureBeforePct;
  final double moistureAfterPct;
  final WateringTrigger trigger;

  factory WateringLogEntry.fromJson(Map<String, dynamic> json, {String? id}) {
    final tsMs = (json['timestampMs'] as num?)?.toInt();
    final tsIso = json['timestamp'] as String?;
    final timestamp = tsMs != null
        ? DateTime.fromMillisecondsSinceEpoch(tsMs)
        : (tsIso != null
            ? (DateTime.tryParse(tsIso) ?? DateTime.now())
            : DateTime.now());

    final triggerStr = (json['trigger'] as String?) ?? 'auto';
    final trigger = WateringTrigger.values.firstWhere(
      (t) => t.name == triggerStr,
      orElse: () => WateringTrigger.auto,
    );

    return WateringLogEntry(
      id: id ?? (json['id'] as String?) ?? timestamp.millisecondsSinceEpoch.toString(),
      timestamp: timestamp,
      durationSec: (json['durationSec'] as num?)?.toInt() ?? 8,
      moistureBeforePct:
          (json['moistureBeforePct'] as num?)?.toDouble() ?? 38.0,
      moistureAfterPct: (json['moistureAfterPct'] as num?)?.toDouble() ?? 55.0,
      trigger: trigger,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestampMs': timestamp.millisecondsSinceEpoch,
        'durationSec': durationSec,
        'moistureBeforePct': double.parse(moistureBeforePct.toStringAsFixed(1)),
        'moistureAfterPct': double.parse(moistureAfterPct.toStringAsFixed(1)),
        'trigger': trigger.name,
      };
}

class HistoryPoint {
  const HistoryPoint({
    required this.timestamp,
    required this.soilMoisturePct,
    required this.temperatureC,
    required this.tankLevelPct,
    this.watered = false,
  });

  final DateTime timestamp;
  final double soilMoisturePct;
  final double temperatureC;
  final double tankLevelPct;
  final bool watered;

  factory HistoryPoint.fromJson(Map<String, dynamic> json) {
    final tsMs = (json['timestampMs'] as num?)?.toInt();
    final tsIso = json['timestamp'] as String?;
    final timestamp = tsMs != null
        ? DateTime.fromMillisecondsSinceEpoch(tsMs)
        : (tsIso != null
            ? (DateTime.tryParse(tsIso) ?? DateTime.now())
            : DateTime.now());

    return HistoryPoint(
      timestamp: timestamp,
      soilMoisturePct:
          ((json['soilMoisturePct'] as num?)?.toDouble() ?? 48.0).clamp(0, 100),
      temperatureC: (json['temperatureC'] as num?)?.toDouble() ?? 23.0,
      tankLevelPct:
          ((json['tankLevelPct'] as num?)?.toDouble() ?? 70.0).clamp(0, 100),
      watered: (json['watered'] as bool?) ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'timestampMs': timestamp.millisecondsSinceEpoch,
        'soilMoisturePct': double.parse(soilMoisturePct.toStringAsFixed(1)),
        'temperatureC': double.parse(temperatureC.toStringAsFixed(1)),
        'tankLevelPct': double.parse(tankLevelPct.toStringAsFixed(1)),
        'watered': watered,
      };
}

class AppAlert {
  const AppAlert({
    required this.id,
    required this.type,
    required this.severity,
    required this.title,
    required this.message,
    required this.timestamp,
    this.isRead = false,
  });

  final String id;
  final AlertType type;
  final AlertSeverity severity;
  final String title;
  final String message;
  final DateTime timestamp;
  final bool isRead;

  AppAlert copyWith({bool? isRead}) {
    return AppAlert(
      id: id,
      type: type,
      severity: severity,
      title: title,
      message: message,
      timestamp: timestamp,
      isRead: isRead ?? this.isRead,
    );
  }
}

class DeviceConfig {
  const DeviceConfig({
    required this.activeProfileId,
    required this.customProfile,
    required this.vacationMode,
    required this.tankCapacityMl,
    required this.pumpFlowMlPerSec,
    required this.dryAdc,
    required this.wetAdc,
    required this.doseRatePctPerSec,
  });

  final String activeProfileId;
  final PlantProfile customProfile;
  final bool vacationMode;
  final int tankCapacityMl;
  final int pumpFlowMlPerSec;
  final int dryAdc;
  final int wetAdc;
  final double doseRatePctPerSec;

  DeviceConfig copyWith({
    String? activeProfileId,
    PlantProfile? customProfile,
    bool? vacationMode,
    int? tankCapacityMl,
    int? pumpFlowMlPerSec,
    int? dryAdc,
    int? wetAdc,
    double? doseRatePctPerSec,
  }) {
    return DeviceConfig(
      activeProfileId: activeProfileId ?? this.activeProfileId,
      customProfile: customProfile ?? this.customProfile,
      vacationMode: vacationMode ?? this.vacationMode,
      tankCapacityMl: tankCapacityMl ?? this.tankCapacityMl,
      pumpFlowMlPerSec: pumpFlowMlPerSec ?? this.pumpFlowMlPerSec,
      dryAdc: dryAdc ?? this.dryAdc,
      wetAdc: wetAdc ?? this.wetAdc,
      doseRatePctPerSec: doseRatePctPerSec ?? this.doseRatePctPerSec,
    );
  }

  factory DeviceConfig.fromJson(
    Map<String, dynamic> json, {
    required PlantProfile fallbackCustomProfile,
  }) {
    final customJson = json['customProfile'];
    return DeviceConfig(
      activeProfileId: (json['activeProfileId'] as String?) ?? 'menekse',
      customProfile: customJson is Map<String, dynamic>
          ? PlantProfile.fromJson(customJson)
          : fallbackCustomProfile,
      vacationMode: (json['vacationMode'] as bool?) ?? false,
      tankCapacityMl: (json['tankCapacityMl'] as num?)?.toInt() ?? 2000,
      pumpFlowMlPerSec: (json['pumpFlowMlPerSec'] as num?)?.toInt() ?? 18,
      dryAdc: (json['dryAdc'] as num?)?.toInt() ?? 3500,
      wetAdc: (json['wetAdc'] as num?)?.toInt() ?? 3000,
      doseRatePctPerSec:
          (json['doseRatePctPerSec'] as num?)?.toDouble() ?? 1.8,
    );
  }

  Map<String, dynamic> toJson({PlantProfile? activeProfile}) => {
        'activeProfileId': activeProfileId,
        'customProfile': customProfile.toJson(),
        'vacationMode': vacationMode,
        'tankCapacityMl': tankCapacityMl,
        'pumpFlowMlPerSec': pumpFlowMlPerSec,
        'dryAdc': dryAdc,
        'wetAdc': wetAdc,
        'doseRatePctPerSec': double.parse(doseRatePctPerSec.toStringAsFixed(2)),
        if (activeProfile != null) ...{
          'moistureThresholdPct': activeProfile.moistureThresholdPct,
          'targetMoisturePct': activeProfile.targetMoisturePct,
          'minIntervalHours': activeProfile.minIntervalHours,
          'maxPumpSec': activeProfile.maxPumpSec,
        },
      };
}

const String kDefaultFirebaseDatabaseUrl =
    'https://akilli-cicek-9cb7a-default-rtdb.europe-west1.firebasedatabase.app';

class FirebaseConnectionConfig {
  const FirebaseConnectionConfig({
    required this.databaseUrl,
    required this.deviceId,
    required this.authToken,
    this.transport = ConnectionTransport.firebase,
    this.bluetoothDeviceId = '',
    this.bluetoothDeviceName = 'Akilli-Cicek',
  });

  final String databaseUrl;
  final String deviceId;
  final String authToken;
  final ConnectionTransport transport;
  final String bluetoothDeviceId;
  final String bluetoothDeviceName;

  factory FirebaseConnectionConfig.defaults() => const FirebaseConnectionConfig(
        databaseUrl: kDefaultFirebaseDatabaseUrl,
        deviceId: 'akilli-cicek-01',
        authToken: '',
        transport: ConnectionTransport.firebase,
        bluetoothDeviceId: '',
        bluetoothDeviceName: 'Akilli-Cicek',
      );

  FirebaseConnectionConfig copyWith({
    String? databaseUrl,
    String? deviceId,
    String? authToken,
    ConnectionTransport? transport,
    String? bluetoothDeviceId,
    String? bluetoothDeviceName,
  }) {
    return FirebaseConnectionConfig(
      databaseUrl: databaseUrl ?? this.databaseUrl,
      deviceId: deviceId ?? this.deviceId,
      authToken: authToken ?? this.authToken,
      transport: transport ?? this.transport,
      bluetoothDeviceId: bluetoothDeviceId ?? this.bluetoothDeviceId,
      bluetoothDeviceName: bluetoothDeviceName ?? this.bluetoothDeviceName,
    );
  }

  factory FirebaseConnectionConfig.fromJson(Map<String, dynamic> json) {
    final rawUrl = (json['databaseUrl'] as String?)?.trim() ?? '';
    final rawTransport = json['transport'] as String?;
    final parsedTransport = ConnectionTransport.values.firstWhere(
      (t) => t.name == rawTransport,
      orElse: () => ConnectionTransport.firebase,
    );
    return FirebaseConnectionConfig(
      databaseUrl: rawUrl.isEmpty ? kDefaultFirebaseDatabaseUrl : rawUrl,
      deviceId: (json['deviceId'] as String?) ?? 'akilli-cicek-01',
      authToken: (json['authToken'] as String?) ?? '',
      transport: parsedTransport,
      bluetoothDeviceId: (json['bluetoothDeviceId'] as String?) ?? '',
      bluetoothDeviceName:
          (json['bluetoothDeviceName'] as String?) ?? 'Akilli-Cicek',
    );
  }

  Map<String, dynamic> toJson() => {
        'databaseUrl': databaseUrl,
        'deviceId': deviceId,
        'authToken': authToken,
        'transport': transport.name,
        'bluetoothDeviceId': bluetoothDeviceId,
        'bluetoothDeviceName': bluetoothDeviceName,
      };
}

class DeviceSnapshot {
  const DeviceSnapshot({
    required this.reading,
    required this.config,
    required this.history,
    required this.wateringLogs,
    required this.isOnline,
  });

  final SensorReading reading;
  final DeviceConfig config;
  final List<HistoryPoint> history;
  final List<WateringLogEntry> wateringLogs;
  final bool isOnline;
}

class WateringConditions {
  const WateringConditions({
    required this.soilDry,
    required this.timeSuitable,
    required this.weatherSuitable,
    required this.tankHasWater,
    required this.effectiveThresholdPct,
    required this.soilReason,
    required this.timeReason,
    required this.weatherReason,
    required this.tankReason,
  });

  final bool soilDry;
  final bool timeSuitable;
  final bool weatherSuitable;
  final bool tankHasWater;
  final int effectiveThresholdPct;
  final String soilReason;
  final String timeReason;
  final String weatherReason;
  final String tankReason;

  bool get allReadyForAutoWatering =>
      soilDry && timeSuitable && weatherSuitable && tankHasWater;

  static WateringConditions evaluate({
    required SensorReading reading,
    required PlantProfile profile,
    required DeviceConfig config,
    required DateTime now,
    DateTime? lastWateringTime,
  }) {
    // Slide 5 & 6: In hot weather (>= 28°C), moisture threshold rises (+5%).
    // In vacation mode, watering is softer (threshold lowered slightly to water less often).
    int effectiveThreshold = profile.moistureThresholdPct;
    if (reading.temperatureC >= 28.0) {
      effectiveThreshold = (effectiveThreshold + 5).clamp(5, 95);
    }
    if (config.vacationMode) {
      effectiveThreshold = (effectiveThreshold - 5).clamp(5, 95);
    }

    final soilDry = reading.soilMoisturePct < effectiveThreshold;
    final soilReason = reading.isSensorFault
        ? 'Sensör arızası: ham değer (${reading.soilRaw}) sınır dışında'
        : soilDry
            ? 'Toprak nemi (%${reading.soilMoisturePct.round()}) eşik (%$effectiveThreshold) altında'
            : reading.temperatureC >= 28.0
                ? 'Sıcaklık yüksek: eşik %$effectiveThreshold, mevcut %${reading.soilMoisturePct.round()}'
                : 'Nem yeterli (%${reading.soilMoisturePct.round()} / eşik %$effectiveThreshold)';

    // Slide 6 & 11: Night lockout (22:00 - 06:00). Vacation mode restricts to morning (06:00 - 11:00).
    final hour = now.hour;
    final isNight = hour >= 22 || hour < 6;
    final isMorning = hour >= 6 && hour < 11;
    final hoursSinceLast = lastWateringTime != null
        ? now.difference(lastWateringTime).inMinutes / 60.0
        : 999.0;
    final instantMode = profile.minIntervalHours <= 0 && !config.vacationMode;
    final intervalOk = instantMode || hoursSinceLast >= profile.minIntervalHours;

    bool timeSuitable;
    String timeReason;
    if (instantMode) {
      timeSuitable = true;
      timeReason = 'Bekleme arası kapalı (anlık tepki)';
    } else if (isNight) {
      timeSuitable = false;
      timeReason = 'Gece saatlerinde (22:00–06:00) mantar riskine karşı sulama yapılmaz';
    } else if (config.vacationMode && !isMorning) {
      timeSuitable = false;
      timeReason = 'Tatil modunda yalnızca sabah penceresinde (06:00–11:00) sulanır';
    } else if (!intervalOk) {
      timeSuitable = false;
      final remainingH =
          (profile.minIntervalHours - hoursSinceLast).ceil().clamp(1, 72);
      timeReason =
          'En kısa sulama arası (${profile.minIntervalHours} sa) dolmadı (~$remainingH sa kaldı)';
    } else {
      timeSuitable = true;
      timeReason = config.vacationMode
          ? 'Sabah sulama penceresi aktif'
          : 'Gündüz penceresi ve ara süresi uygun';
    }

    // Slide 5 & 6: DHT22 temperature gate (block if <= 8°C or extreme heat > 42°C)
    final weatherSuitable =
        reading.temperatureC > 8.0 && reading.temperatureC <= 42.0;
    final weatherReason = reading.temperatureC <= 8.0
        ? 'Hava çok soğuk (${reading.temperatureC.toStringAsFixed(1)} °C): sulama engellendi'
        : reading.temperatureC >= 28.0
            ? 'Sıcak hava (${reading.temperatureC.toStringAsFixed(1)} °C): eşik +%5 yükseltildi'
            : 'Sıcaklık uygun (${reading.temperatureC.toStringAsFixed(1)} °C)';

    // Software-estimated water tank level gate (no physical water-level sensor)
    final tankHasWater = reading.tankLevelPct > 5.0;
    final tankReason = !tankHasWater
        ? 'Tahmini depo boş (%${reading.tankLevelPct.round()}): su ekleyip "Depoyu doldurdum" deyin'
        : reading.tankLevelPct <= 20.0
            ? 'Tahmini kalan su azaldı (%${reading.tankLevelPct.round()}), ekleme önerilir'
            : 'Tahmini kalan su %${reading.tankLevelPct.round()}';

    return WateringConditions(
      soilDry: soilDry && !reading.isSensorFault,
      timeSuitable: timeSuitable,
      weatherSuitable: weatherSuitable,
      tankHasWater: tankHasWater,
      effectiveThresholdPct: effectiveThreshold,
      soilReason: soilReason,
      timeReason: timeReason,
      weatherReason: weatherReason,
      tankReason: tankReason,
    );
  }
}

