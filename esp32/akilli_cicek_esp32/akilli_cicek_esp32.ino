/*
  Akıllı Çiçek — ESP32 + DHT11 + FC-28/LM393 + 5V Relay + LCD 1602A + BLE
  Синхронизация с Flutter-приложением:
  1) По Wi-Fi / Firebase Realtime Database (HTTP Keep-Alive для низкой задержки)
  2) Напрямую по Bluetooth Low Energy (BLE, имя устройства: "Akilli-Cicek", ~50 мс отклик)

  Библиотеки:
  - Встроенные в ядро ESP32 (v4.x): WiFi, WiFiClientSecure, HTTPClient, Preferences, time, LiquidCrystal, BLE
  - Установить через Library Manager: "DHT sensor library" (Adafruit) + "Adafruit Unified Sensor"

  ВАЖНО ДЛЯ КОМПИЛЯЦИИ (Wi-Fi + BLE):
  - В Arduino IDE выберите: Tools -> Partition Scheme -> Huge APP (3MB No OTA/1MB SPIFFS)

  Пины (совпадают с вашей текущей сборкой):
  - GPIO34 -> AO датчика влажности почвы (LM393, питание платы LM393 от 3V3!)
  - GPIO23 -> IN 5V реле помпы
  - GPIO4  -> DATA датчика DHT11
  - LCD 1602A (LiquidCrystal): RS=19, E=18, D4=25, D5=26, D6=27, D7=14
*/

#include <WiFi.h>
#include <WiFiClientSecure.h>
#include <HTTPClient.h>
#include <Preferences.h>
#include <time.h>
#include <LiquidCrystal.h>
#include <BLE.h>
#include <DHT.h>
#include <driver/gpio.h>

// ================= НАСТРОЙКИ ПОЛЬЗОВАТЕЛЯ =================
const char* WIFI_SSID         = "YOUR_WIFI_SSID";
const char* WIFI_PASS         = "YOUR_WIFI_PASSWORD";
// Скопируйте URL из Firebase Console -> Realtime Database (без / в конце, но слеш в конце допустим)
const char* FIREBASE_DB_URL   = "https://akilli-cicek-9cb7a-default-rtdb.europe-west1.firebasedatabase.app";
const char* DEVICE_ID         = "akilli-cicek-01";
// Оставьте "" если в Firebase включён Test Mode, или вставьте Database Secret / Auth Token
const char* FIREBASE_AUTH     = "";

// Часовой пояс: UTC+3 (Турция / Москва = 3 * 3600)
const long GMT_OFFSET_SEC     = 3 * 3600;
const int  DAYLIGHT_OFFSET    = 0;

// ================= ПИНЫ И ДАТЧИК =================
const int SENSOR_PIN = 34; // датчик влажности почвы (AO)
const int RELAY_PIN  = 23; // реле помпы (IN)
const int DHT_PIN    = 4;  // датчик DHT11 (DATA)

// LCD 1602A: RS=D19, E=D18, D4=D25, D5=D26, D6=D27, D7=D14
LiquidCrystal lcd(19, 18, 25, 26, 27, 14);

#define DHT_TYPE DHT11
DHT dht(DHT_PIN, DHT_TYPE);
Preferences prefs;

// ================= ИНТЕРВАЛЫ =================
const unsigned long COOLDOWN_MS          = 20000;  // пауза после защитной остановки (20 сек)
const unsigned long CHECK_INTERVAL_MS    = 500;    // опрос почвы (0.5 сек)
const unsigned long DHT_INTERVAL_MS      = 2000;   // опрос DHT11 (2 сек)
const unsigned long TELEMETRY_PUSH_MS    = 1500;   // отправка телеметрии в Firebase (1.5 сек)
const unsigned long COMMANDS_POLL_MS     = 1000;   // проверка команд (Şimdi sula / Doldurdum)
const unsigned long CONFIG_POLL_MS       = 5000;   // проверка профиля и настроек
const unsigned long HISTORY_PUSH_MS      = 900000; // запись точки графика (15 мин)
const unsigned long WIFI_RETRY_MS        = 15000;  // попытка переподключения Wi-Fi

// ================= СИНХРОНИЗИРУЕМЫЕ НАСТРОЙКИ (из приложения) =================
String activeProfileId  = "menekse";
int   cfgThresholdPct   = 40;
int   cfgTargetPct      = 55;
int   cfgMinIntervalHr  = 24;
int   cfgMaxPumpSec     = 20;
bool  cfgVacationMode   = false;
int   cfgTankCapMl      = 2000;
int   cfgPumpFlowMlSec  = 18;
int   cfgDryAdc         = 3500;
int   cfgWetAdc         = 3000;
float cfgDoseRatePctSec = 1.8f;

// ================= СОСТОЯНИЕ УСТРОЙСТВА =================
bool pumpOn         = false;
bool pumpIsManual   = false;
bool inCooldown     = false;
bool timeSynced     = false;
bool historyBootSent = false;

unsigned long pumpStartMs         = 0;
unsigned long manualTargetMs      = 0;
unsigned long cooldownStartMs     = 0;
unsigned long lastWateredMs       = 0; // локальный таймер для расчёта minIntervalHours
bool          hasWateredOnce      = false;

unsigned long lastCheckMs         = 0;
unsigned long lastDhtMs           = 0;
unsigned long lastTelemetryMs     = 0;
unsigned long lastCommandsMs      = 0;
unsigned long lastConfigMs        = 0;
unsigned long lastHistoryMs       = 0;
unsigned long lastWifiAttemptMs   = 0;

uint64_t lastManualReqMs = 0;
uint64_t lastRefillReqMs = 0;

int   soilRaw         = 2650;
float soilPct         = 50.0f;
float airTemp         = NAN;
float airHum          = NAN;
float remainingTankMl = 2000.0f;
float moistureBeforeWatering = 50.0f;

