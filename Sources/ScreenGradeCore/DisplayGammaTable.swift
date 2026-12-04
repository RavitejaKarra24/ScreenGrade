import Foundation

public struct DisplayGammaTable: Equatable, Sendable {
    public let red: [Float]
    public let green: [Float]
    public let blue: [Float]

    public var sampleCount: Int {
        red.count
    }

    /// Core Graphics documents transfer samples as values in `[0, 1]`. A table
    /// with a missing channel or a non-finite sample is rejected outright;
    /// tiny excursions outside the range are clamped rather than passed on.
    public init(red: [Float], green: [Float], blue: [Float]) throws {
        guard !red.isEmpty, red.count == green.count, green.count == blue.count else {
            throw DisplayColorError.invalidGammaTable
        }
        for channel in [red, green, blue] where !channel.allSatisfy(\.isFinite) {
            throw DisplayColorError.invalidGammaTable
        }

        self.red = red.map(Self.clamp)
        self.green = green.map(Self.clamp)
        self.blue = blue.map(Self.clamp)
    }

    /// The largest per-channel difference between two tables. Tables with a
    /// different sample count are compared by sampling both at the larger
    /// count, so a hardware table that reports a different capacity than the
    /// one written can still be checked.
    public func maxDifference(to other: DisplayGammaTable) -> Float {
        let count = max(sampleCount, other.sampleCount)
        var worst: Float = 0
        for (mine, theirs) in [(red, other.red), (green, other.green), (blue, other.blue)] {
            for index in 0..<count {
                let position = count == 1 ? 0 : Float(index) / Float(count - 1)
                worst = max(worst, abs(Self.sample(mine, at: position) - Self.sample(theirs, at: position)))
            }
        }
        return worst
    }

    private static func sample(_ values: [Float], at position: Float) -> Float {
        guard values.count > 1 else { return values[0] }
        let scaled = position * Float(values.count - 1)
        let lower = min(Int(scaled), values.count - 2)
        let fraction = scaled - Float(lower)
        return values[lower] + ((values[lower + 1] - values[lower]) * fraction)
    }

    private static func clamp(_ value: Float) -> Float {
        min(max(value, 0), 1)
    }
}

public enum DisplayColorError: LocalizedError, Equatable, Sendable {
    case invalidGammaCapacity
    case invalidGammaTable
    case invalidParameters
    case captureFailed(Int32)
    case applyFailed(Int32)
    case didNotStick
    case grayscaleUnavailable

    /// Written for the person using the app: what happened and what to try.
    public var errorDescription: String? {
        switch self {
        case .invalidGammaCapacity:
            "This screen doesn’t let apps change its colours. Screens shared over AirPlay or Sidecar, and some docks and adapters, work this way."
        case .invalidGammaTable, .captureFailed:
            "ScreenGrade couldn’t read this screen’s colour settings. Try again in a moment, or after reconnecting the screen."
        case .invalidParameters:
            "This look has settings ScreenGrade can’t use safely, so it wasn’t applied."
        case .applyFailed:
            "macOS didn’t let ScreenGrade change this screen’s colours. Try again, or make a different screen the main display."
        case .didNotStick:
            "This screen ignored the change. Screens shared over AirPlay or Sidecar, and some docks and adapters, can’t be adjusted this way."
        case .grayscaleUnavailable:
            "Black & white isn’t available on this version of macOS, so the look wasn’t applied."
        }
    }

    /// The raw detail, for a bug report rather than the headline.
    public var technicalDetail: String? {
        switch self {
        case let .captureFailed(code): "Core Graphics error \(code) while reading the transfer table"
        case let .applyFailed(code): "Core Graphics error \(code) while writing the transfer table"
        case .didNotStick: "Read-back did not match the written transfer table"
        default: nil
        }
    }
}
