#include <Wire.h>
#include <Adafruit_ICM20X.h>
#include <Adafruit_ICM20948.h>
#include <Adafruit_Sensor.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <Update.h>
#include <esp_rom_crc.h>

#define SDA_PIN 8
#define SCL_PIN 7
#define ICM20948_I2C_ADDR 0x68

// BLE UUIDs (custom) / BLE UUID (кастомные)
static const char *BLE_DEVICE_NAME = "ESP32C3-IMU";
static const char *IMU_SERVICE_UUID = "5f220001-7c7b-4c32-b11f-9ff8038f34a1";
static const char *IMU_DATA_CHAR_UUID = "5f220002-7c7b-4c32-b11f-9ff8038f34a1";
static const char *IMU_BACKFILL_CHAR_UUID = "5f220003-7c7b-4c32-b11f-9ff8038f34a1";
static const char *OTA_SERVICE_UUID = "5f220101-7c7b-4c32-b11f-9ff8038f34a1";
static const char *OTA_CONTROL_CHAR_UUID = "5f220102-7c7b-4c32-b11f-9ff8038f34a1";
static const char *OTA_DATA_CHAR_UUID = "5f220103-7c7b-4c32-b11f-9ff8038f34a1";
static const uint32_t PAIRING_WINDOW_MS = 120000; // 2 min pairing window after boot / 2 минуты окна сопряжения после старта
static const size_t TELEMETRY_RING_CAPACITY = 600;
static const uint8_t RING_PAIRING_THRESHOLD_PERCENT = 90;
static const uint8_t BACKFILL_BURST_PACKETS = 4;

// Telemetry protocol version / Версия протокола телеметрии
static const uint8_t TELEMETRY_PROTOCOL_VERSION = 1;

Adafruit_ICM20948 icm;
BLEServer *bleServer = nullptr;
BLECharacteristic *imuDataChar = nullptr;
BLECharacteristic *imuBackfillChar = nullptr;
BLECharacteristic *otaControlChar = nullptr;

bool bleClientConnected = false;
uint8_t telemetrySeq = 0;
bool pairingModeActive = false;
uint32_t pairingModeUntilMs = 0;
bool backfillInProgress = false;

// OTA state / Состояние OTA
bool otaInProgress = false;
size_t otaExpectedSize = 0;
size_t otaWrittenSize = 0;
uint32_t otaExpectedCrc = 0;
uint32_t otaRunningCrc = 0;

void startPairingMode(uint32_t durationMs);
void stopPairingMode();
void processPairingMode();

struct __attribute__((packed)) TelemetryPacket {
  // Fits into 20 bytes: version(1) + seq(1) + 9x int16(18)
  // Умещается в 20 байт: version(1) + seq(1) + 9x int16(18)
  uint8_t version;
  uint8_t seq;
  int16_t values[9];
};

TelemetryPacket telemetryRing[TELEMETRY_RING_CAPACITY];
size_t ringHead = 0;
size_t ringCount = 0;

void pushTelemetryToRing(const TelemetryPacket &packet);
bool popTelemetryFromRing(TelemetryPacket &packetOut);
uint8_t ringUsagePercent();
void processBackfill();

int16_t toFixed100(float value) {
  float scaled = value * 100.0f;
  if (scaled > 32767.0f) {
    return 32767;
  }
  if (scaled < -32768.0f) {
    return -32768;
  }
  return (int16_t)scaled;
}

void notifyOtaStatus(const String &message) {
  Serial.print("OTA: ");
  Serial.println(message);
  if (otaControlChar != nullptr) {
    otaControlChar->setValue(message.c_str());
    otaControlChar->notify();
  }
}

bool parseStartCommand(const String &command, size_t &sizeOut, uint32_t &crcOut) {
  // Expected: START:<size>:<crc32_hex>
  // Ожидается: START:<size>:<crc32_hex>
  int firstColon = command.indexOf(':');
  int secondColon = command.indexOf(':', firstColon + 1);
  if (firstColon < 0 || secondColon < 0) {
    return false;
  }
  String sizeStr = command.substring(firstColon + 1, secondColon);
  String crcStr = command.substring(secondColon + 1);
  if (sizeStr.length() == 0 || crcStr.length() == 0) {
    return false;
  }
  sizeOut = (size_t)strtoul(sizeStr.c_str(), nullptr, 10);
  crcOut = (uint32_t)strtoul(crcStr.c_str(), nullptr, 16);
  return sizeOut > 0;
}

