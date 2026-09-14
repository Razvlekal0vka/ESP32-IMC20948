# Changelog / История изменений

All notable changes to this project are documented in this file.  
Все важные изменения проекта фиксируются в этом файле.

## [2.0.0] - 2026-03-04

### Added / Добавлено
- ESP32-C3 firmware now supports BLE telemetry and BLE OTA update flow (`START/CHUNK/FINISH/ABORT` with ACK/NACK statuses).
- Binary 20-byte telemetry packet for IMU data over BLE notify.
- iOS SwiftUI/CoreBluetooth source code for device scan/connect, real-time telemetry display, and OTA `.bin` upload.
- BLE protocol specification in `docs/ble_protocol.md` (RU/EN).

### Changed / Изменено
- README updated for BLE architecture, OTA flow, and iOS integration.
- `.gitignore` extended for iOS/Xcode artifacts.
- Project version bumped to `2.0.0`.

## [1.0.0] - 2026-03-04

### Added / Добавлено
- Initial ESP32-C3 firmware for ICM20948 over I2C (`SDA=8`, `SCL=7`, `0x68`).
- Initial Python real-time plotter for accel/gyro/mag from Serial with a 30-second rolling window.
- Repository metadata and release files: `README.md`, `CHANGELOG.md`, `VERSION`, `requirements.txt`, `.gitignore`, `LICENSE`.
- Bilingual (RU/EN) code comments and user-facing descriptions.
