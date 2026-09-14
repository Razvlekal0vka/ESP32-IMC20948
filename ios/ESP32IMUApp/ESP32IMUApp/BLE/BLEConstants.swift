import Foundation

enum BLEConstants {
    // UUIDs must match firmware values / UUID должны совпадать с прошивкой
    static let imuService = "5f220001-7c7b-4c32-b11f-9ff8038f34a1"
    static let imuDataChar = "5f220002-7c7b-4c32-b11f-9ff8038f34a1"
    static let imuBackfillChar = "5f220003-7c7b-4c32-b11f-9ff8038f34a1"

    static let otaService = "5f220101-7c7b-4c32-b11f-9ff8038f34a1"
    static let otaControlChar = "5f220102-7c7b-4c32-b11f-9ff8038f34a1"
    static let otaDataChar = "5f220103-7c7b-4c32-b11f-9ff8038f34a1"
}
