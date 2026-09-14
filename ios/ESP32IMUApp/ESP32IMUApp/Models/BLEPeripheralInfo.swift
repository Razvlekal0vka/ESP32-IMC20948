import Foundation

struct BLEPeripheralInfo: Identifiable, Hashable {
    let id: UUID
    let name: String
    let rssi: Int
}
