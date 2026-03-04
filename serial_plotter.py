import argparse
import sys
import time
from collections import deque
from threading import Lock, Thread

import matplotlib.pyplot as plt
from matplotlib.animation import FuncAnimation
import serial


# Окно отображения последних N секунд / Display window for last N seconds
WINDOW_SECONDS = 30.0


class DataBuffer:
    def __init__(self, window_seconds: float):
        self.window_seconds = window_seconds
        self.t = deque()
        self.ax = deque()
        self.ay = deque()
        self.az = deque()
        self.gx = deque()
        self.gy = deque()
        self.gz = deque()
        self.mx = deque()
        self.my = deque()
        self.mz = deque()
        self.lock = Lock()

    def append(self, timestamp, values):
        with self.lock:
            self.t.append(timestamp)
            self.ax.append(values[0])
            self.ay.append(values[1])
            self.az.append(values[2])
            self.gx.append(values[3])
            self.gy.append(values[4])
            self.gz.append(values[5])
            self.mx.append(values[6])
            self.my.append(values[7])
            self.mz.append(values[8])
            self._trim_locked()

    def _trim_locked(self):
        # Храним только последние window_seconds / Keep only the last window_seconds
        if not self.t:
            return
        limit = self.t[-1] - self.window_seconds
        while self.t and self.t[0] < limit:
            self.t.popleft()
            self.ax.popleft()
            self.ay.popleft()
            self.az.popleft()
            self.gx.popleft()
            self.gy.popleft()
            self.gz.popleft()
            self.mx.popleft()
            self.my.popleft()
            self.mz.popleft()

    def snapshot(self):
        with self.lock:
            return {
                "t": list(self.t),
                "ax": list(self.ax),
                "ay": list(self.ay),
                "az": list(self.az),
                "gx": list(self.gx),
                "gy": list(self.gy),
                "gz": list(self.gz),
                "mx": list(self.mx),
                "my": list(self.my),
                "mz": list(self.mz),
            }


def parse_csv_line(line: str):
    # Ожидается 9 чисел: ax,ay,az,gx,gy,gz,mx,my,mz / Expected 9 values
    parts = line.strip().split(",")
    if len(parts) != 9:
        return None
    try:
        return [float(p) for p in parts]
    except ValueError:
        return None


def serial_reader(port, baudrate, buffer_obj: DataBuffer):
    try:
        with serial.Serial(port, baudrate=baudrate, timeout=1) as ser:
            start = time.monotonic()
            while True:
                raw = ser.readline()
                if not raw:
                    continue
                line = raw.decode("utf-8", errors="ignore").strip()
                values = parse_csv_line(line)
                if values is None:
                    continue
                t = time.monotonic() - start
                buffer_obj.append(t, values)
    except serial.SerialException as exc:
        print(f"Serial error / Ошибка Serial: {exc}", file=sys.stderr)
        sys.exit(1)


def update_plot(_frame, buffer_obj: DataBuffer, axes, lines):
    data = buffer_obj.snapshot()
    t = data["t"]
    if not t:
        return lines

    accel_lines = lines["accel"]
    gyro_lines = lines["gyro"]
    mag_lines = lines["mag"]

    accel_lines[0].set_data(t, data["ax"])
    accel_lines[1].set_data(t, data["ay"])
    accel_lines[2].set_data(t, data["az"])

    gyro_lines[0].set_data(t, data["gx"])
    gyro_lines[1].set_data(t, data["gy"])
    gyro_lines[2].set_data(t, data["gz"])

    mag_lines[0].set_data(t, data["mx"])
    mag_lines[1].set_data(t, data["my"])
    mag_lines[2].set_data(t, data["mz"])

    x_min = max(0.0, t[-1] - WINDOW_SECONDS)
    x_max = x_min + WINDOW_SECONDS

    for ax in axes:
        ax.set_xlim(x_min, x_max)
        ax.relim()
        ax.autoscale_view(scalex=False, scaley=True)

    return (
        accel_lines[0],
        accel_lines[1],
        accel_lines[2],
        gyro_lines[0],
        gyro_lines[1],
        gyro_lines[2],
        mag_lines[0],
        mag_lines[1],
        mag_lines[2],
    )


def main():
    parser = argparse.ArgumentParser(
        description="Realtime/Реальное время: ICM20948 (accel/gyro/mag) from/из Serial."
    )
    parser.add_argument(
        "--port",
        required=True,
        help="Serial port / COM-порт, e.g./например COM3 или/or /dev/cu.usbserial-0001",
    )
    parser.add_argument(
        "--baud",
        type=int,
        default=115200,
        help="Baud rate / Скорость порта (default/по умолчанию 115200)",
    )
    args = parser.parse_args()

    buffer_obj = DataBuffer(window_seconds=WINDOW_SECONDS)

    reader_thread = Thread(
        target=serial_reader,
        args=(args.port, args.baud, buffer_obj),
        daemon=True,
    )
    # Чтение Serial в отдельном потоке / Read Serial in a dedicated background thread
    reader_thread.start()

    fig, (ax_accel, ax_gyro, ax_mag) = plt.subplots(3, 1, figsize=(12, 8), sharex=True)
    fig.suptitle("ICM20948: последние 30 секунд")

    la_x, = ax_accel.plot([], [], label="ax")
    la_y, = ax_accel.plot([], [], label="ay")
    la_z, = ax_accel.plot([], [], label="az")
    ax_accel.set_ylabel("Accel (m/s^2)")
    ax_accel.legend(loc="upper left")
    ax_accel.grid(True)

    lg_x, = ax_gyro.plot([], [], label="gx")
    lg_y, = ax_gyro.plot([], [], label="gy")
    lg_z, = ax_gyro.plot([], [], label="gz")
    ax_gyro.set_ylabel("Gyro (rad/s)")
    ax_gyro.legend(loc="upper left")
    ax_gyro.grid(True)

    lm_x, = ax_mag.plot([], [], label="mx")
    lm_y, = ax_mag.plot([], [], label="my")
    lm_z, = ax_mag.plot([], [], label="mz")
    ax_mag.set_ylabel("Mag (uT)")
    ax_mag.set_xlabel("Time (s)")
    ax_mag.legend(loc="upper left")
    ax_mag.grid(True)

    axes = (ax_accel, ax_gyro, ax_mag)
    lines = {
        "accel": (la_x, la_y, la_z),
        "gyro": (lg_x, lg_y, lg_z),
        "mag": (lm_x, lm_y, lm_z),
    }

    anim = FuncAnimation(
        fig,
        update_plot,
        fargs=(buffer_obj, axes, lines),
        interval=50,
        blit=False,
        cache_frame_data=False,
    )

    plt.tight_layout()
    plt.show()


if __name__ == "__main__":
    main()
