import Foundation

public struct DisplayGammaTable: Equatable, Sendable {
    public let red: [Float]
    public let green: [Float]
    public let blue: [Float]

    public var sampleCount: Int {
        red.count
    }

    /// Core Graphics documents transfer samples as values in `[0, 1]`. A table
    /// needs at least two samples to represent a transfer ramp; a missing
    /// channel, single-sample constant table, or non-finite sample is rejected
    /// outright, while tiny excursions outside `[0, 1]` are clamped.
    public init(red: [Float], green: [Float], blue: [Float]) throws {
        guard red.count >= 2, red.count == green.count, green.count == blue.count else {
            throw DisplayColorError.invalidGammaTable
        }
        for channel in [red, green, blue] where !channel.allSatisfy(\.isFinite) {
            throw DisplayColorError.invalidGammaTable
        }

        self.red = red.map(Self.clamp)
        self.green = green.map(Self.clamp)
        self.blue = blue.map(Self.clamp)
    }

    /// Internal fast path for LUT generators that already guarantee finite
    /// `[0, 1]` samples with matching counts `>= 2`.
    init(uncheckedRed: [Float], green: [Float], blue: [Float]) {
        precondition(uncheckedRed.count >= 2 && uncheckedRed.count == green.count && green.count == blue.count)
        self.red = uncheckedRed
        self.green = green
        self.blue = blue
    }

    /// The largest per-channel difference between two tables. Equal-length
    /// tables compare directly without interpolation; mismatched lengths are
    /// compared by sampling both at the larger count.
    public func maxDifference(to other: DisplayGammaTable) -> Float {
        if sampleCount == other.sampleCount {
            var worst: Float = 0
            for index in 0..<sampleCount {
                let dr = abs(red[index] - other.red[index])
                let dg = abs(green[index] - other.green[index])
                let db = abs(blue[index] - other.blue[index])
                let peak = max(dr, max(dg, db))
                if peak > worst {
                    worst = peak
                }
            }
            return worst
        }

        let count = max(sampleCount, other.sampleCount)
        let denom = Float(count - 1)
        var worst: Float = 0
        for (mine, theirs) in [(red, other.red), (green, other.green), (blue, other.blue)] {
            for index in 0..<count {
                let position = Float(index) / denom
                let diff = abs(Self.sample(mine, at: position) - Self.sample(theirs, at: position))
                if diff > worst {
                    worst = diff
                }
            }
        }
        return worst
    }

    private static func sample(_ values: [Float], at position: Float) -> Float {
        guard values.count > 1 else { return values[0] }
        let clampedPosition = clamp(position)
        let scaled = clampedPosition * Float(values.count - 1)
        let lower = max(0, min(Int(scaled), values.count - 2))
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
    case grayscaleRestoreFailed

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
        case .grayscaleRestoreFailed:
            "ScreenGrade couldn’t turn off the macOS black & white Color Filter automatically. Open System Settings → Accessibility → Display → Color Filters to turn it off."
        }
    }

    /// The raw detail, for a bug report rather than the headline.
    public var technicalDetail: String? {
        switch self {
        case let .captureFailed(code): "Core Graphics error \(code) while reading the transfer table"
        case let .applyFailed(code): "Core Graphics error \(code) while writing the transfer table"
        case .didNotStick: "Read-back did not match the written transfer table"
        case .grayscaleRestoreFailed: "Color Filter read-back did not confirm restoration"
        default: nil
        }
    }
}
