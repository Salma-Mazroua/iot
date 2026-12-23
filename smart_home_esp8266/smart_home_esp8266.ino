// Smart Home: smart lighting + gas alarm, with Firebase Realtime Database
// Board: NodeMCU 1.0 (ESP-12E Module) — ESP8266
// Sensors: HC-SR501 PIR, bare LDR (10k divider), MQ-5 module (DOUT)
// Libraries: "ArduinoJson" (v7)
//
// Two independent parts:
//   A. Lighting: LEDs follow motion + LDR (Automatic), the app (Manual), or stay off (Lights Off)
//   B. Gas     : buzzer sounds continuously while MQ-5 DOUT is active — has nothing to do with the LEDs
// The buzzer and the LEDs work without Wi-Fi or the cloud; the cloud only mirrors and controls.

#include <ESP8266WiFi.h>
#include <ESP8266HTTPClient.h>
#include <WiFiClientSecureBearSSL.h>
#include <ArduinoJson.h>
#include <Ticker.h>
#include <time.h>
#include "secrets.h"

// ===== Pins (same as the breadboard wiring) =====
#define PIR_PIN    D5   // GPIO14 <- PIR OUT
#define LDR_PIN    A0   // LDR from 3V, 10k to GND, middle point to A0
#define GAS_PIN    D6   // GPIO12 <- MQ-5 DOUT (goes LOW when gas is detected)
#define LED1_PIN   D1   // GPIO5  -> 330 ohm -> GND
#define LED2_PIN   D2   // GPIO4  -> 330 ohm -> GND
#define BUZZER_PIN D7   // GPIO13

#define BUZZER_PASSIVE true   // passive buzzer uses tone(); set false for an active buzzer

const char* DB_ROOT = "/smartHome";

const unsigned long WARMUP_TIME     = 60000;  // ignore PIR and MQ-5 for the first minute
const int           BUZZER_FREQ     = 2000;   // Hz (passive buzzer)
const int           LIGHT_HYSTERESIS = 20;    // stops LED2 flickering around the threshold

const unsigned long LDR_READ_MS     = 200;
const unsigned long CONTROL_POLL_MS = 1500;   // read commands/settings from the app
const unsigned long STATUS_PUSH_MS  = 3000;   // live status (also the "online" heartbeat)
const unsigned long READING_LOG_MS  = 60000;  // one sample for the statistics charts
const unsigned long SERIAL_MS       = 1000;

// ===== Settings the app can change (these are the defaults) =====
int           darkThreshold = 125;    // 0..1023, below this the room counts as "very dark"
unsigned long offDelayMs    = 10000;  // lights stay on this long after the last motion

// ===== State =====
enum Mode { MODE_AUTO, MODE_MANUAL, MODE_OFF };

Mode mode = MODE_AUTO;
bool manualLed1 = false, manualLed2 = false;

bool motionActive = false;
unsigned long lastMotionTime = 0;
int motionCount = 0;               // motion sessions since the last statistics sample
int lightLevel = 0;
bool isDark = false;
bool led1 = false, led2 = false;

bool gasDetected = false;
volatile bool alarmOn = false;   // read by the buzzer timer

bool statusDirty = true;
bool wifiWasConnected = false;

unsigned long lastLdr = 0, lastSerial = 0;
unsigned long lastControl = 0, lastStatus = 0, lastReading = 0;
unsigned long cloudPauseUntil = 0;
int cloudFails = 0;

// ===== Buzzer: driven by a timer so it keeps its rhythm while the cloud code is busy =====
Ticker buzzerTicker;
bool buzzerSounding = false;

void buzzerWrite(bool on) {
  if (on == buzzerSounding) return;
  buzzerSounding = on;
  if (BUZZER_PASSIVE) {
    if (on) tone(BUZZER_PIN, BUZZER_FREQ);
    else    noTone(BUZZER_PIN);
  } else {
    digitalWrite(BUZZER_PIN, on ? HIGH : LOW);
  }
}

void buzzerStep() {                // runs every 100 ms
  buzzerWrite(alarmOn);            // gas: continuous tone
}

// ===== Event history (kept while offline, sent when the cloud is reachable) =====
struct Event { char type[12]; char msg[56]; uint32_t epoch; };
const int EVQ_SIZE = 16;
Event evq[EVQ_SIZE];
int evHead = 0, evCount = 0;

void logEvent(const char* type, const char* msg) {
  Serial.printf("[EVENT] %s: %s\n", type, msg);
  if (evCount == EVQ_SIZE) {                 // full: drop the oldest
    evHead = (evHead + 1) % EVQ_SIZE;
    evCount--;
  }
  Event& e = evq[(evHead + evCount) % EVQ_SIZE];
  strlcpy(e.type, type, sizeof(e.type));
  strlcpy(e.msg, msg, sizeof(e.msg));
  time_t t = time(nullptr);
  e.epoch = t > 1600000000 ? (uint32_t)t : 0;  // 0 = clock not synced yet, server time is used
  evCount++;
  statusDirty = true;
}

