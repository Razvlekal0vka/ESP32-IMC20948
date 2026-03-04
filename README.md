# ESP32-ICM20948 Serial Visualizer

## English

This project reads sensor data from **ICM20948** connected to **ESP32-C3 Super Mini** via I2C and streams it to a computer over Serial.  
A Python script then displays continuously updating time-series plots for the last 30 seconds.

### Hardware setup
- Board: ESP32-C3 Super Mini
- Sensor: ICM20948
- I2C pins:
  - `SDA_PIN = 8`
  - `SCL_PIN = 7`
- I2C address: `0x68`

### Firmware output format
CSV line over Serial (`115200` baud):
`ax,ay,az,gx,gy,gz,mx,my,mz`

### Project structure
- `IMC20948_ESP32C3/IMC20948_ESP32C3.ino` - Arduino firmware
- `serial_plotter.py` - Python real-time plotter
- `requirements.txt` - Python dependencies
- `CHANGELOG.md` - release history
- `VERSION` - current version
- `LICENSE` - project license

### Quick start
1. Install Arduino libraries:
   - `Adafruit ICM20X`
   - `Adafruit Unified Sensor`
2. Upload `IMC20948_ESP32C3/IMC20948_ESP32C3.ino` to the board.
3. Install Python dependencies:
   - `pip install -r requirements.txt`
4. Run plotter:
   - `python serial_plotter.py --port /dev/cu.usbmodem11101 --baud 115200`
   - Replace port with your actual Serial port.

---

## Русский

Этот проект считывает данные с **ICM20948**, подключенного к **ESP32-C3 Super Mini** по I2C, и передает их на ПК через Serial.  
Python-скрипт строит постоянно обновляемые графики временных рядов за последние 30 секунд.

### Подключение
- Плата: ESP32-C3 Super Mini
- Датчик: ICM20948
- Пины I2C:
  - `SDA_PIN = 8`
  - `SCL_PIN = 7`
- I2C-адрес: `0x68`

### Формат данных прошивки
Строка CSV в Serial (`115200` бод):
`ax,ay,az,gx,gy,gz,mx,my,mz`

### Структура проекта
- `IMC20948_ESP32C3/IMC20948_ESP32C3.ino` - прошивка Arduino
- `serial_plotter.py` - Python-визуализация в реальном времени
- `requirements.txt` - зависимости Python
- `CHANGELOG.md` - история релизов
- `VERSION` - текущая версия
- `LICENSE` - лицензия проекта

### Быстрый старт
1. Установить библиотеки Arduino:
   - `Adafruit ICM20X`
   - `Adafruit Unified Sensor`
2. Загрузить `IMC20948_ESP32C3/IMC20948_ESP32C3.ino` на плату.
3. Установить зависимости Python:
   - `pip install -r requirements.txt`
4. Запустить визуализацию:
   - `python serial_plotter.py --port /dev/cu.usbmodem11101 --baud 115200`
   - Подставь свой порт в `--port`.
