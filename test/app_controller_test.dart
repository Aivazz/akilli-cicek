import 'package:akilli_cicek/data/default_profiles.dart';
import 'package:akilli_cicek/main.dart';
import 'package:akilli_cicek/models/plant_models.dart';
import 'package:akilli_cicek/services/ble_plant_repository.dart';
import 'package:akilli_cicek/services/firebase_rtdb_repository.dart';
import 'package:akilli_cicek/services/plant_repository.dart';
import 'package:akilli_cicek/state/app_controller.dart';
import 'package:akilli_cicek/widgets/ios_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakePlantRepository implements PlantRepository {
  _FakePlantRepository({
    SensorReading? initialReading,
    DeviceConfig? initialConfig,
  })  : reading = initialReading ??
            SensorReading(
              soilMoisturePct: 48,
              soilRaw: 3060,
              temperatureC: 23.4,
              airHumidityPct: 46,
              tankLevelPct: 76,
              pumpOn: false,
              inCooldown: false,
              cooldownRemainingSec: 0,
              pumpElapsedSec: 0,
              lastSeen: DateTime.now(),
            ),
        config = initialConfig ??
            const DeviceConfig(
              activeProfileId: 'menekse',
              customProfile: kDefaultCustomProfile,
              vacationMode: false,
              tankCapacityMl: 2000,
              pumpFlowMlPerSec: 18,
              dryAdc: 3500,
              wetAdc: 3000,
              doseRatePctPerSec: 1.8,
            ) {
    final now = DateTime.now();
    history = [
      HistoryPoint(
        timestamp: now.subtract(const Duration(hours: 2)),
        soilMoisturePct: 44,
        temperatureC: 23.0,
        tankLevelPct: 80,
      ),
      HistoryPoint(
        timestamp: now.subtract(const Duration(hours: 1)),
        soilMoisturePct: 50,
        temperatureC: 23.5,
        tankLevelPct: 76,
        watered: true,
      ),
    ];
    wateringLogs = [
      WateringLogEntry(
        id: 'w_init',
        timestamp: now.subtract(const Duration(hours: 1)),
        durationSec: 8,
        moistureBeforePct: 38,
        moistureAfterPct: 52,
        trigger: WateringTrigger.auto,
      ),
    ];
  }

  SensorReading reading;
  DeviceConfig config;
  late List<HistoryPoint> history;
  late List<WateringLogEntry> wateringLogs;
  int stopCalls = 0;

  @override
  Future<DeviceSnapshot> fetchSnapshot({
    bool includeHistory = true,
    DeviceSnapshot? previous,
  }) async {
    return DeviceSnapshot(
      reading: reading,
      config: config,
      history: List.unmodifiable(history),
      wateringLogs: List.unmodifiable(wateringLogs),
      isOnline: true,
    );
  }

  @override
  Future<void> updateConfig(DeviceConfig nextConfig) async {
    config = nextConfig;
  }

  @override
  Future<void> triggerManualWatering({required int durationSec}) async {
    reading = reading.copyWith(
      pumpOn: true,
      pumpElapsedSec: 1,
      lastSeen: DateTime.now(),
    );
  }

  @override
  Future<void> stopWatering() async {
    stopCalls++;
    reading = reading.copyWith(
      pumpOn: false,
      pumpElapsedSec: 0,
      lastSeen: DateTime.now(),
    );
  }

  @override
  Future<void> markTankRefilled() async {
    reading = reading.copyWith(
      tankLevelPct: 100.0,
      inCooldown: false,
      cooldownRemainingSec: 0,
      lastSeen: DateTime.now(),
    );
  }

  @override
  Future<String> testConnection() async => 'Bağlantı başarılı (test).';
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('WateringConditions (4-gate check)', () {
    const profile = PlantProfile(
      id: 'menekse',
      name: 'Menekşe',
      subtitle: 'Test',
      moistureThresholdPct: 40,
      targetMoisturePct: 55,
      minIntervalHours: 24,
      maxPumpSec: 20,
    );
    const config = DeviceConfig(
      activeProfileId: 'menekse',
      customProfile: kDefaultCustomProfile,
      vacationMode: false,
      tankCapacityMl: 2000,
      pumpFlowMlPerSec: 18,
      dryAdc: 3500,
      wetAdc: 3000,
      doseRatePctPerSec: 1.8,
    );

    test('all gates pass when soil dry, daytime, warm, tank has water', () {
      final reading = SensorReading(
        soilMoisturePct: 30,
        soilRaw: 3300,
        temperatureC: 23,
        airHumidityPct: 50,
        tankLevelPct: 60,
        pumpOn: false,
        inCooldown: false,
        cooldownRemainingSec: 0,
        pumpElapsedSec: 0,
        lastSeen: DateTime(2026, 5, 10, 10, 0),
      );

      final res = WateringConditions.evaluate(
        reading: reading,
        profile: profile,
        config: config,
        now: DateTime(2026, 5, 10, 10, 0),
      );
      expect(res.soilDry, isTrue);
      expect(res.timeSuitable, isTrue);
      expect(res.weatherSuitable, isTrue);
      expect(res.tankHasWater, isTrue);
      expect(res.allReadyForAutoWatering, isTrue);
    });

    test('blocks watering on cold temperature, empty tank, and night time', () {
      final reading = SensorReading(
        soilMoisturePct: 25,
        soilRaw: 3400,
        temperatureC: 6.5,
        airHumidityPct: 70,
        tankLevelPct: 3.0,
        pumpOn: false,
        inCooldown: false,
        cooldownRemainingSec: 0,
        pumpElapsedSec: 0,
        lastSeen: DateTime(2026, 5, 10, 23, 30),
      );

      final res = WateringConditions.evaluate(
        reading: reading,
        profile: profile,
        config: config,
        now: DateTime(2026, 5, 10, 23, 30),
      );
      expect(res.soilDry, isTrue);
      expect(res.timeSuitable, isFalse);
      expect(res.weatherSuitable, isFalse);
      expect(res.tankHasWater, isFalse);
      expect(res.allReadyForAutoWatering, isFalse);
    });

    test('minIntervalHours == 0 disables night & cooldown wait (instant mode)',
        () {
      final instantProfile = profile.copyWith(minIntervalHours: 0);
      final reading = SensorReading(
        soilMoisturePct: 25,
        soilRaw: 3400,
        temperatureC: 23,
        airHumidityPct: 50,
        tankLevelPct: 75,
        pumpOn: false,
        inCooldown: false,
        cooldownRemainingSec: 0,
        pumpElapsedSec: 0,
        lastSeen: DateTime(2026, 5, 10, 23, 30),
      );

      final res = WateringConditions.evaluate(
        reading: reading,
        profile: instantProfile,
        config: config,
        now: DateTime(2026, 5, 10, 23, 30),
        lastWateringTime: DateTime(2026, 5, 10, 23, 29),
      );
      expect(res.timeSuitable, isTrue);
      expect(res.allReadyForAutoWatering, isTrue);
    });
  });

  group('AppController & Water estimation', () {
    test('calculates remaining water days and handles pump start/stop',
        () async {
      final repo = _FakePlantRepository();
      final controller = AppController(
        repository: repo,
        enableAutoPolling: false,
      );
      await controller.initialize();
      expect(controller.remainingWaterMl, greaterThan(0));
      expect(controller.estimatedDaysRemaining, greaterThan(0));
      expect(controller.isPumpRunning, isFalse);

      await controller.triggerManualWatering(durationSec: 5);
      expect(controller.isPumpRunning, isTrue);
      expect(controller.statusHeadline, contains('Pompa çalışıyor'));

      await controller.stopWatering();
      expect(repo.stopCalls, equals(1));
      expect(controller.isPumpRunning, isFalse);

      controller.dispose();
    });

    test('markTankRefilled resets tank level to 100%', () async {
      final repo = _FakePlantRepository(
        initialReading: SensorReading(
          soilMoisturePct: 35,
          soilRaw: 3350,
          temperatureC: 23,
          airHumidityPct: 48,
          tankLevelPct: 3.0,
          pumpOn: false,
          inCooldown: true,
          cooldownRemainingSec: 90,
          pumpElapsedSec: 0,
          lastSeen: DateTime.now(),
        ),
      );
      final controller = AppController(
        repository: repo,
        enableAutoPolling: false,
      );
      await controller.initialize();
      expect(controller.reading.tankLevelPct, equals(3.0));

      await controller.markTankRefilled();
      expect(controller.reading.tankLevelPct, equals(100.0));
      expect(controller.reading.inCooldown, isFalse);
      controller.dispose();
    });
  });

  group('FirebaseRtdbRepository JSON parsing', () {
    test('parses ESP32 payload and computes moisture from soilRaw fallback',
        () {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final payload = {
        'telemetry': {
          'soilRaw': 3500,
          'temperatureC': 24.5,
          'airHumidityPct': 48.0,
          'tankLevelPct': 62.0,
          'pumpOn': false,
          'inCooldown': false,
          'cooldownRemainingSec': 0,
          'pumpElapsedSec': 0,
          'lastSeenMs': nowMs,
        },
        'config': {
          'activeProfileId': 'domates',
          'vacationMode': true,
          'tankCapacityMl': 2500,
          'pumpFlowMlPerSec': 20,
          'dryAdc': 3500,
          'wetAdc': 3000,
          'doseRatePctPerSec': 1.6,
        },
        'wateringLogs': {
          'w1': {
            'timestampMs': nowMs - 3600000,
            'durationSec': 10,
            'moistureBeforePct': 50,
            'moistureAfterPct': 68,
            'trigger': 'auto',
          },
        },
      };

      final snap = FirebaseRtdbRepository.parseDevicePayload(payload);
      expect(snap.isOnline, isTrue);
      expect(snap.config.activeProfileId, equals('domates'));
      expect(snap.config.vacationMode, isTrue);
      expect(snap.reading.soilRaw, equals(3500));
      expect(snap.reading.soilMoisturePct, equals(0.0));
      expect(adcToMoisturePercent(3000, dryAdc: 3500, wetAdc: 3000), equals(100.0));
      expect(adcToMoisturePercent(3250, dryAdc: 3500, wetAdc: 3000), equals(50.0));
      expect(adcToMoisturePercent(2500, dryAdc: 4095, wetAdc: 4095), equals(100.0));
      expect(snap.wateringLogs.length, equals(1));
      expect(snap.wateringLogs.first.durationSec, equals(10));
    });
  });

  group('BlePlantRepository JSON parsing', () {
    test('parses compact ESP32 BLE telemetry payload accurately', () {
      final bleRepo = BlePlantRepository();
      const compactJson =
          '{"r":3320,"m":19.5,"t":23.6,"h":35,"tk":84.2,"p":1,"cd":0,"cr":0,"pe":6,"th":40,"tg":55,"mi":24,"mp":20,"v":0,"tc":2000,"pf":18,"da":3500,"wa":3000,"dr":1.80,"pid":"menekse"}';
      final snap = bleRepo.parseBleTelemetryPayload(compactJson);
      expect(snap.isOnline, isTrue);
      expect(snap.reading.soilRaw, equals(3320));
      expect(snap.reading.soilMoisturePct, closeTo(19.5, 0.01));
      expect(snap.reading.temperatureC, closeTo(23.6, 0.01));
      expect(snap.reading.airHumidityPct, closeTo(35.0, 0.01));
      expect(snap.reading.tankLevelPct, closeTo(84.2, 0.01));
      expect(snap.reading.pumpOn, isTrue);
      expect(snap.reading.pumpElapsedSec, equals(6));
      expect(snap.config.activeProfileId, equals('menekse'));
      expect(snap.config.tankCapacityMl, equals(2000));
    });
  });

  group('Widget tests for AkilliCicekApp', () {
    testWidgets(
        'renders dashboard, removes Demo mode from Settings, navigates cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePlantRepository();
      final controller = AppController(
        repository: repo,
        enableAutoPolling: false,
      );
      await tester.pumpWidget(AkilliCicekApp(controller: controller));
      await tester.pumpAndSettle();

      expect(find.text('Akıllı Çiçek'), findsOneWidget);
      expect(find.text('Toprak nemi'), findsOneWidget);
      expect(find.text('Su deposu'), findsOneWidget);
      expect(find.text('Demo'), findsNothing);

      await tester.tap(find.text('Toprak'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Toprak:'), findsOneWidget);

      await tester.tap(find.text('Profiller'));
      await tester.pumpAndSettle();
      expect(find.text('Bitki profilleri'), findsOneWidget);

      await tester.tap(find.text('Geçmiş'));
      await tester.pumpAndSettle();
      expect(find.text('Geçmiş ve grafikler'), findsOneWidget);

      await tester.tap(find.text('Ayarlar'));
      await tester.pumpAndSettle();
      expect(find.text('Ayarlar ve uyarılar'), findsOneWidget);
      expect(find.text('Firebase (Wi-Fi)'), findsOneWidget);
      expect(find.text('Bluetooth (BLE)'), findsOneWidget);
      expect(find.text('Demo modu'), findsNothing);

      await tester.tap(find.text('Bluetooth (BLE)'));
      await tester.pumpAndSettle();
      expect(find.text('Bluetooth bağlantısı (ESP32 BLE)'), findsOneWidget);
      expect(find.text('Bluetooth Cihazlarını Tara'), findsOneWidget);

      controller.dispose();
    });

    testWidgets(
        'shows Pompa çalışıyor banner & red stop button when active and stops on tap',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePlantRepository(
        initialReading: SensorReading(
          soilMoisturePct: 32,
          soilRaw: 3320,
          temperatureC: 23.0,
          airHumidityPct: 45,
          tankLevelPct: 80,
          pumpOn: true,
          inCooldown: false,
          cooldownRemainingSec: 0,
          pumpElapsedSec: 4,
          lastSeen: DateTime.now(),
        ),
      );
      final controller = AppController(
        repository: repo,
        enableAutoPolling: false,
      );
      await tester.pumpWidget(AkilliCicekApp(controller: controller));
      // Use bounded pumps because _PulsingDot & LiquidWaveBar repeat animations
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Pompa çalışıyor'), findsAtLeastNWidgets(1));
      expect(find.text('Durdur'), findsOneWidget);

      await tester.tap(find.text('Durdur'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      expect(repo.stopCalls, equals(1));
      expect(controller.isPumpRunning, isFalse);

      controller.dispose();
    });

    testWidgets('hides FloatingNavIsland when keyboard opens on phone size',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePlantRepository();
      final controller = AppController(
        repository: repo,
        enableAutoPolling: false,
      );
      await tester.pumpWidget(AkilliCicekApp(controller: controller));
      await tester.pumpAndSettle();

      final islandFinder = find.byType(FloatingNavIsland);
      expect(islandFinder, findsOneWidget);
      final initialRect = tester.getRect(islandFinder);

      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();

      final opacityWidget = tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: islandFinder,
          matching: find.byType(AnimatedOpacity),
        ).first,
      );
      expect(opacityWidget.opacity, equals(0.0));

      final ignoreWidget = tester.widget<IgnorePointer>(
        find.ancestor(
          of: islandFinder,
          matching: find.byType(IgnorePointer),
        ).first,
      );
      expect(ignoreWidget.ignoring, isTrue);

      final afterRect = tester.getRect(islandFinder);
      expect(afterRect.top, greaterThanOrEqualTo(initialRect.top));

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      controller.dispose();
    });

    testWidgets('preserves Settings input text across tab switches',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePlantRepository();
      final controller = AppController(
        repository: repo,
        enableAutoPolling: false,
      );
      await tester.pumpWidget(AkilliCicekApp(controller: controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ayarlar'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Gelişmiş sunucu ayarları'));
      await tester.pumpAndSettle();

      const customUrl = 'https://test-akilli-cicek.firebaseio.com';
      await tester.enterText(find.byType(TextField).first, customUrl);
      await tester.pump();

      await tester.tap(find.text('Durum'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ayarlar'));
      await tester.pumpAndSettle();

      expect(find.text(customUrl), findsOneWidget);

      controller.dispose();
    });

    testWidgets(
        'shows dose chips, 1-tap calibration, empty-tank refill CTA, and instant toggle',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakePlantRepository(
        initialReading: SensorReading(
          soilMoisturePct: 30,
          soilRaw: 3350,
          temperatureC: 23.0,
          airHumidityPct: 45,
          tankLevelPct: 3.0,
          pumpOn: false,
          inCooldown: false,
          cooldownRemainingSec: 0,
          pumpElapsedSec: 0,
          lastSeen: DateTime.now(),
        ),
      );
      final controller = AppController(
        repository: repo,
        enableAutoPolling: false,
      );
      await tester.pumpWidget(AkilliCicekApp(controller: controller));
      await tester.pumpAndSettle();

      // Empty tank shows actionable refill CTA on dashboard (scroll past bottom nav island)
      await tester.scrollUntilVisible(
        find.text('Tatil modu'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Depo boş · Doldurdum (%100)'), findsOneWidget);
      await tester.tap(find.text('Depo boş · Doldurdum (%100)'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.reading.tankLevelPct, equals(100.0));

      // Now dose preset chips appear
      expect(find.text('3 sn'), findsOneWidget);
      expect(find.text('5 sn'), findsOneWidget);
      expect(find.text('10 sn'), findsOneWidget);

      // Profiles screen has 1-tap Test / Anlık mod switch
      await tester.tap(find.text('Profiller'));
      await tester.pumpAndSettle();
      expect(find.text('Test / Anlık mod'), findsOneWidget);
      await tester.tap(find.text('Test / Anlık mod'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(controller.isInstantTestMode, isTrue);

      // Settings screen has live ADC & 1-tap calibration buttons
      await tester.tap(find.text('Ayarlar'));
      await tester.pumpAndSettle();
      expect(find.text('Anlık sensör (ADC)'), findsOneWidget);
      expect(find.text('Şu an kuru'), findsOneWidget);
      expect(find.text('Şu an ıslak'), findsOneWidget);

      controller.dispose();
    });
  });
}