// ===== Helpers =====
const char* modeName(Mode m) {
  return m == MODE_MANUAL ? "manual" : m == MODE_OFF ? "off" : "auto";
}
Mode parseMode(const char* s) {
  if (!strcmp(s, "manual")) return MODE_MANUAL;
  if (!strcmp(s, "off"))    return MODE_OFF;
  return MODE_AUTO;
}
bool warmedUp() { return millis() >= WARMUP_TIME; }
const char* gasName() { return !warmedUp() ? "warming" : gasDetected ? "detected" : "ok"; }

int readLight() {
  long sum = 0;
  for (int i = 0; i < 5; i++) { sum += analogRead(LDR_PIN); delay(1); }
  return sum / 5;
}

// ===== A. Smart lighting =====
void updateLighting(unsigned long now) {
  if (now - lastLdr >= LDR_READ_MS) {
    lastLdr = now;
    lightLevel = readLight();
    if (lightLevel < darkThreshold) isDark = true;
    else if (lightLevel > darkThreshold + LIGHT_HYSTERESIS) isDark = false;
  }

  // Motion is tracked in every mode, so the app can show it even in Manual / Lights Off.
  if (warmedUp() && digitalRead(PIR_PIN) == HIGH) {
    if (!motionActive) {
      motionActive = true;
      motionCount++;
      logEvent("motion", "Motion detected");
    }
    lastMotionTime = now;
  }
  if (motionActive && now - lastMotionTime >= offDelayMs) {
    motionActive = false;
    statusDirty = true;
  }

  bool n1, n2;
  switch (mode) {
    case MODE_AUTO:   n1 = motionActive; n2 = motionActive && isDark; break;
    case MODE_MANUAL: n1 = manualLed1;   n2 = manualLed2;             break;
    default:          n1 = false;        n2 = false;
  }

  if (n1 != led1) {
    led1 = n1;
    digitalWrite(LED1_PIN, led1 ? HIGH : LOW);
    logEvent("led", led1 ? "LED 1 turned ON" : "LED 1 turned OFF");
  }
  if (n2 != led2) {
    led2 = n2;
    digitalWrite(LED2_PIN, led2 ? HIGH : LOW);
    logEvent("led", led2 ? "LED 2 turned ON" : "LED 2 turned OFF");
  }
}

// ===== B. Gas =====
void updateGas() {
  bool g = warmedUp() && digitalRead(GAS_PIN) == LOW;
  if (g != gasDetected) {
    gasDetected = g;
    logEvent("gas", g ? "Gas detected" : "Gas cleared");
  }
}

void updateAlarm() {
  if (gasDetected != alarmOn) {
    alarmOn = gasDetected;
    statusDirty = true;
  }
}

// ===== Cloud (Firebase Realtime Database REST API) =====
BearSSL::WiFiClientSecure tls;
HTTPClient http;

int firebaseRequest(const char* method, const String& path, const String& body, String* response) {
  String url = String("https://") + FIREBASE_HOST + DB_ROOT + path + ".json?auth=" + FIREBASE_AUTH;
  if (!http.begin(tls, url)) return -1;
  http.setReuse(true);
  http.setTimeout(2500);
  if (body.length()) http.addHeader("Content-Type", "application/json");
  int code = http.sendRequest(method, body);
  if (response && code == 200) *response = http.getString();
  http.end();
  if (code != 200) Serial.printf("[CLOUD] %s %s -> %d\n", method, path.c_str(), code);
  return code;
}

String controlJson() {
  JsonDocument d;
  d["mode"] = modeName(mode);
  d["led1"] = manualLed1;
  d["led2"] = manualLed2;
  JsonObject s = d["settings"].to<JsonObject>();
  s["darkThreshold"] = darkThreshold;
  s["offDelaySec"]   = offDelayMs / 1000;
  String out;
  serializeJson(d, out);
  return out;
}

bool pollControl() {
  String body;
  int code = firebaseRequest("GET", "/control", "", &body);
  if (code != 200) return false;

  if (body == "null") {   // first run: give the app something to start from
    return firebaseRequest("PUT", "/control", controlJson(), nullptr) == 200;
  }

  JsonDocument d;
  if (deserializeJson(d, body)) return true;   // bad JSON: ignore, keep the last values

  Mode nm = parseMode(d["mode"] | "auto");
  if (nm != mode) {
    mode = nm;
    char msg[56];
    snprintf(msg, sizeof(msg), "Mode changed to %s", modeName(mode));
    logEvent("mode", msg);
  }
  manualLed1 = d["led1"] | false;
  manualLed2 = d["led2"] | false;

  JsonObjectConst s = d["settings"];
  if (!s.isNull()) {
    darkThreshold = constrain((int)(s["darkThreshold"] | darkThreshold), 0, 1023);
    long sec      = constrain((long)(s["offDelaySec"] | (long)(offDelayMs / 1000)), 1L, 3600L);
    offDelayMs    = sec * 1000UL;
  }
  return true;
}

