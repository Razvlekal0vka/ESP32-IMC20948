import SwiftUI

struct DeviceListView: View {
    let devices: [BLEPeripheralInfo]
    let connectedDeviceID: UUID?
    let onConnect: (BLEPeripheralInfo) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Devices / Устройства")
                    .font(.headline)
                Spacer()
                Text("\(devices.count)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.blue.opacity(0.14))
                    .clipShape(Capsule())
            }

            if devices.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Text("No BLE devices found yet")
                        .font(.subheadline.weight(.semibold))
                    Text("Tap Scan to search nearby ESP32")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(devices) { device in
                            deviceRow(for: device)
                        }
                    }
                }
                .frame(maxHeight: 240)
            }
        }
    }

    @ViewBuilder
    private func deviceRow(for device: BLEPeripheralInfo) -> some View {
        let isConnected = connectedDeviceID == device.id

        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(device.name)
                    .font(.subheadline.weight(.semibold))

                Text(device.id.uuidString)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Circle()
                        .fill(signalColor(for: device.rssi))
                        .frame(width: 8, height: 8)
                    Text("RSSI \(device.rssi)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            if isConnected {
                Label("Connected", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            } else {
                Button("Connect") {
                    onConnect(device)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(10)
        .background(Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func signalColor(for rssi: Int) -> Color {
        switch rssi {
        case -55...0: return .green
        case -75 ..< -55: return .yellow
        default: return .orange
        }
    }
}
