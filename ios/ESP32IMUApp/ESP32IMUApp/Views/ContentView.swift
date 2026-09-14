import SwiftUI

struct ContentView: View {
    @StateObject private var ble = BLEManager()

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                ScrollView {
                    LazyVStack(spacing: 16) {
                        statusCard

                        TelemetryView(samples: ble.imuSamples, streamState: ble.telemetryStreamState)
                            .sectionCardStyle()

                        OTAView(ble: ble)
                            .sectionCardStyle()

                        Spacer(minLength: 12)

                        controlsCard

                        DeviceListView(
                            devices: ble.discovered,
                            connectedDeviceID: ble.connectedPeripheralId,
                            onConnect: { device in
                                ble.connect(device)
                            }
                        )
                        .sectionCardStyle()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(minHeight: geo.size.height, alignment: .top)
                }
                .scrollIndicators(.hidden)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("ESP32 IMU")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                StatusPill(
                    title: "Bluetooth",
                    value: ble.isBluetoothReady ? "ON" : "OFF",
                    color: ble.isBluetoothReady ? .green : .orange
                )
                StatusPill(
                    title: "Connection",
                    value: ble.isConnected ? "Connected" : "Disconnected",
                    color: ble.isConnected ? .green : .secondary
                )
            }

            Text("Device / Устройство: \(ble.connectionName)")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .sectionCardStyle()
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Controls / Управление")
                .font(.headline)

            HStack(spacing: 10) {
                Button("Scan / Сканировать") { ble.startScan() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!ble.isBluetoothReady)

                Button("Stop / Стоп") { ble.stopScan() }
                    .buttonStyle(.bordered)

                Button("Disconnect") { ble.disconnect() }
                    .buttonStyle(.bordered)
                    .disabled(!ble.isConnected)
            }
            .font(.subheadline.weight(.semibold))
        }
        .sectionCardStyle()
    }
}

private struct StatusPill: View {
    let title: String
    let value: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(color.opacity(0.11))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private extension View {
    func sectionCardStyle() -> some View {
        self
            .padding(12)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