bool pushStatus() {
  JsonDocument d;
  d["mode"]      = modeName(mode);
  d["led1"]      = led1;
  d["led2"]      = led2;
  d["motion"]    = motionActive;
  d["light"]     = lightLevel;
  d["lightPct"]  = lightLevel * 100 / 1023;
  d["dark"]      = isDark;
  d["gas"]       = gasName();
  d["buzzer"]    = alarmOn;
  d["rssi"]      = WiFi.RSSI();
  d["uptime"]    = millis() / 1000;
  d["lastSeen"][".sv"] = "timestamp";   // server time: the app uses it to tell if the board is online
  String out;
  serializeJson(d, out);
  return firebaseRequest("PUT", "/status", out, nullptr) == 200;
}

bool pushReading() {
  JsonDocument d;
  d["ts"][".sv"] = "timestamp";
  d["lightPct"] = lightLevel * 100 / 1023;
  d["motions"]  = motionCount;
  d["gas"]      = gasDetected;
  d["led1"]     = led1;
  d["led2"]     = led2;
  String out;
  serializeJson(d, out);
  bool ok = firebaseRequest("POST", "/readings", out, nullptr) == 200;
  if (ok) motionCount = 0;
  return ok;
}

bool sendOldestEvent() {
  Event& e = evq[evHead];
  JsonDocument d;
  d["type"] = e.type;
  d["msg"]  = e.msg;
  if (e.epoch) d["ts"] = (uint64_t)e.epoch * 1000ULL;   // milliseconds, like Firebase's server time
  else         d["ts"][".sv"] = "timestamp";
  String out;
  serializeJson(d, out);
  if (firebaseRequest("POST", "/history", out, nullptr) != 200) return false;
  evHead = (evHead + 1) % EVQ_SIZE;
  evCount--;
  return true;
}

// One request per loop, so the sensors are checked between requests.
void cloudStep(unsigned long now) {
  bool connected = WiFi.status() == WL_CONNECTED;
  if (connected != wifiWasConnected) {
    wifiWasConnected = connected;
    if (connected) {
      Serial.printf("[WIFI] Connected, IP %s\n", WiFi.localIP().toString().c_str());
      logEvent("network", "Board connected to Wi-Fi");
    } else {
      Serial.println("[WIFI] Disconnected");
    }
  }
  if (!connected || (long)(now - cloudPauseUntil) < 0) return;

  bool ok = true;
  if (evCount > 0) {
    ok = sendOldestEvent();
  } else if (now - lastControl >= CONTROL_POLL_MS) {
    lastControl = now;
    ok = pollControl();
  } else if (statusDirty || now - lastStatus >= STATUS_PUSH_MS) {
    ok = pushStatus();
    if (ok) { statusDirty = false; lastStatus = now; }
  } else if (now - lastReading >= READING_LOG_MS) {
    ok = pushReading();
    if (ok) lastReading = now;
  }

  if (ok) {
    cloudFails = 0;
  } else if (++cloudFails >= 3) {
    cloudFails = 0;
    cloudPauseUntil = now + 10000;
    Serial.println("[CLOUD] Unreachable, trying again in 10 s (local alarms still work)");
  }
}

// ===== Setup / loop =====
void setup() {
  Serial.begin(115200);

  pinMode(PIR_PIN, INPUT);
  pinMode(GAS_PIN, INPUT_PULLUP);   // works with the direct wire and with the diode
  pinMode(LED1_PIN, OUTPUT);
  pinMode(LED2_PIN, OUTPUT);
  pinMode(BUZZER_PIN, OUTPUT);
  digitalWrite(LED1_PIN, LOW);
  digitalWrite(LED2_PIN, LOW);
  digitalWrite(BUZZER_PIN, LOW);

  buzzerTicker.attach_ms(100, buzzerStep);

  WiFi.mode(WIFI_STA);
  WiFi.setAutoReconnect(true);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);   // doesn't wait: the sensors run while it connects
  configTime(0, 0, "pool.ntp.org", "time.google.com");   // UTC; the app shows local time

  tls.setInsecure();   // skips certificate checking: fine for a class demo, not for a product

  Serial.println();
  Serial.println("Smart Home System Started! Warming up sensors (60 s)...");
}

void loop() {
  unsigned long now = millis();

  updateLighting(now);
  updateGas();
  updateAlarm();

  cloudStep(now);

  if (now - lastSerial >= SERIAL_MS) {
    lastSerial = now;
    Serial.printf("Mode: %s | Motion: %d | Light: %d%s | LED1: %s | LED2: %s | Gas: %s | WiFi: %s\n",
                  modeName(mode), motionActive, lightLevel, isDark ? " (dark)" : "",
                  led1 ? "ON" : "OFF", led2 ? "ON" : "OFF", gasName(),
                  WiFi.status() == WL_CONNECTED ? "OK" : "--");
  }

  delay(20);
}
