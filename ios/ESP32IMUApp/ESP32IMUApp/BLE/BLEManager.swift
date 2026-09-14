import Foundation
import CoreBluetooth

enum TelemetryStreamState: String {
    case idle = "Idle"
    case reconnecting = "Reconnecting..."
    case backfill = "Backfill..."
    case live = "Live"
}

@MainActor
final class BLEManager: NSObject, ObservableObject {
    @Published var isBluetoothReady = false
    @Published var discovered: [BLEPeripheralInfo] = []
    @Published var isConnected = false
    @Published var connectionName = "-"
    @Published var connectedPeripheralId: UUID?
    @Published var imuSamples: [IMUSample] = []
    @Published var telemetryStreamState: TelemetryStreamState = .idle
    @Published var otaStatus = "IDLE"
    @Published var otaProgress: Double = 0.0

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var dataByPeripheral: [UUID: BLEPeripheralInfo] = [:]
    private var connectedPeripheral: CBPeripheral?

    private var imuDataCharacteristic: CBCharacteristic?
    private var imuBackfillCharacteristic: CBCharacteristic?
    private var otaControlCharacteristic: CBCharacteristic?
    private var otaDataCharacteristic: CBCharacteristic?

    private var otaFileData: Data?
    private var otaExpectedCRC32: UInt32 = 0
    private var otaExpectedSize: Int = 0
    private var otaChunkSize = 160
    private var otaOffset = 0
    private var otaSending = false
    private var lastStatusNotify = ""
    private var lastTelemetryPayload: Data?
    private var lastTelemetryPayloadTs = Date.distantPast

    private var knownDeviceIds: Set<UUID> = []
    private var lastConnectedDeviceId: UUID?
    private var reconnectTask: Task<Void, Never>?
    private var reconnectAttempt = 0
    private var userInitiatedDisconnect = false
    private let reconnectDelaysSec: [Double] = [2, 5, 10]
    private let knownDevicesDefaultsKey = "esp32.imu.knownDevices"
    private var lastBackfillPacketTs = Date.distantPast

    private let sampleWindow: TimeInterval = 30.0

    override init() {
        super.init()
        knownDeviceIds = loadKnownDeviceIds()
        central = CBCentralManager(delegate: self, queue: nil)
    }

