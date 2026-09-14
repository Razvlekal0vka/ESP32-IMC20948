# ESP32-ICM20948 BLE + OTA

## English

This project reads data from **ICM20948** on **ESP32-C3 Super Mini** and supports:
- Serial streaming for debugging and Python plotting.
- BLE telemetry streaming (binary packet, 20 bytes).
- BLE OTA firmware update from iOS app.

### Hardware setup
- Board: ESP32-C3 Super Mini
- Sensor: ICM20948
- I2C pins:
  - `SDA_PIN = 8`
  - `SCL_PIN = 7`
- I2C address: `0x68`

### BLE services
- IMU Service: `5f220001-7c7b-4c32-b11f-9ff8038f34a1`
  - IMU Data Char (Notify/Read): `5f220002-7c7b-4c32-b11f-9ff8038f34a1`
- OTA Service: `5f220101-7c7b-4c32-b11f-9ff8038f34a1`
  - OTA Control Char (Write/Notify/Read): `5f220102-7c7b-4c32-b11f-9ff8038f34a1`
  - OTA Data Char (Write/WriteWithoutResponse): `5f220103-7c7b-4c32-b11f-9ff8038f34a1`

### Telemetry packet format (20 bytes)
- `version: uint8`
- `seq: uint8`
- `values[9]: int16` (scaled by 100)
- Order: `ax, ay, az, gx, gy, gz, mx, my, mz`

### OTA command flow
1. `START:<size>:<crc32_hex>`
2. Send binary chunks to OTA data characteristic.
3. `FINISH`
4. Device validates size/CRC and reboots on success.

Device sends status strings via OTA control notify:
- `ACK:START`
- `ACK:PROGRESS:<written>/<size>`
- `ACK:FINISH_REBOOT`
- `NACK:*`

### Project structure
- `IMC20948_ESP32C3/IMC20948_ESP32C3.ino` - ESP32 firmware (IMU + BLE + OTA)
- `serial_plotter.py` - Python Serial plotter (legacy/debug)
- `ios/ESP32IMUApp/ESP32IMUApp/` - iOS SwiftUI/CoreBluetooth source code
- `ios/ESP32IMUApp/README.md` - iOS setup steps
- `docs/ble_protocol.md` - BLE protocol spec (RU/EN)
- `requirements.txt` - Python dependencies

### Quick start
1. Install Arduino libraries:
   - `Adafruit ICM20X`
   - `Adafruit Unified Sensor`
2. Upload `IMC20948_ESP32C3/IMC20948_ESP32C3.ino` by USB once.
3. Optional Serial chart:
   - `pip install -r requirements.txt`
   - `python serial_plotter.py --port <PORT> --baud 115200`
4. Build iOS app from `ios/ESP32IMUApp/` and connect via BLE.

---

## Русский

Проект считывает данные с **ICM20948** на **ESP32-C3 Super Mini** и поддерживает:
- поток данных по Serial для отладки и Python-графиков;
- BLE телеметрию (бинарный пакет, 20 байт);
- BLE OTA-перепрошивку из iOS-приложения.

### Подключение железа
- Плата: ESP32-C3 Super Mini
- Датчик: ICM20948
- Пины I2C:
  - `SDA_PIN = 8`
  - `SCL_PIN = 7`
- I2C-адрес: `0x68`

### BLE сервисы
- IMU Service: `5f220001-7c7b-4c32-b11f-9ff8038f34a1`
  - IMU Data Char (Notify/Read): `5f220002-7c7b-4c32-b11f-9ff8038f34a1`
- OTA Service: `5f220101-7c7b-4c32-b11f-9ff8038f34a1`
  - OTA Control Char (Write/Notify/Read): `5f220102-7c7b-4c32-b11f-9ff8038f34a1`
  - OTA Data Char (Write/WriteWithoutResponse): `5f220103-7c7b-4c32-b11f-9ff8038f34a1`

### Формат пакета телеметрии (20 байт)
- `version: uint8`
- `seq: uint8`
- `values[9]: int16` (масштаб x100)
- Порядок: `ax, ay, az, gx, gy, gz, mx, my, mz`

### Поток OTA-команд
1. `START:<size>:<crc32_hex>`
2. Передача бинарных чанков в OTA data characteristic.
3. `FINISH`
4. Устройство проверяет размер/CRC и перезагружается при успехе.

Статусы OTA приходят через notify control characteristic:
- `ACK:START`
- `ACK:PROGRESS:<written>/<size>`
- `ACK:FINISH_REBOOT`
- `NACK:*`

### Структура проекта
- `IMC20948_ESP32C3/IMC20948_ESP32C3.ino` - прошивка ESP32 (IMU + BLE + OTA)
- `serial_plotter.py` - Python-график по Serial (legacy/debug)
- `ios/ESP32IMUApp/ESP32IMUApp/` - исходники iOS SwiftUI/CoreBluetooth
- `ios/ESP32IMUApp/README.md` - шаги сборки iOS-приложения
- `docs/ble_protocol.md` - спецификация BLE-протокола (RU/EN)
- `requirements.txt` - зависимости Python

### Быстрый старт
1. Установить библиотеки Arduino:
   - `Adafruit ICM20X`
   - `Adafruit Unified Sensor`
2. Один раз прошить `IMC20948_ESP32C3/IMC20948_ESP32C3.ino` по USB.
3. Опционально график по Serial:
   - `pip install -r requirements.txt`
   - `python serial_plotter.py --port <PORT> --baud 115200`
4. Собрать iOS-приложение из `ios/ESP32IMUApp/` и подключиться по BLE.
