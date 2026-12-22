import '../models/plant_models.dart';

abstract class PlantRepository {
  Future<DeviceSnapshot> fetchSnapshot({
    bool includeHistory = true,
    DeviceSnapshot? previous,
  });

  Future<void> updateConfig(DeviceConfig config);

  Future<void> triggerManualWatering({required int durationSec});

  Future<void> stopWatering();

  Future<void> markTankRefilled();

  Future<String> testConnection();
}