    func startScan(resetDiscovered: Bool = true) {
        guard central.state == .poweredOn else { return }
        if resetDiscovered {
            discovered.removeAll()
            peripherals.removeAll()
            dataByPeripheral.removeAll()
        }

        let services = [CBUUID(string: BLEConstants.imuService), CBUUID(string: BLEConstants.otaService)]
        central.scanForPeripherals(withServices: services, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() {
        central.stopScan()
    }

    func connect(_ info: BLEPeripheralInfo) {
        guard let peripheral = peripherals[info.id] else { return }
        userInitiatedDisconnect = false
        cancelReconnect()
        telemetryStreamState = .reconnecting
        connectedPeripheralId = info.id
        central.connect(peripheral, options: nil)
    }

    func disconnect() {
        userInitiatedDisconnect = true
        cancelReconnect()
        telemetryStreamState = .idle
        guard let p = connectedPeripheral else { return }
        central.cancelPeripheralConnection(p)
    }

    func startOTA(fileData: Data) {
        guard isConnected, let ctrl = otaControlCharacteristic else {
            otaStatus = "ERROR: no OTA control characteristic"
            return
        }
        guard !fileData.isEmpty else {
            otaStatus = "ERROR: empty file"
            return
        }

        otaFileData = fileData
        otaExpectedSize = fileData.count
        otaExpectedCRC32 = fileData.crc32()
        otaOffset = 0
        otaProgress = 0
        otaSending = false
        lastStatusNotify = ""

        let startCmd = String(format: "START:%d:%08X", otaExpectedSize, otaExpectedCRC32)
        writeControl(startCmd, characteristic: ctrl)
        otaStatus = "START sent"
    }

    func abortOTA() {
        otaSending = false
        if let ctrl = otaControlCharacteristic {
            writeControl("ABORT", characteristic: ctrl)
        }
    }

    private func sendNextOTAChunk() {
        guard otaSending,
              let peripheral = connectedPeripheral,
              let dataChar = otaDataCharacteristic,
              let fileData = otaFileData else { return }

        if otaOffset >= fileData.count {
            if let ctrl = otaControlCharacteristic {
                writeControl("FINISH", characteristic: ctrl)
            }
            otaSending = false
            return
        }

        let end = min(otaOffset + otaChunkSize, fileData.count)
        let chunk = fileData.subdata(in: otaOffset..<end)
        peripheral.writeValue(chunk, for: dataChar, type: .withoutResponse)
        otaOffset = end
        otaProgress = Double(otaOffset) / Double(fileData.count)

        if peripheral.canSendWriteWithoutResponse {
            sendNextOTAChunk()
        }
    }

    private func handleOTAStatus(_ status: String) {
        otaStatus = status
        lastStatusNotify = status

        if status == "ACK:START" {
            otaSending = true
            sendNextOTAChunk()
            return
        }

        if status.starts(with: "ACK:PROGRESS:") {
            // Continue streaming chunks while firmware sends progress acknowledgments.
            // Продолжаем отправку чанков при получении подтверждений прогресса.
            if otaSending {
                sendNextOTAChunk()
            }
            return
        }

        if status == "ACK:FINISH_REBOOT" {
            otaSending = false
            otaProgress = 1.0
            return
        }

        if status.starts(with: "NACK:") {
            otaSending = false
        }
    }

    private func writeControl(_ value: String, characteristic: CBCharacteristic) {
        guard let peripheral = connectedPeripheral else { return }
        let payload = Data(value.utf8)
        peripheral.writeValue(payload, for: characteristic, type: .withResponse)
    }

    private func parseTelemetryPacket(_ data: Data) -> IMUSample? {
        // Firmware packet is 20 bytes:
        // version(1), seq(1), 9 x int16 (scaled by 100)
        // Пакет прошивки 20 байт:
        // version(1), seq(1), 9 x int16 (масштаб 100)
        guard data.count == 20 else { return nil }
        let bytes = [UInt8](data)
        guard bytes[0] == 1 else { return nil }

        func int16LE(_ idx: Int) -> Int16 {
            let lo = UInt16(bytes[idx])
            let hi = UInt16(bytes[idx + 1]) << 8
            return Int16(bitPattern: lo | hi)
        }

        let values = stride(from: 2, to: 20, by: 2).map { Double(int16LE($0)) / 100.0 }
        guard values.count == 9 else { return nil }
        return IMUSample(
            timestamp: Date(),
            ax: values[0], ay: values[1], az: values[2],
            gx: values[3], gy: values[4], gz: values[5],
            mx: values[6], my: values[7], mz: values[8]
        )
    }

    private func appendSample(_ sample: IMUSample, payload: Data) {
        // Defensive dedupe for repeated packets around reconnect boundary.
        if payload == lastTelemetryPayload,
           Date().timeIntervalSince(lastTelemetryPayloadTs) < 0.2 {
            return
        }
        lastTelemetryPayload = payload
        lastTelemetryPayloadTs = Date()

        imuSamples.append(sample)
        let cutoff = Date().addingTimeInterval(-sampleWindow)
        imuSamples.removeAll { $0.timestamp < cutoff }
    }

    private func reconnectCandidates() -> [UUID] {
        var result: [UUID] = []
        if let lastConnectedDeviceId {
            result.append(lastConnectedDeviceId)
        }
        for id in knownDeviceIds where id != lastConnectedDeviceId {
            result.append(id)
        }
        return result
    }

    private func tryConnectKnownDiscoveredDevice() {
        let candidateSet = Set(reconnectCandidates())
        guard !candidateSet.isEmpty else { return }
        guard let target = discovered.first(where: { candidateSet.contains($0.id) }) else { return }
        guard let peripheral = peripherals[target.id], peripheral.state == .disconnected else { return }
        connectedPeripheralId = target.id
        central.connect(peripheral, options: nil)
    }

    private func scheduleReconnect() {
        guard central.state == .poweredOn else { return }
        guard !reconnectCandidates().isEmpty else { return }
        cancelReconnect()
        telemetryStreamState = .reconnecting
        reconnectAttempt = 0
        reconnectTask = Task { [weak self] in
            while let self, !Task.isCancelled, !self.isConnected {
                await MainActor.run {
                    self.startScan(resetDiscovered: false)
                    self.tryConnectKnownDiscoveredDevice()
                }
                let delaySec = reconnectDelaysSec[reconnectAttempt % reconnectDelaysSec.count]
                reconnectAttempt += 1
                try? await Task.sleep(nanoseconds: UInt64(delaySec * 1_000_000_000))
            }
        }
    }

    private func cancelReconnect() {
        reconnectTask?.cancel()
        reconnectTask = nil
        reconnectAttempt = 0
    }

    private func refreshStreamModeAfterBackfill() {
        guard isConnected else { return }
        let elapsed = Date().timeIntervalSince(lastBackfillPacketTs)
        if elapsed > 1.0 {
            telemetryStreamState = .live
        }
    }

    private func loadKnownDeviceIds() -> Set<UUID> {
        let raw = UserDefaults.standard.stringArray(forKey: knownDevicesDefaultsKey) ?? []
        return Set(raw.compactMap(UUID.init(uuidString:)))
    }

    private func saveKnownDeviceIds() {
        let raw = knownDeviceIds.map(\.uuidString).sorted()
        UserDefaults.standard.set(raw, forKey: knownDevicesDefaultsKey)
    }
}

extension BLEManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Task { @MainActor in
            self.isBluetoothReady = (central.state == .poweredOn)
            if central.state != .poweredOn {
                self.discovered.removeAll()
                self.connectedPeripheralId = nil
                self.cancelReconnect()
                self.telemetryStreamState = .idle
            } else if !self.isConnected {
                self.scheduleReconnect()
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any],
                                    rssi RSSI: NSNumber) {
        Task { @MainActor in
            let id = peripheral.identifier
            let name = peripheral.name ?? "ESP32C3-IMU"
            self.peripherals[id] = peripheral
            self.dataByPeripheral[id] = BLEPeripheralInfo(id: id, name: name, rssi: RSSI.intValue)
            self.discovered = Array(self.dataByPeripheral.values).sorted(by: { $0.rssi > $1.rssi })
            self.tryConnectKnownDiscoveredDevice()
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        Task { @MainActor in
            self.connectedPeripheral = peripheral
            peripheral.delegate = self
            self.cancelReconnect()
            self.userInitiatedDisconnect = false
            self.connectedPeripheralId = peripheral.identifier
            self.lastConnectedDeviceId = peripheral.identifier
            self.knownDeviceIds.insert(peripheral.identifier)
            self.saveKnownDeviceIds()
            self.connectionName = peripheral.name ?? "ESP32C3-IMU"
            self.isConnected = true
            self.telemetryStreamState = .live
            self.central.stopScan()
            peripheral.discoverServices([
                CBUUID(string: BLEConstants.imuService),
                CBUUID(string: BLEConstants.otaService),
            ])
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager,
                                    didDisconnectPeripheral peripheral: CBPeripheral,
                                    error: Error?) {
        Task { @MainActor in
            self.isConnected = false
            self.connectionName = "-"
            self.connectedPeripheralId = nil
            self.imuDataCharacteristic = nil
            self.imuBackfillCharacteristic = nil
            self.otaControlCharacteristic = nil
            self.otaDataCharacteristic = nil
            self.otaSending = false
            self.otaStatus = error == nil ? "DISCONNECTED" : "DISCONNECTED: \(error!.localizedDescription)"
            self.connectedPeripheral = nil
            if !self.userInitiatedDisconnect {
                self.scheduleReconnect()
            } else {
                self.telemetryStreamState = .idle
            }
            self.userInitiatedDisconnect = false
        }
    }
}

extension BLEManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else { return }
        for svc in services {
            peripheral.discoverCharacteristics(nil, for: svc)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didDiscoverCharacteristicsFor service: CBService,
                                error: Error?) {
        guard error == nil, let chars = service.characteristics else { return }
        Task { @MainActor in
            for characteristic in chars {
                let uuid = characteristic.uuid.uuidString.lowercased()
                if uuid == BLEConstants.imuDataChar {
                    self.imuDataCharacteristic = characteristic
                    peripheral.setNotifyValue(true, for: characteristic)
                } else if uuid == BLEConstants.imuBackfillChar {
                    self.imuBackfillCharacteristic = characteristic
                    peripheral.setNotifyValue(true, for: characteristic)
                } else if uuid == BLEConstants.otaControlChar {
                    self.otaControlCharacteristic = characteristic
                    peripheral.setNotifyValue(true, for: characteristic)
                } else if uuid == BLEConstants.otaDataChar {
                    self.otaDataCharacteristic = characteristic
                }
            }
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral,
                                didUpdateValueFor characteristic: CBCharacteristic,
                                error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        Task { @MainActor in
            let uuid = characteristic.uuid.uuidString.lowercased()
            if uuid == BLEConstants.imuDataChar || uuid == BLEConstants.imuBackfillChar {
                if let sample = self.parseTelemetryPacket(data) {
                    self.appendSample(sample, payload: data)
                }
                if uuid == BLEConstants.imuBackfillChar {
                    self.telemetryStreamState = .backfill
                    self.lastBackfillPacketTs = Date()
                } else if self.telemetryStreamState != .backfill {
                    self.telemetryStreamState = .live
                } else {
                    self.refreshStreamModeAfterBackfill()
                }
            } else if uuid == BLEConstants.otaControlChar {
                let text = String(data: data, encoding: .utf8) ?? "<binary-status>"
                self.handleOTAStatus(text)
            }
        }
    }

    nonisolated func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        Task { @MainActor in
            if self.otaSending {
                self.sendNextOTAChunk()
            }
        }
    }
}

private extension Data {
    func crc32() -> UInt32 {
        var crc: UInt32 = 0x00000000
        for byte in self {
            crc = crc ^ UInt32(byte)
            for _ in 0..<8 {
                let mask = (crc & 1) == 1 ? UInt32.max : 0
                crc = (crc >> 1) ^ (0xEDB88320 & mask)
            }
        }
        return crc
    }
}
