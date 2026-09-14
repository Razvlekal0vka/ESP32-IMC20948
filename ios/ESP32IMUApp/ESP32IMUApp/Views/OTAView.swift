import SwiftUI
import UniformTypeIdentifiers

struct OTAView: View {
    @ObservedObject var ble: BLEManager
    @State private var showImporter = false
    @State private var selectedFileName = "none"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("OTA / Перепрошивка").font(.headline)
            Text("Status / Статус: \(ble.otaStatus)").font(.subheadline)

            ProgressView(value: ble.otaProgress)
                .progressViewStyle(.linear)

            Text("File / Файл: \(selectedFileName)")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button("Select .bin / Выбрать .bin") {
                    showImporter = true
                }
                .buttonStyle(.bordered)

                Button("Abort / Прервать") {
                    ble.abortOTA()
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(!ble.isConnected)
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [UTType(filenameExtension: "bin") ?? .data],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let files):
                guard let url = files.first else { return }
                selectedFileName = url.lastPathComponent
                do {
                    let data = try loadFileData(from: url)
                    ble.startOTA(fileData: data)
                } catch {
                    ble.otaStatus = "ERROR: \(error.localizedDescription)"
                }
            case .failure(let error):
                ble.otaStatus = "ERROR: \(error.localizedDescription)"
            }
        }
    }

    private func loadFileData(from url: URL) throws -> Data {
        let didStartAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didStartAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try Data(contentsOf: url)
    }
}
