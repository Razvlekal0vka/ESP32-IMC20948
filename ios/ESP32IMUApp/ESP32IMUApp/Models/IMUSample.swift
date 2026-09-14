import Foundation

struct IMUSample: Identifiable {
    let id = UUID()
    let timestamp: Date
    let ax: Double
    let ay: Double
    let az: Double
    let gx: Double
    let gy: Double
    let gz: Double
    let mx: Double
    let my: Double
    let mz: Double
}
