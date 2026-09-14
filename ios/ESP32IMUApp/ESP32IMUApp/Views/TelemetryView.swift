import SwiftUI

struct TelemetryView: View {
    let samples: [IMUSample]
    let streamState: TelemetryStreamState
    private let axisXColor = Color(red: 0.96, green: 0.59, blue: 0.63)
    private let axisYColor = Color(red: 0.55, green: 0.78, blue: 0.67)
    private let axisZColor = Color(red: 0.56, green: 0.70, blue: 0.93)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Telemetry / Телеметрия")
                    .font(.headline)
                Spacer()
                HStack(spacing: 8) {
                    StreamStateBadge(state: streamState)
                    Text(samples.isEmpty ? "No data" : "\(samples.count) samples")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if samples.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                    Text("Данные ещё не поступают")
                        .font(.subheadline.weight(.semibold))
                    Text("Подключитесь к устройству и дождитесь BLE-пакетов")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            } else {
                chart(title: "Accel / Акселерометр", keyPathX: \.ax, keyPathY: \.ay, keyPathZ: \.az)
                chart(title: "Gyro / Гироскоп", keyPathX: \.gx, keyPathY: \.gy, keyPathZ: \.gz)
                chart(title: "Mag / Магнитометр", keyPathX: \.mx, keyPathY: \.my, keyPathZ: \.mz)
            }
        }
    }

    private func chart(
        title: String,
        keyPathX: KeyPath<IMUSample, Double>,
        keyPathY: KeyPath<IMUSample, Double>,
        keyPathZ: KeyPath<IMUSample, Double>
    ) -> some View {
        let xValues = samples.map { $0[keyPath: keyPathX] }
        let yValues = samples.map { $0[keyPath: keyPathY] }
        let zValues = samples.map { $0[keyPath: keyPathZ] }

        return VStack(alignment: .leading) {
            HStack {
                Text(title).font(.subheadline.weight(.semibold))
                Spacer()
                HStack(spacing: 8) {
                    LegendDot(name: "X", color: axisXColor)
                    LegendDot(name: "Y", color: axisYColor)
                    LegendDot(name: "Z", color: axisZColor)
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                    .frame(height: 144)

                VStack(spacing: 0) {
                    MiniLineChart(values: xValues, color: axisXColor)
                    MiniLineChart(values: yValues, color: axisYColor)
                    MiniLineChart(values: zValues, color: axisZColor)
                }
                .frame(height: 144)
            }

            HStack(spacing: 12) {
                ValueBadge(name: "X", value: xValues.last ?? 0, color: axisXColor)
                ValueBadge(name: "Y", value: yValues.last ?? 0, color: axisYColor)
                ValueBadge(name: "Z", value: zValues.last ?? 0, color: axisZColor)
            }
            .font(.caption)
        }
        .padding(10)
        .background(Color(.tertiarySystemGroupedBackground))
        .cornerRadius(10)
    }
}

private struct StreamStateBadge: View {
    let state: TelemetryStreamState
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 5) {
            if state == .reconnecting {
                Circle()
                    .fill(badgeColor)
                    .frame(width: 6, height: 6)
                    .opacity(pulse ? 0.25 : 1.0)
                    .onAppear {
                        pulse = false
                        withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) {
                            pulse = true
                        }
                    }
            }
            Text(state.rawValue)
                .font(.caption2.weight(.semibold))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(badgeColor.opacity(0.16))
        .foregroundStyle(badgeColor)
        .clipShape(Capsule())
    }

    private var badgeColor: Color {
        switch state {
        case .idle: return .secondary
        case .reconnecting: return .orange
        case .backfill: return .purple
        case .live: return .green
        }
    }
}

private struct LegendDot: View {
    let name: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(name)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

private struct MiniLineChart: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            Path { path in
                guard values.count > 1 else { return }

                let minV = values.min() ?? 0
                let maxV = values.max() ?? 1
                let range = max(maxV - minV, 0.001)

                for (idx, value) in values.enumerated() {
                    let x = geo.size.width * CGFloat(idx) / CGFloat(values.count - 1)
                    let yNorm = (value - minV) / range
                    let y = geo.size.height * (1.0 - CGFloat(yNorm))
                    if idx == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
            }
            .stroke(color, lineWidth: 1.5)
        }
    }
}

private struct ValueBadge: View {
    let name: String
    let value: Double
    let color: Color

    var body: some View {
        Text("\(name): \(value, specifier: "%.2f")")
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .cornerRadius(6)
    }
}
