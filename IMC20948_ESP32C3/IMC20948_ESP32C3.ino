#include <Wire.h>
#include <Adafruit_ICM20X.h>
#include <Adafruit_ICM20948.h>
#include <Adafruit_Sensor.h>

#define SDA_PIN 8
#define SCL_PIN 7
#define ICM20948_I2C_ADDR 0x68

Adafruit_ICM20948 icm;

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

  Serial.println("ICM20948 ready / ICM20948 готов. Format/Формат: ax,ay,az,gx,gy,gz,mx,my,mz");
}

void loop() {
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

  delay(50);
}