class ServerCallbacks : public BLEServerCallbacks {
  void onConnect(BLEServer *server) override {
    bleClientConnected = true;
    stopPairingMode();
    backfillInProgress = (ringCount > 0);
    (void)server;
    Serial.println("BLE connected / BLE клиент подключен");
    if (backfillInProgress) {
      Serial.printf("Backfill pending: %u packets\n", (unsigned int)ringCount);
    }
  }

  void onDisconnect(BLEServer *server) override {
    bleClientConnected = false;
    Serial.println("BLE disconnected / BLE клиент отключен");
    (void)server;
    startPairingMode(PAIRING_WINDOW_MS);
  }
};

class OtaControlCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *characteristic) override {
    String command = characteristic->getValue();
    if (command.length() == 0) {
      return;
    }

    command.trim();
    command.toUpperCase();

    if (command.startsWith("START:")) {
      if (otaInProgress) {
        notifyOtaStatus("NACK:ALREADY_IN_PROGRESS");
        return;
      }

      size_t firmwareSize = 0;
      uint32_t firmwareCrc = 0;
      if (!parseStartCommand(command, firmwareSize, firmwareCrc)) {
        notifyOtaStatus("NACK:BAD_START_FORMAT");
        return;
      }

      if (!Update.begin(firmwareSize, U_FLASH)) {
        notifyOtaStatus("NACK:BEGIN_FAILED");
        return;
      }

      otaInProgress = true;
      otaExpectedSize = firmwareSize;
      otaWrittenSize = 0;
      otaExpectedCrc = firmwareCrc;
      otaRunningCrc = 0;
      notifyOtaStatus("ACK:START");
      return;
    }

    if (command == "ABORT") {
      if (otaInProgress) {
        Update.abort();
      }
      otaInProgress = false;
      otaExpectedSize = 0;
      otaWrittenSize = 0;
      otaExpectedCrc = 0;
      otaRunningCrc = 0;
      notifyOtaStatus("ACK:ABORT");
      return;
    }

    if (command == "FINISH") {
      if (!otaInProgress) {
        notifyOtaStatus("NACK:NO_ACTIVE_OTA");
        return;
      }

      if (otaWrittenSize != otaExpectedSize) {
        Update.abort();
        otaInProgress = false;
        notifyOtaStatus("NACK:SIZE_MISMATCH");
        return;
      }

      if (otaExpectedCrc != 0 && otaRunningCrc != otaExpectedCrc) {
        Update.abort();
        otaInProgress = false;
        notifyOtaStatus("NACK:CRC_MISMATCH");
        return;
      }

      if (!Update.end(true)) {
        otaInProgress = false;
        notifyOtaStatus("NACK:END_FAILED");
        return;
      }

      otaInProgress = false;
      notifyOtaStatus("ACK:FINISH_REBOOT");
      delay(300);
      ESP.restart();
      return;
    }

    notifyOtaStatus("NACK:UNKNOWN_CMD");
  }
};

class OtaDataCallbacks : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *characteristic) override {
    if (!otaInProgress) {
      notifyOtaStatus("NACK:NO_ACTIVE_OTA");
      return;
    }

    size_t len = characteristic->getLength();
    if (len == 0) {
      return;
    }

    uint8_t *buffer = characteristic->getData();
    if (buffer == nullptr) {
      notifyOtaStatus("NACK:EMPTY_DATA");
      return;
    }

    if (otaWrittenSize + len > otaExpectedSize) {
      Update.abort();
      otaInProgress = false;
      notifyOtaStatus("NACK:OVERFLOW");
      return;
    }

    size_t written = Update.write(buffer, len);
    if (written != len) {
      Update.abort();
      otaInProgress = false;
      notifyOtaStatus("NACK:WRITE_FAILED");
      return;
    }

    otaRunningCrc = esp_rom_crc32_le(otaRunningCrc, buffer, len);
    otaWrittenSize += len;