// ================= МАТЕМАТИКА ДАТЧИКОВ И БАКА =================
float adcToMoisturePercent(int rawAdc, int dryAdc, int wetAdc) {
  if (dryAdc <= wetAdc + 50) {
    dryAdc = 3500;
    wetAdc = 3000;
  }
  float pct = ((float)(dryAdc - rawAdc) / (float)(dryAdc - wetAdc)) * 100.0f;
  return constrain(pct, 0.0f, 100.0f);
}

float getTankLevelPct() {
  if (cfgTankCapMl <= 0) return 0.0f;
  return constrain((remainingTankMl / (float)cfgTankCapMl) * 100.0f, 0.0f, 100.0f);
}

bool isSoilSensorFault(int raw) {
  return raw <= 20;
}

int readAvg() {
  long sum = 0;
  for (int i = 0; i < 10; i++) {
    sum += analogRead(SENSOR_PIN);
  }
  return (int)(sum / 10);
}

// ================= ПРЕДОХРАНИТЕЛЬНЫЕ ФУНКЦИИ NVS =================
void loadSavedState() {
  prefs.begin("akilli_cicek", false);
  activeProfileId   = prefs.getString("pid", "menekse");
  cfgThresholdPct   = prefs.getInt("thresh", 40);
  cfgTargetPct      = prefs.getInt("target", 55);
  cfgMinIntervalHr  = prefs.getInt("minInt", 24);
  cfgMaxPumpSec     = prefs.getInt("maxPump", 20);
  cfgVacationMode   = prefs.getBool("vacMode", false);
  cfgTankCapMl      = prefs.getInt("tankCap", 2000);
  cfgPumpFlowMlSec  = prefs.getInt("flow", 18);
  cfgDryAdc         = prefs.getInt("dryAdc", 3500);
  cfgWetAdc         = prefs.getInt("wetAdc", 3000);
  if (cfgDryAdc <= cfgWetAdc + 50) {
    cfgDryAdc = 3500;
    cfgWetAdc = 3000;
    prefs.putInt("dryAdc", cfgDryAdc);
    prefs.putInt("wetAdc", cfgWetAdc);
  }
  cfgDoseRatePctSec = prefs.getFloat("doseRate", 1.8f);
  remainingTankMl   = prefs.getFloat("remMl", (float)cfgTankCapMl);
  lastManualReqMs   = prefs.getULong64("lastManMs", 0);
  lastRefillReqMs   = prefs.getULong64("lastRefMs", 0);
  if (remainingTankMl > (float)cfgTankCapMl) remainingTankMl = (float)cfgTankCapMl;
  if (remainingTankMl < 0.0f) remainingTankMl = 0.0f;
}

void saveConfigToPrefs() {
  prefs.putString("pid", activeProfileId);
  prefs.putInt("thresh", cfgThresholdPct);
  prefs.putInt("target", cfgTargetPct);
  prefs.putInt("minInt", cfgMinIntervalHr);
  prefs.putInt("maxPump", cfgMaxPumpSec);
  prefs.putBool("vacMode", cfgVacationMode);
  prefs.putInt("tankCap", cfgTankCapMl);
  prefs.putInt("flow", cfgPumpFlowMlSec);
  prefs.putInt("dryAdc", cfgDryAdc);
  prefs.putInt("wetAdc", cfgWetAdc);
  prefs.putFloat("doseRate", cfgDoseRatePctSec);
}

// ================= ЭКРАН LCD 1602A =================
unsigned long lastLcdRecoverMs = 0;
unsigned long lcdDelayedRecoverAt = 0;

void updateLCD(int soilValue) {
  char line0[17];
  char line1[17];

  const char* status = inCooldown ? "COOLDOWN" : (pumpOn ? "PUMP:ON " : "PUMP:OFF");
  snprintf(line0, sizeof(line0), "S:%-5d %s", soilValue, status);

  char tempBuf[8];
  char humBuf[6];
  if (isnan(airTemp)) {
    snprintf(tempBuf, sizeof(tempBuf), "--.-");
  } else {
    snprintf(tempBuf, sizeof(tempBuf), "%.1f", airTemp);
  }
  if (isnan(airHum)) {
    snprintf(humBuf, sizeof(humBuf), "--");
  } else {
    snprintf(humBuf, sizeof(humBuf), "%.0f", airHum);
  }
  snprintf(line1, sizeof(line1), "T:%sC H:%s%%", tempBuf, humBuf);

  // Дополняем пробелами ровно до 16 символов (без мигающего lcd.clear())
  for (int i = strlen(line0); i < 16; i++) line0[i] = ' ';
  line0[16] = '\0';
  for (int i = strlen(line1); i < 16; i++) line1[i] = ' ';
  line1[16] = '\0';

  lcd.setCursor(0, 0);
  lcd.print(line0);
  lcd.setCursor(0, 1);
  lcd.print(line1);
}

// Максимальная сила удержания пинов LCD (40 мА) — снижает чувствительность E/D4-D7 к наводкам
void strengthenLcdPins() {
  const gpio_num_t lcdPins[6] = {
    GPIO_NUM_19, GPIO_NUM_18, GPIO_NUM_25, GPIO_NUM_26, GPIO_NUM_27, GPIO_NUM_14
  };
  for (int i = 0; i < 6; i++) {
    gpio_set_drive_capability(lcdPins[i], GPIO_DRIVE_CAP_3);
  }
}

// Переинициализация 4-битного режима LCD 1602A
void reinitLCD(int soilValue) {
  lcd.begin(16, 2);
  strengthenLcdPins();
  lcd.display();
  lcd.noCursor();
  lcd.noBlink();
  lcd.clear();
  updateLCD(soilValue);
  lastLcdRecoverMs = millis();
}

void recoverLCD(int soilValue) {
  delay(120); // даём полностью стихнуть помехе от реле и остановки моторчика
  reinitLCD(soilValue);
  lcdDelayedRecoverAt = millis() + 300UL; // повторная очистка и вывод текста
}

// Вперёд-объявления сетевых и BLE функций
void notifyBLE();
void pushTelemetry();
void logWateringEvent(int durationSec, float beforePct, float afterPct, const char* trigger);

