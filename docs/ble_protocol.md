# BLE Protocol / BLE Протокол

## English

## 1) GATT profile

- IMU Service: `5f220001-7c7b-4c32-b11f-9ff8038f34a1`
  - IMU Data Characteristic: `5f220002-7c7b-4c32-b11f-9ff8038f34a1`
  - Properties: `Notify`, `Read`

- OTA Service: `5f220101-7c7b-4c32-b11f-9ff8038f34a1`
  - OTA Control Characteristic: `5f220102-7c7b-4c32-b11f-9ff8038f34a1`
  - Properties: `Write`, `Notify`, `Read`
  - OTA Data Characteristic: `5f220103-7c7b-4c32-b11f-9ff8038f34a1`
  - Properties: `Write`, `WriteWithoutResponse`

## 2) Telemetry packet

Fixed size: 20 bytes.

```
byte 0      : version (uint8)
byte 1      : seq (uint8)
byte 2..19  : 9 x int16 little-endian (scaled by 100)
order       : ax, ay, az, gx, gy, gz, mx, my, mz
```

Conversion: `real_value = int16_value / 100.0`.

## 3) OTA control protocol

Control commands (UTF-8 text, write to OTA control characteristic):
- `START:<size>:<crc32_hex>`
- `FINISH`
- `ABORT`

Binary firmware chunks are written to OTA data characteristic.

Device statuses (UTF-8 notify on OTA control characteristic):
- `ACK:START`
- `ACK:PROGRESS:<written>/<size>`
- `ACK:FINISH_REBOOT`
- `NACK:ALREADY_IN_PROGRESS`
- `NACK:BAD_START_FORMAT`
- `NACK:BEGIN_FAILED`
- `NACK:NO_ACTIVE_OTA`
- `NACK:OVERFLOW`
- `NACK:WRITE_FAILED`
- `NACK:SIZE_MISMATCH`
- `NACK:CRC_MISMATCH`
- `NACK:END_FAILED`
- `NACK:UNKNOWN_CMD`

## 4) Recommended OTA flow

1. Connect to device.
2. Subscribe to OTA control notifications.
3. Send `START:<size>:<crc32_hex>`.
4. Wait `ACK:START`.
5. Stream chunks to OTA data characteristic.
6. Monitor progress statuses.
7. Send `FINISH`.
8. Wait `ACK:FINISH_REBOOT` and reconnect.

---

## Русский

## 1) GATT профиль

- IMU Service: `5f220001-7c7b-4c32-b11f-9ff8038f34a1`
  - IMU Data Characteristic: `5f220002-7c7b-4c32-b11f-9ff8038f34a1`
  - Свойства: `Notify`, `Read`

- OTA Service: `5f220101-7c7b-4c32-b11f-9ff8038f34a1`
  - OTA Control Characteristic: `5f220102-7c7b-4c32-b11f-9ff8038f34a1`
  - Свойства: `Write`, `Notify`, `Read`
  - OTA Data Characteristic: `5f220103-7c7b-4c32-b11f-9ff8038f34a1`
  - Свойства: `Write`, `WriteWithoutResponse`

## 2) Пакет телеметрии

Фиксированный размер: 20 байт.

```
byte 0      : version (uint8)
byte 1      : seq (uint8)
byte 2..19  : 9 x int16 little-endian (масштаб x100)
порядок     : ax, ay, az, gx, gy, gz, mx, my, mz
```

Преобразование: `real_value = int16_value / 100.0`.

## 3) Протокол OTA control

Команды управления (UTF-8 текст, запись в OTA control characteristic):
- `START:<size>:<crc32_hex>`
- `FINISH`
- `ABORT`

Бинарные чанки прошивки отправляются в OTA data characteristic.

Статусы устройства (UTF-8 notify в OTA control characteristic):
- `ACK:START`
- `ACK:PROGRESS:<written>/<size>`
- `ACK:FINISH_REBOOT`
- `NACK:ALREADY_IN_PROGRESS`
- `NACK:BAD_START_FORMAT`
- `NACK:BEGIN_FAILED`
- `NACK:NO_ACTIVE_OTA`
- `NACK:OVERFLOW`
- `NACK:WRITE_FAILED`
- `NACK:SIZE_MISMATCH`
- `NACK:CRC_MISMATCH`
- `NACK:END_FAILED`
- `NACK:UNKNOWN_CMD`

## 4) Рекомендуемый OTA-сценарий

1. Подключиться к устройству.
2. Подписаться на OTA control notifications.
3. Отправить `START:<size>:<crc32_hex>`.
4. Дождаться `ACK:START`.
5. Передать чанки в OTA data characteristic.
6. Отслеживать статусы прогресса.
7. Отправить `FINISH`.
8. Дождаться `ACK:FINISH_REBOOT` и переподключиться.
