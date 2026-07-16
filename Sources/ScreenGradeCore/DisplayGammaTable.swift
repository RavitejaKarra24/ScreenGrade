import Foundation

public struct DisplayGammaTable: Equatable, Sendable {
    public let red: [Float]
    public let green: [Float]
    public let blue: [Float]

    public var sampleCount: Int {
        red.count
    }

    public init(red: [Float], green: [Float], blue: [Float]) throws {
        guard !red.isEmpty, red.count == green.count, green.count == blue.count else {
            throw DisplayColorError.invalidGammaTable
        }

        self.red = red
        self.green = green
        self.blue = blue
    }
}

public enum DisplayColorError: LocalizedError, Equatable {
    case invalidGammaCapacity
    case invalidGammaTable
    case captureFailed(Int32)
    case applyFailed(Int32)

    public var errorDescription: String? {
        switch self {
        case .invalidGammaCapacity:
            "The main display does not expose a usable color-transfer table."
        case .invalidGammaTable:
            "The display returned an invalid color-transfer table."
        case let .captureFailed(code):
            "The current display colors could not be read (Core Graphics error \(code))."
        case let .applyFailed(code):
            "The selected preset could not be applied (Core Graphics error \(code))."
        }
    }
}