    if ((otaWrittenSize % 4096) < len || otaWrittenSize == otaExpectedSize) {
      String progress = "ACK:PROGRESS:";
      progress += String(otaWrittenSize);
      progress += "/";
      progress += String(otaExpectedSize);
      notifyOtaStatus(progress);
    }
  }
};

void setupBle() {
  BLEDevice::init(BLE_DEVICE_NAME);
  bleServer = BLEDevice::createServer();
  bleServer->setCallbacks(new ServerCallbacks());

  BLEService *imuService = bleServer->createService(IMU_SERVICE_UUID);
  imuDataChar = imuService->createCharacteristic(
    IMU_DATA_CHAR_UUID,
    BLECharacteristic::PROPERTY_NOTIFY | BLECharacteristic::PROPERTY_READ
  );
  imuDataChar->addDescriptor(new BLE2902());

  imuBackfillChar = imuService->createCharacteristic(
    IMU_BACKFILL_CHAR_UUID,
    BLECharacteristic::PROPERTY_NOTIFY | BLECharacteristic::PROPERTY_READ
  );
  imuBackfillChar->addDescriptor(new BLE2902());
  imuService->start();

  BLEService *otaService = bleServer->createService(OTA_SERVICE_UUID);
  otaControlChar = otaService->createCharacteristic(
    OTA_CONTROL_CHAR_UUID,
    BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_NOTIFY | BLECharacteristic::PROPERTY_READ
  );
  otaControlChar->addDescriptor(new BLE2902());
  otaControlChar->setCallbacks(new OtaControlCallbacks());
  otaControlChar->setValue("READY");

  BLECharacteristic *otaDataChar = otaService->createCharacteristic(
    OTA_DATA_CHAR_UUID,
    BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_WRITE_NR
  );
  otaDataChar->setCallbacks(new OtaDataCallbacks());
  otaService->start();

  BLEAdvertising *advertising = BLEDevice::getAdvertising();
  advertising->addServiceUUID(IMU_SERVICE_UUID);
  advertising->addServiceUUID(OTA_SERVICE_UUID);
  advertising->setScanResponse(true);
}

void startPairingMode(uint32_t durationMs) {
  BLEAdvertising *advertising = BLEDevice::getAdvertising();
  if (advertising == nullptr) {
    return;
  }
  pairingModeActive = true;
  pairingModeUntilMs = millis() + durationMs;
  advertising->start();
  Serial.printf("PAIRING MODE ON for %lu ms\n", (unsigned long)durationMs);
}

void stopPairingMode() {
  BLEAdvertising *advertising = BLEDevice::getAdvertising();
  if (advertising == nullptr) {
    return;
  }
  pairingModeActive = false;
  pairingModeUntilMs = 0;
  advertising->stop();
  Serial.println("PAIRING MODE OFF");
}

void processPairingMode() {
  if (!bleClientConnected && !pairingModeActive && ringUsagePercent() >= RING_PAIRING_THRESHOLD_PERCENT) {
    startPairingMode(PAIRING_WINDOW_MS);
    Serial.println("PAIRING MODE triggered by ring buffer level");
  }
  if (!pairingModeActive || bleClientConnected) {
    return;
  }
  int32_t leftMs = (int32_t)(pairingModeUntilMs - millis());
  if (leftMs <= 0) {
    stopPairingMode();
    Serial.println("PAIRING TIMEOUT");
  }
}

void pushTelemetryToRing(const TelemetryPacket &packet) {
  size_t writeIndex = 0;
  if (ringCount < TELEMETRY_RING_CAPACITY) {
    writeIndex = (ringHead + ringCount) % TELEMETRY_RING_CAPACITY;
    ringCount++;
  } else {
    writeIndex = ringHead;
    ringHead = (ringHead + 1) % TELEMETRY_RING_CAPACITY;
  }
  telemetryRing[writeIndex] = packet;
}

bool popTelemetryFromRing(TelemetryPacket &packetOut) {
  if (ringCount == 0) {
    return false;
  }
  packetOut = telemetryRing[ringHead];
  ringHead = (ringHead + 1) % TELEMETRY_RING_CAPACITY;
  ringCount--;
  return true;
}

uint8_t ringUsagePercent() {
  return (uint8_t)((ringCount * 100U) / TELEMETRY_RING_CAPACITY);
}