// ================= УПРАВЛЕНИЕ ПОМПОЙ =================
void startPump(bool manual, unsigned long targetMs) {
  if (pumpOn || inCooldown) return;
  if (getTankLevelPct() <= 5.0f) {
    Serial.println("Tank empty (estimated) - pump blocked");
    return;
  }
  pumpOn = true;
  pumpIsManual = manual;
  manualTargetMs = manual ? targetMs : 0;
  pumpStartMs = millis();
  moistureBeforeWatering = soilPct;

  // Полностью очищаем и гасим вывод LCD ДО включения реле/моторчика (чтобы не было кракозябр от помех)
  lcd.clear();
  lcd.noDisplay();
  digitalWrite(18, LOW); // жёстко удерживаем пин E в LOW на время работы мотора
  delay(15);

  // Отменяем любые отложенные обновления LCD — не трогаем шину, пока крутится мотор
  lcdDelayedRecoverAt = 0;

  digitalWrite(RELAY_PIN, LOW);
  pinMode(RELAY_PIN, OUTPUT);
  Serial.println(manual ? "Pump ON (manual)" : "Pump ON (auto)");
  notifyBLE();
}

void stopPump(bool dueToSafetyTimeout) {
  if (!pumpOn) {
    pinMode(RELAY_PIN, INPUT);
    return;
  }
  unsigned long elapsedMs = millis() - pumpStartMs;
  int durationSec = (int)max(1UL, (elapsedMs + 500UL) / 1000UL);

  pumpOn = false;
  pinMode(RELAY_PIN, INPUT); // надежное выключение 5В реле

  // Вычитаем израсходованный объём из расчётного бака
  float usedMl = (float)durationSec * (float)cfgPumpFlowMlSec;
  remainingTankMl = max(0.0f, remainingTankMl - usedMl);
  prefs.putFloat("remMl", remainingTankMl);

  // Обновляем коэффициент умной дозы (Слайд 10)
  int endRaw = readAvg();
  float afterPct = adcToMoisturePercent(endRaw, cfgDryAdc, cfgWetAdc);
  float delta = afterPct - moistureBeforeWatering;
  if (durationSec >= 2 && delta > 0.5f) {
    float observedRate = constrain(delta / (float)durationSec, 0.4f, 5.0f);
    cfgDoseRatePctSec = constrain(cfgDoseRatePctSec * 0.7f + observedRate * 0.3f, 0.4f, 5.0f);
    prefs.putFloat("doseRate", cfgDoseRatePctSec);
  }

  lastWateredMs = millis();
  hasWateredOnce = true;

  const char* trigger = pumpIsManual ? "manual" : (cfgVacationMode ? "vacation" : "auto");
  pumpIsManual = false;
  manualTargetMs = 0;

  if (dueToSafetyTimeout) {
    inCooldown = true;
    cooldownStartMs = millis();
    Serial.println("Safety stop, cooldown started");
  } else {
    Serial.println("Pump OFF");
  }

  // Сразу обновляем LCD, BLE и отправляем обновление в Firebase
  soilRaw = endRaw;
  soilPct = afterPct;
  recoverLCD(soilRaw);
  notifyBLE();
  pushTelemetry();
  logWateringEvent(durationSec, moistureBeforeWatering, afterPct, trigger);
}

void checkPumpSafety() {
  unsigned long now = millis();
  if (inCooldown && (now - cooldownStartMs >= COOLDOWN_MS)) {
    inCooldown = false;
    Serial.println("Cooldown finished, resuming");
    // Не трогаем параллельную шину LCD, пока крутится моторчик (иначе помехи ломают символы)
    if (!pumpOn) {
      updateLCD(soilRaw);
    }
    notifyBLE();
  }

  if (pumpOn) {
    unsigned long elapsed = now - pumpStartMs;
    if (pumpIsManual && manualTargetMs > 0 && elapsed >= manualTargetMs) {
      stopPump(false);
      return;
    }
    unsigned long maxSafetyMs = (unsigned long)cfgMaxPumpSec * 1000UL;
    if (elapsed >= maxSafetyMs) {
      stopPump(true);
      return;
    }
  }
}

// ================= FIREBASE HTTP HELPERS (KEEP-ALIVE) =================
WiFiClientSecure fbClient;
HTTPClient fbHttp;

String buildFirebaseUrl(const String& subpath) {
  String base = String(FIREBASE_DB_URL);
  base.trim();
  while (base.endsWith("/")) {
    base.remove(base.length() - 1);
  }
  String url = base + "/devices/" + String(DEVICE_ID);
  if (subpath.length() > 0) {
    url += "/" + subpath;
  }
  url += ".json";
  String token = String(FIREBASE_AUTH);
  token.trim();
  if (token.length() > 0) {
    url += "?auth=" + token;
  }
  return url;
}

bool firebaseConfigured() {
  String url = String(FIREBASE_DB_URL);
  return WiFi.status() == WL_CONNECTED &&
         url.startsWith("https://") &&
         url.indexOf("ВАШ-ПРОЕКТ") == -1;
}

bool httpRequest(const String& method, const String& subpath, const String& body, String* outResponse = nullptr) {
  if (!firebaseConfigured()) return false;

  String url = buildFirebaseUrl(subpath);
  for (int attempt = 0; attempt < 2; attempt++) {
    if (!fbHttp.begin(fbClient, url)) {
      fbClient.stop();
      continue;
    }

    int code = -1;
    if (method == "GET") {
      code = fbHttp.GET();
    } else {
      fbHttp.addHeader("Content-Type", "application/json");
      code = fbHttp.sendRequest(method.c_str(), body);
    }

    if (code > 0) {
      String respBody = fbHttp.getString();
      fbHttp.end();
      if (code >= 200 && code < 300) {
        if (outResponse != nullptr) {
          *outResponse = respBody;
        }
        return true;
      }
      Serial.print("Firebase HTTP ");
      Serial.print(method);
      Serial.print(" ");
      Serial.print(subpath);
      Serial.print(" -> code ");
      Serial.println(code);
      return false;
    }

    // При обрыве Keep-Alive сокета сбрасываем и пробуем 1 раз заново
    fbHttp.end();
    fbClient.stop();
  }
  return false;
}

