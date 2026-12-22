import '../models/plant_models.dart';

const List<PlantProfile> kPresetPlantProfiles = [
  PlantProfile(
    id: 'kaktus',
    name: 'Kaktüs',
    subtitle: 'Az su isteyen, uzun aralıklı çöl bitkisi',
    moistureThresholdPct: 15,
    targetMoisturePct: 25,
    minIntervalHours: 72,
    maxPumpSec: 12,
  ),
  PlantProfile(
    id: 'menekse',
    name: 'Menekşe',
    subtitle: 'Dengeli nem seven iç mekan çiçeği',
    moistureThresholdPct: 40,
    targetMoisturePct: 55,
    minIntervalHours: 24,
    maxPumpSec: 20,
  ),
  PlantProfile(
    id: 'domates',
    name: 'Domates',
    subtitle: 'Düzenli su ve yüksek ışık isteyen fide',
    moistureThresholdPct: 55,
    targetMoisturePct: 70,
    minIntervalHours: 12,
    maxPumpSec: 25,
  ),
  PlantProfile(
    id: 'egrelti',
    name: 'Eğrelti otu',
    subtitle: 'Sürekli nemli toprak isteyen gölge bitkisi',
    moistureThresholdPct: 60,
    targetMoisturePct: 75,
    minIntervalHours: 12,
    maxPumpSec: 20,
  ),
];

const PlantProfile kDefaultCustomProfile = PlantProfile(
  id: 'custom',
  name: 'Özel profil',
  subtitle: 'Saksı ve toprak tipine göre kişisel ayarlar',
  moistureThresholdPct: 45,
  targetMoisturePct: 60,
  minIntervalHours: 18,
  maxPumpSec: 20,
  isCustom: true,
);

PlantProfile resolveProfileById(String id, PlantProfile customProfile) {
  if (id == 'custom') return customProfile;
  return kPresetPlantProfiles.firstWhere(
    (p) => p.id == id,
    orElse: () => kPresetPlantProfiles[1], // Menekşe
  );
}

const String kFirebaseSchemaExample = '''{
  "devices": {
    "akilli-cicek-01": {
      "telemetry": {
        "soilRaw": 2740,
        "soilMoisturePct": 48.5,
        "temperatureC": 23.4,
        "airHumidityPct": 51.0,
        "tankLevelPct": 76.0,
        "pumpOn": false,
        "inCooldown": false,
        "cooldownRemainingSec": 0,
        "pumpElapsedSec": 0,
        "lastSeenMs": 1765890000000
      },
      "config": {
        "activeProfileId": "menekse",
        "moistureThresholdPct": 40,
        "targetMoisturePct": 55,
        "minIntervalHours": 24,
        "maxPumpSec": 20,
        "vacationMode": false,
        "tankCapacityMl": 2000,
        "pumpFlowMlPerSec": 18,
        "dryAdc": 3500,
        "wetAdc": 3000,
        "doseRatePctPerSec": 1.8
      },
      "commands": {
        "manualWater": {
          "active": false,
          "durationSec": 8,
          "requestedAtMs": 0
        }
      }
    }
  }
}''';