void processBackfill() {
  if (!bleClientConnected || !backfillInProgress || imuBackfillChar == nullptr) {
    return;
  }

  uint8_t sent = 0;
  while (sent < BACKFILL_BURST_PACKETS) {
    TelemetryPacket packet;
    if (!popTelemetryFromRing(packet)) {
      backfillInProgress = false;
      Serial.println("Backfill completed");
      break;
    }
    imuBackfillChar->setValue(reinterpret_cast<uint8_t *>(&packet), sizeof(packet));
    imuBackfillChar->notify();
    sent++;
  }
}

void setup() {
  // Инициализация Serial для передачи данных в ПК / Initialize Serial for streaming data to PC
  Serial.begin(115200);
  delay(1000);

  // Настройка I2C на пользовательских пинах / Configure I2C on custom pins
  Wire.begin(SDA_PIN, SCL_PIN);
  Wire.setClock(400000);

  if (!icm.begin_I2C(ICM20948_I2C_ADDR, &Wire)) {
    Serial.println("ICM20948 not found / ICM20948 не найден. Проверь проводку и адрес 0x68.");
    while (true) {
      delay(100);
    }
  }

  // Выбор рабочих диапазонов датчиков / Configure sensor full-scale ranges
  icm.setAccelRange(ICM20948_ACCEL_RANGE_4_G);
  icm.setGyroRange(ICM20948_GYRO_RANGE_500_DPS);
  icm.setMagDataRate(AK09916_MAG_DATARATE_100_HZ);

  setupBle();
  startPairingMode(PAIRING_WINDOW_MS);
  Serial.println("ICM20948 ready / ICM20948 готов. CSV format/Формат: ax,ay,az,gx,gy,gz,mx,my,mz");
  Serial.println("BLE telemetry + BLE OTA ready / BLE телеметрия и BLE OTA готовы");
  Serial.println("Type PAIR in Serial to reopen pairing mode / Введите PAIR в Serial для повторного включения режима сопряжения");
}

void loop() {
  if (Serial.available()) {
    String command = Serial.readStringUntil('\n');
    command.trim();
    command.toUpperCase();
    if (command == "PAIR") {
      startPairingMode(PAIRING_WINDOW_MS);
    }
  }

  processPairingMode();

  sensors_event_t accel;
  sensors_event_t gyro;
  sensors_event_t temp;
  sensors_event_t mag;

  icm.getEvent(&accel, &gyro, &temp, &mag);

  // CSV: ax,ay,az,gx,gy,gz,mx,my,mz (удобно для Python-парсинга / easy for Python parsing)
  Serial.print(accel.acceleration.x, 3); Serial.print(",");
  Serial.print(accel.acceleration.y, 3); Serial.print(",");
  Serial.print(accel.acceleration.z, 3); Serial.print(",");

  Serial.print(gyro.gyro.x, 3); Serial.print(",");
  Serial.print(gyro.gyro.y, 3); Serial.print(",");
  Serial.print(gyro.gyro.z, 3); Serial.print(",");

  Serial.print(mag.magnetic.x, 3); Serial.print(",");
  Serial.print(mag.magnetic.y, 3); Serial.print(",");
  Serial.println(mag.magnetic.z, 3);

  TelemetryPacket packet;
  packet.version = TELEMETRY_PROTOCOL_VERSION;
  packet.seq = telemetrySeq++;
  packet.values[0] = toFixed100(accel.acceleration.x);
  packet.values[1] = toFixed100(accel.acceleration.y);
  packet.values[2] = toFixed100(accel.acceleration.z);
  packet.values[3] = toFixed100(gyro.gyro.x);
  packet.values[4] = toFixed100(gyro.gyro.y);
  packet.values[5] = toFixed100(gyro.gyro.z);
  packet.values[6] = toFixed100(mag.magnetic.x);
  packet.values[7] = toFixed100(mag.magnetic.y);
  packet.values[8] = toFixed100(mag.magnetic.z);

  pushTelemetryToRing(packet);
  processBackfill();

  if (bleClientConnected && !backfillInProgress && imuDataChar != nullptr) {
    // Binary notify: 20-byte packet / Бинарный notify: пакет 20 байт
    imuDataChar->setValue(reinterpret_cast<uint8_t *>(&packet), sizeof(packet));
    imuDataChar->notify();
  }

  delay(50);
}