// ================= ЛЁГКИЙ TOP-LEVEL JSON ПАРСЕР =================
// Читает значение ключа только на глубине 1 (игнорирует вложенный customProfile!)
bool extractTopLevelRaw(const String& json, const char* key, String& outVal) {
  int depth = 0;
  bool inStr = false;
  bool escaped = false;
  int n = json.length();
  int keyLen = strlen(key);

  for (int i = 0; i < n; i++) {
    char c = json[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (c == '\\' && inStr) {
      escaped = true;
      continue;
    }
    if (c == '"') {
      if (!inStr && depth == 1) {
        // Проверяем совпадение ключа на depth == 1
        if (i + 1 + keyLen < n &&
            json[i + 1 + keyLen] == '"' &&
            strncmp(json.c_str() + i + 1, key, keyLen) == 0) {
          int j = i + 2 + keyLen;
          while (j < n && (json[j] == ' ' || json[j] == '\t' || json[j] == '\r' || json[j] == '\n')) j++;
          if (j < n && json[j] == ':') {
            j++;
            while (j < n && (json[j] == ' ' || json[j] == '\t' || json[j] == '\r' || json[j] == '\n')) j++;
            if (j >= n) return false;

            if (json[j] == '{' || json[j] == '[') {
              int subDepth = 0;
              bool subStr = false;
              bool subEsc = false;
              int start = j;
              for (int k = j; k < n; k++) {
                char sc = json[k];
                if (subEsc) { subEsc = false; continue; }
                if (sc == '\\' && subStr) { subEsc = true; continue; }
                if (sc == '"') subStr = !subStr;
                if (!subStr) {
                  if (sc == '{' || sc == '[') subDepth++;
                  else if (sc == '}' || sc == ']') {
                    subDepth--;
                    if (subDepth == 0) {
                      outVal = json.substring(start, k + 1);
                      return true;
                    }
                  }
                }
              }
              return false;
            } else if (json[j] == '"') {
              int start = j + 1;
              bool vEsc = false;
              for (int k = start; k < n; k++) {
                char vc = json[k];
                if (vEsc) { vEsc = false; continue; }
                if (vc == '\\') { vEsc = true; continue; }
                if (vc == '"') {
                  outVal = json.substring(start, k);
                  return true;
                }
              }
              return false;
            } else {
              int start = j;
              while (j < n && json[j] != ',' && json[j] != '}' && json[j] != ' ' && json[j] != '\n' && json[j] != '\r') {
                j++;
              }
              outVal = json.substring(start, j);
              return true;
            }
          }
        }
      }
      inStr = !inStr;
      continue;
    }
    if (!inStr) {
      if (c == '{' || c == '[') depth++;
      else if (c == '}' || c == ']') depth--;
    }
  }
  return false;
}

bool getJsonInt(const String& json, const char* key, int& out) {
  String v;
  if (!extractTopLevelRaw(json, key, v) || v == "null") return false;
  out = v.toInt();
  return true;
}

bool getJsonFloat(const String& json, const char* key, float& out) {
  String v;
  if (!extractTopLevelRaw(json, key, v) || v == "null") return false;
  out = v.toFloat();
  return true;
}

bool getJsonBool(const String& json, const char* key, bool& out) {
  String v;
  if (!extractTopLevelRaw(json, key, v) || v == "null") return false;
  out = (v == "true");
  return true;
}

bool getJsonUInt64(const String& json, const char* key, uint64_t& out) {
  String v;
  if (!extractTopLevelRaw(json, key, v) || v == "null") return false;
  out = strtoull(v.c_str(), nullptr, 10);
  return true;
}

bool getJsonString(const String& json, const char* key, String& out) {
  String v;
  if (!extractTopLevelRaw(json, key, v) || v == "null") return false;
  out = v;
  return true;
}

// ================= СИНХРОНИЗАЦИЯ С FIREBASE =================
void pushTelemetry() {
  if (!firebaseConfigured()) return;

  int cooldownRemSec = 0;
  if (inCooldown) {
    unsigned long elapsed = millis() - cooldownStartMs;
    if (elapsed < COOLDOWN_MS) {
      cooldownRemSec = (int)((COOLDOWN_MS - elapsed + 999UL) / 1000UL);
    }
  }
  int pumpElapsedSec = pumpOn ? (int)((millis() - pumpStartMs) / 1000UL) : 0;

  String json = "{";
  json += "\"soilRaw\":" + String(soilRaw) + ",";
  json += "\"soilMoisturePct\":" + String(soilPct, 1) + ",";
  if (!isnan(airTemp)) {
    json += "\"temperatureC\":" + String(airTemp, 1) + ",";
  }
  if (!isnan(airHum)) {
    json += "\"airHumidityPct\":" + String(airHum, 1) + ",";
  }
  json += "\"tankLevelPct\":" + String(getTankLevelPct(), 1) + ",";
  json += "\"pumpOn\":" + String(pumpOn ? "true" : "false") + ",";
  json += "\"inCooldown\":" + String(inCooldown ? "true" : "false") + ",";
  json += "\"cooldownRemainingSec\":" + String(cooldownRemSec) + ",";
  json += "\"pumpElapsedSec\":" + String(pumpElapsedSec) + ",";
  json += "\"lastSeenMs\":{\".sv\":\"timestamp\"}";
  json += "}";

  httpRequest("PATCH", "telemetry", json);
}

void pushHistoryPoint(bool watered) {
  if (!firebaseConfigured()) return;
  String json = "{";
  json += "\"timestampMs\":{\".sv\":\"timestamp\"},";
  json += "\"soilMoisturePct\":" + String(soilPct, 1) + ",";
  if (!isnan(airTemp)) {
    json += "\"temperatureC\":" + String(airTemp, 1) + ",";
  }
  json += "\"tankLevelPct\":" + String(getTankLevelPct(), 1) + ",";
  json += "\"watered\":" + String(watered ? "true" : "false");
  json += "}";
  httpRequest("POST", "history", json);
}

void logWateringEvent(int durationSec, float beforePct, float afterPct, const char* trigger) {
  if (!firebaseConfigured()) return;
  String logJson = "{";
  logJson += "\"timestampMs\":{\".sv\":\"timestamp\"},";
  logJson += "\"durationSec\":" + String(durationSec) + ",";
  logJson += "\"moistureBeforePct\":" + String(beforePct, 1) + ",";
  logJson += "\"moistureAfterPct\":" + String(afterPct, 1) + ",";
  logJson += "\"trigger\":\"" + String(trigger) + "\"";
  logJson += "}";
  httpRequest("POST", "wateringLogs", logJson);
  pushHistoryPoint(true);
}

void pushInitialConfigIfMissing() {
  String json = "{";
  json += "\"activeProfileId\":\"" + activeProfileId + "\",";
  json += "\"moistureThresholdPct\":" + String(cfgThresholdPct) + ",";
  json += "\"targetMoisturePct\":" + String(cfgTargetPct) + ",";
  json += "\"minIntervalHours\":" + String(cfgMinIntervalHr) + ",";
  json += "\"maxPumpSec\":" + String(cfgMaxPumpSec) + ",";
  json += "\"vacationMode\":" + String(cfgVacationMode ? "true" : "false") + ",";
  json += "\"tankCapacityMl\":" + String(cfgTankCapMl) + ",";
  json += "\"pumpFlowMlPerSec\":" + String(cfgPumpFlowMlSec) + ",";
  json += "\"dryAdc\":" + String(cfgDryAdc) + ",";
  json += "\"wetAdc\":" + String(cfgWetAdc) + ",";
  json += "\"doseRatePctPerSec\":" + String(cfgDoseRatePctSec, 2);
  json += "}";
  httpRequest("PATCH", "config", json);
}

void pollConfig() {
  String resp;
  if (!httpRequest("GET", "config", "", &resp)) return;
  resp.trim();
  if (resp == "null" || resp.length() < 2) {
    pushInitialConfigIfMissing();
    return;
  }

  int oldTankCap = cfgTankCapMl;
  bool changed = false;

  int iv;
  float fv;
  bool bv;
  String sv;

  if (getJsonString(resp, "activeProfileId", sv) && sv.length() > 0 && sv != activeProfileId) {
    activeProfileId = sv;
    changed = true;
  }

  if (getJsonInt(resp, "moistureThresholdPct", iv) && iv != cfgThresholdPct) {
    cfgThresholdPct = constrain(iv, 5, 90);
    changed = true;
  }
  if (getJsonInt(resp, "targetMoisturePct", iv) && iv != cfgTargetPct) {
    cfgTargetPct = constrain(iv, 10, 95);
    changed = true;
  }
  if (getJsonInt(resp, "minIntervalHours", iv) && iv != cfgMinIntervalHr) {
    cfgMinIntervalHr = constrain(iv, 0, 168);
    changed = true;
  }
  if (getJsonInt(resp, "maxPumpSec", iv) && iv != cfgMaxPumpSec) {
    cfgMaxPumpSec = constrain(iv, 3, 60);
    changed = true;
  }
  if (getJsonBool(resp, "vacationMode", bv) && bv != cfgVacationMode) {
    cfgVacationMode = bv;
    changed = true;
  }
  if (getJsonInt(resp, "tankCapacityMl", iv) && iv != cfgTankCapMl) {
    cfgTankCapMl = constrain(iv, 200, 20000);
    if (oldTankCap > 0) {
      remainingTankMl = remainingTankMl * ((float)cfgTankCapMl / (float)oldTankCap);
    }
    remainingTankMl = constrain(remainingTankMl, 0.0f, (float)cfgTankCapMl);
    prefs.putFloat("remMl", remainingTankMl);
    changed = true;
  }
  if (getJsonInt(resp, "pumpFlowMlPerSec", iv) && iv != cfgPumpFlowMlSec) {
    cfgPumpFlowMlSec = constrain(iv, 1, 200);
    changed = true;
  }
  if (getJsonInt(resp, "dryAdc", iv) && iv != cfgDryAdc) {
    cfgDryAdc = constrain(iv, 500, 4095);
    changed = true;
  }
  if (getJsonInt(resp, "wetAdc", iv) && iv != cfgWetAdc) {
    cfgWetAdc = constrain(iv, 200, 4095);
    changed = true;
  }
  if (getJsonFloat(resp, "doseRatePctPerSec", fv) && fabs(fv - cfgDoseRatePctSec) > 0.01f) {
    cfgDoseRatePctSec = constrain(fv, 0.4f, 5.0f);
    changed = true;
  }

  if (changed) {
    if (cfgDryAdc <= cfgWetAdc + 50) {
      cfgDryAdc = 3500;
      cfgWetAdc = 3000;
    }
    saveConfigToPrefs();
    soilPct = adcToMoisturePercent(soilRaw, cfgDryAdc, cfgWetAdc);
    Serial.println("Config updated from Firebase");
  }
}

void pollCommands() {
  String resp;
  if (!httpRequest("GET", "commands", "", &resp)) return;
  resp.trim();
  if (resp == "null" || resp.length() < 2) return;

  // 1. Проверка команды «Depoyu doldurdum»
  String refillObj;
  if (extractTopLevelRaw(resp, "tankRefill", refillObj) && refillObj != "null") {
    uint64_t refilledAt = 0;
    if (getJsonUInt64(refillObj, "refilledAtMs", refilledAt) &&
        refilledAt > 0 &&
        refilledAt != lastRefillReqMs) {
      lastRefillReqMs = refilledAt;
      prefs.putULong64("lastRefMs", lastRefillReqMs);
      remainingTankMl = (float)cfgTankCapMl;
      prefs.putFloat("remMl", remainingTankMl);
      inCooldown = false;
      Serial.println("Tank refilled from app (100%)");
      if (!pumpOn) {
        updateLCD(soilRaw);
      }
      notifyBLE();
      pushTelemetry();
    }
  }

  // 2. Проверка команды «Şimdi sula» / «Durdur»
  String waterObj;
  if (extractTopLevelRaw(resp, "manualWater", waterObj) && waterObj != "null") {
    uint64_t reqAt = 0;
    bool active = false;
    int durSec = 8;

    getJsonUInt64(waterObj, "requestedAtMs", reqAt);
    getJsonBool(waterObj, "active", active);
    getJsonInt(waterObj, "durationSec", durSec);

    if (reqAt > 0 && reqAt != lastManualReqMs) {
      lastManualReqMs = reqAt;
      prefs.putULong64("lastManMs", lastManualReqMs);

      if (active) {
        int clampedSec = constrain(durSec, 2, cfgMaxPumpSec);
        startPump(true, (unsigned long)clampedSec * 1000UL);
        // Сбрасываем active в false, чтобы команда не сработала повторно
        httpRequest("PATCH", "commands/manualWater", "{\"active\":false}");
        pushTelemetry();
      } else if (pumpOn) {
        stopPump(false);
      }
    }
  }
}

// ================= ЛОГИКА 4 УСЛОВИЙ ПОЛИВА =================
bool canStartAutoWatering() {
  if (pumpOn || inCooldown) return false;
  if (isSoilSensorFault(soilRaw)) return false;

  // 1. Порог влажности (в жару >=28C +5%, в режиме отпуска -5%)
  int effThresh = cfgThresholdPct;
  if (!isnan(airTemp) && airTemp >= 28.0f) effThresh = constrain(effThresh + 5, 5, 95);
  if (cfgVacationMode) effThresh = constrain(effThresh - 5, 5, 95);
  if (soilPct >= (float)effThresh) return false;

  // 2. Температура DHT11 (блокируем холод <= 8C и экстремальную жару > 42C)
  if (!isnan(airTemp) && (airTemp <= 8.0f || airTemp > 42.0f)) return false;

  // 3. Остаток воды в баке (> 5%)
  if (getTankLevelPct() <= 5.0f) return false;

  // 4. Окно времени и минимальный интервал (при minInterval == 0 и без отпуска — мгновенный режим)
  if (cfgMinIntervalHr <= 0 && !cfgVacationMode) {
    if (hasWateredOnce && (millis() - lastWateredMs < 3000UL)) {
      return false; // короткая защита 3 сек от дребезга реле
    }
    return true;
  }

  if (hasWateredOnce) {
    unsigned long minIntMs = (unsigned long)cfgMinIntervalHr * 3600000UL;
    if (millis() - lastWateredMs < minIntMs) return false;
  }

  struct tm timeinfo;
  if (getLocalTime(&timeinfo, 5)) {
    timeSynced = true;
    int hr = timeinfo.tm_hour;
    if (hr >= 22 || hr < 6) return false; // ночная блокировка
    if (cfgVacationMode && (hr < 6 || hr >= 11)) return false; // отпуск: только утро
  }

  return true;
}

// ================= BLUETOOTH LOW ENERGY (BLE SERVER — ESP32 Core 4.x) =================
static const BLEUUID BLE_SERVICE_UUID("4fafc201-1fb5-459e-8fcc-c5c9c331914b");
static const BLEUUID BLE_TEL_CHAR_UUID("beb5483e-36e1-4688-b7f5-ea07361b26a8");
static const BLEUUID BLE_CMD_CHAR_UUID("6e400002-b5a3-f393-e0a9-e50e24dcca9e");
#define BLE_DEVICE_NAME "Akilli-Cicek"

BLEServer bleServer;
BLECharacteristic bleTelChar;
BLECharacteristic bleCmdChar;
volatile bool bleConnected = false;
portMUX_TYPE bleMux = portMUX_INITIALIZER_UNLOCKED;
String blePendingCmd = "";
volatile bool bleHasCmd = false;

String buildCompactTelemetryJson() {
  int cooldownRemSec = 0;
  if (inCooldown) {
    unsigned long elapsed = millis() - cooldownStartMs;
    if (elapsed < COOLDOWN_MS) {
      cooldownRemSec = (int)((COOLDOWN_MS - elapsed + 999UL) / 1000UL);
    }
  }
  int pumpElapsedSec = pumpOn ? (int)((millis() - pumpStartMs) / 1000UL) : 0;

  String json = "{";
  json += "\"r\":" + String(soilRaw) + ",";
  json += "\"m\":" + String(soilPct, 1) + ",";
  if (!isnan(airTemp)) {
    json += "\"t\":" + String(airTemp, 1) + ",";
  }
  if (!isnan(airHum)) {
    json += "\"h\":" + String(airHum, 0) + ",";
  }
  json += "\"tk\":" + String(getTankLevelPct(), 1) + ",";
  json += "\"p\":" + String(pumpOn ? 1 : 0) + ",";
  json += "\"cd\":" + String(inCooldown ? 1 : 0) + ",";
  json += "\"cr\":" + String(cooldownRemSec) + ",";
  json += "\"pe\":" + String(pumpElapsedSec) + ",";
  json += "\"th\":" + String(cfgThresholdPct) + ",";
  json += "\"tg\":" + String(cfgTargetPct) + ",";
  json += "\"mi\":" + String(cfgMinIntervalHr) + ",";
  json += "\"mp\":" + String(cfgMaxPumpSec) + ",";
  json += "\"v\":" + String(cfgVacationMode ? 1 : 0) + ",";
  json += "\"tc\":" + String(cfgTankCapMl) + ",";
  json += "\"pf\":" + String(cfgPumpFlowMlSec) + ",";
  json += "\"da\":" + String(cfgDryAdc) + ",";
  json += "\"wa\":" + String(cfgWetAdc) + ",";
  json += "\"dr\":" + String(cfgDoseRatePctSec, 2) + ",";
  json += "\"pid\":\"" + activeProfileId + "\"";
  json += "}";
  return json;
}

void notifyBLE() {
  if (!bleTelChar) return;
  String json = buildCompactTelemetryJson();
  bleTelChar.setValue(json);
  if (bleConnected && bleTelChar.getSubscribedCount() > 0) {
    bleTelChar.notify();
  }
}

void initBLE() {
  BTStatus status = BLE.begin(BLE_DEVICE_NAME);
  if (!status) {
    Serial.printf("BLE init failed: %s\n", status.toString());
    return;
  }
  BLE.setMTU(256);

  bleServer = BLE.createServer();
  if (!bleServer) {
    Serial.println("BLE createServer failed");
    return;
  }
  bleServer.advertiseOnDisconnect(true);
  bleServer.onConnect([](BLEServer &s, const BLEConnInfo &conn) {
    bleConnected = true;
    Serial.println("BLE client connected");
  });
  bleServer.onDisconnect([](BLEServer &s, const BLEConnInfo &conn, uint8_t reason) {
    bleConnected = false;
    Serial.println("BLE client disconnected — advertising");
    s.startAdvertising();
  });

  BLEService svc = bleServer.createService(BLE_SERVICE_UUID);
  if (!svc) {
    Serial.println("BLE createService failed");
    return;
  }

  bleTelChar = svc.createCharacteristic(
    BLE_TEL_CHAR_UUID,
    BLEProperty::Read | BLEProperty::Notify,
    BLEPermission::ReadOpen
  );

  bleCmdChar = svc.createCharacteristic(
    BLE_CMD_CHAR_UUID,
    BLEProperty::Write | BLEProperty::WriteNR,
    BLEPermission::WriteOpen
  );
  bleCmdChar.onWrite([](BLECharacteristic &c, const BLEConnInfo &conn) {
    String cmd = c.getStringValue();
    if (cmd.length() == 0) return;

    portENTER_CRITICAL(&bleMux);
    blePendingCmd = cmd;
    bleHasCmd = true;
    portEXIT_CRITICAL(&bleMux);
  });

  status = bleServer.start();
  if (!status) {
    Serial.printf("BLE server start failed: %s\n", status.toString());
    return;
  }

  BLEAdvertising adv = BLE.getAdvertising();
  adv.addServiceUUID(BLE_SERVICE_UUID);
  status = adv.start();
  if (!status) {
    Serial.printf("BLE advertising failed: %s\n", status.toString());
    return;
  }

  notifyBLE();
  Serial.println("BLE initialized: Akilli-Cicek");
}

void processBleCommand() {
  if (!bleHasCmd) return;

  String cmdJson;
  portENTER_CRITICAL(&bleMux);
  cmdJson = blePendingCmd;
  blePendingCmd = "";
  bleHasCmd = false;
  portEXIT_CRITICAL(&bleMux);

  cmdJson.trim();
  if (cmdJson.length() < 2) return;

  String cmd;
  if (!getJsonString(cmdJson, "cmd", cmd)) return;

  if (cmd == "water") {
    int sec = 8;
    getJsonInt(cmdJson, "sec", sec);
    int clampedSec = constrain(sec, 2, cfgMaxPumpSec);
    startPump(true, (unsigned long)clampedSec * 1000UL);
  } else if (cmd == "stop") {
    if (pumpOn) {
      stopPump(false);
    } else {
      notifyBLE();
    }
  } else if (cmd == "refill") {
    remainingTankMl = (float)cfgTankCapMl;
    prefs.putFloat("remMl", remainingTankMl);
    inCooldown = false;
    Serial.println("Tank refilled via BLE (100%)");
    if (!pumpOn) {
      updateLCD(soilRaw);
    }
    notifyBLE();
    pushTelemetry();
  } else if (cmd == "cfg") {
    String sv;
    int iv;
    int oldTankCap = cfgTankCapMl;
    if (getJsonString(cmdJson, "pid", sv) && sv.length() > 0) {
      activeProfileId = sv;
    }
    if (getJsonInt(cmdJson, "th", iv)) cfgThresholdPct = constrain(iv, 5, 90);
    if (getJsonInt(cmdJson, "tg", iv)) cfgTargetPct = constrain(iv, 10, 95);
    if (getJsonInt(cmdJson, "mi", iv)) cfgMinIntervalHr = constrain(iv, 0, 168);
    if (getJsonInt(cmdJson, "mp", iv)) cfgMaxPumpSec = constrain(iv, 3, 60);
    if (getJsonInt(cmdJson, "v", iv))  cfgVacationMode = (iv != 0);
    if (getJsonInt(cmdJson, "tc", iv)) {
      cfgTankCapMl = constrain(iv, 200, 20000);
      if (oldTankCap > 0) {
        remainingTankMl = remainingTankMl * ((float)cfgTankCapMl / (float)oldTankCap);
      }
      remainingTankMl = constrain(remainingTankMl, 0.0f, (float)cfgTankCapMl);
      prefs.putFloat("remMl", remainingTankMl);
    }
    if (getJsonInt(cmdJson, "pf", iv)) cfgPumpFlowMlSec = constrain(iv, 1, 200);
    if (getJsonInt(cmdJson, "da", iv)) cfgDryAdc = constrain(iv, 500, 4095);
    if (getJsonInt(cmdJson, "wa", iv)) cfgWetAdc = constrain(iv, 200, 4095);

    if (cfgDryAdc <= cfgWetAdc + 50) {
      cfgDryAdc = 3500;
      cfgWetAdc = 3000;
    }
    saveConfigToPrefs();
    soilPct = adcToMoisturePercent(soilRaw, cfgDryAdc, cfgWetAdc);
    Serial.println("Config updated via BLE");
    if (!pumpOn) {
      updateLCD(soilRaw);
    }
    notifyBLE();
    pushInitialConfigIfMissing();
  }
}

void ensureWifiConnected() {
  if (WiFi.status() == WL_CONNECTED) return;
  unsigned long now = millis();
  if (now - lastWifiAttemptMs >= WIFI_RETRY_MS) {
    lastWifiAttemptMs = now;
    if (String(WIFI_SSID) != "ВАШ_WIFI_SSID") {
      Serial.println("Reconnecting Wi-Fi...");
      WiFi.begin(WIFI_SSID, WIFI_PASS);
    }
  }
}

void setup() {
  Serial.begin(115200);
  analogSetPinAttenuation(SENSOR_PIN, ADC_11db);
  pinMode(RELAY_PIN, INPUT);
  dht.begin();

  delay(200);
  lcd.begin(16, 2);
  strengthenLcdPins();
  lcd.clear();
  lcd.setCursor(0, 0);
  lcd.print("AUTO WATERING");
  lcd.setCursor(0, 1);
  lcd.print("Wi-Fi...");

  loadSavedState();

  soilRaw = readAvg();
  soilPct = adcToMoisturePercent(soilRaw, cfgDryAdc, cfgWetAdc);

  fbClient.setInsecure();
  fbHttp.setReuse(true);
  fbHttp.setTimeout(2500);

  initBLE();

  if (String(WIFI_SSID) != "ВАШ_WIFI_SSID") {
    WiFi.mode(WIFI_STA);
    WiFi.begin(WIFI_SSID, WIFI_PASS);
    Serial.print("Connecting to Wi-Fi");
    unsigned long startWait = millis();
    while (WiFi.status() != WL_CONNECTED && millis() - startWait < 10000) {
      delay(250);
      Serial.print(".");
    }
    Serial.println();
    if (WiFi.status() == WL_CONNECTED) {
      Serial.print("Wi-Fi connected, IP: ");
      Serial.println(WiFi.localIP());
      configTime(GMT_OFFSET_SEC, DAYLIGHT_OFFSET, "pool.ntp.org", "time.google.com");
      lcd.setCursor(0, 1);
      lcd.print("Wi-Fi OK!       ");
      delay(600);
    } else {
      Serial.println("Wi-Fi offline at boot — continuing in standalone mode");
      lcd.setCursor(0, 1);
      lcd.print("Offline mode    ");
      delay(600);
    }
  } else {
    Serial.println("Set WIFI_SSID and FIREBASE_DB_URL to enable cloud sync");
  }

  lcd.clear();
  updateLCD(soilRaw);
  Serial.println("Akilli Cicek ESP32 Ready");
}

void loop() {
  unsigned long now = millis();

  // 0. Мгновенная обработка BLE команд (~50 мс отклик)
  processBleCommand();

  // 1. Всегда проверяем защиту помпы в первую очередь
  checkPumpSafety();

  // 1.5. Отложенная синхронизация LCD только при выключенной помпе (без записи во время помех мотора)
  if (!pumpOn && lcdDelayedRecoverAt != 0 && (long)(now - lcdDelayedRecoverAt) >= 0) {
    lcdDelayedRecoverAt = 0;
    reinitLCD(soilRaw);
  }

  // 2. Опрос DHT11 раз в 2 секунды
  if (now - lastDhtMs >= DHT_INTERVAL_MS) {
    lastDhtMs = now;
    float h = dht.readHumidity();
    float t = dht.readTemperature();
    if (!isnan(h) && !isnan(t)) {
      airHum = h;
      airTemp = t;
    }
  }

  // 3. Опрос датчика почвы каждые 500 мс и автополив
  if (now - lastCheckMs >= CHECK_INTERVAL_MS) {
    lastCheckMs = now;
    soilRaw = readAvg();
    soilPct = adcToMoisturePercent(soilRaw, cfgDryAdc, cfgWetAdc);

    if (pumpOn && !pumpIsManual && soilPct >= (float)cfgTargetPct) {
      stopPump(false);
    } else if (!pumpOn && canStartAutoWatering()) {
      startPump(false, 0);
      if (pumpOn) {
        pushTelemetry();
        lastTelemetryMs = now;
      }
    }

    // Не трогаем параллельную шину LCD, пока крутится моторчик (иначе помехи ломают символы)
    if (!pumpOn) {
      updateLCD(soilRaw);
    }
    notifyBLE();

    Serial.print("Soil: ");
    Serial.print(soilRaw);
    Serial.print(" (");
    Serial.print(soilPct, 0);
    Serial.print("%) | Temp: ");
    if (isnan(airTemp)) Serial.print("--"); else Serial.print(airTemp, 1);
    Serial.print(" C | Hum: ");
    if (isnan(airHum)) Serial.print("--"); else Serial.print(airHum, 0);
    Serial.print("% | Tank: ");
    Serial.print(getTankLevelPct(), 0);
    Serial.print("% | ");
    if (inCooldown) Serial.println("COOLDOWN");
    else Serial.println(pumpOn ? "PUMP ON" : "PUMP OFF");
  }

  // 4. Неблокирующий реконнект Wi-Fi и обмен с Firebase
  ensureWifiConnected();

  if (firebaseConfigured()) {
    const unsigned long cmdInterval = bleConnected ? 5000UL : (pumpOn ? 500UL : COMMANDS_POLL_MS);
    const unsigned long telInterval = bleConnected ? 5000UL : (pumpOn ? 600UL : TELEMETRY_PUSH_MS);

    if (now - lastConfigMs >= CONFIG_POLL_MS) {
      lastConfigMs = now;
      pollConfig();
      checkPumpSafety();
    }

    if (now - lastCommandsMs >= cmdInterval) {
      lastCommandsMs = now;
      pollCommands();
      checkPumpSafety();
    }

    if (now - lastTelemetryMs >= telInterval) {
      lastTelemetryMs = now;
      pushTelemetry();
      checkPumpSafety();
    }

    if (!historyBootSent && now > 10000) {
      historyBootSent = true;
      lastHistoryMs = now;
      pushHistoryPoint(false);
    } else if (now - lastHistoryMs >= HISTORY_PUSH_MS) {
      lastHistoryMs = now;
      pushHistoryPoint(false);
    }
  }
}

