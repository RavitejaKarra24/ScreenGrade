import Foundation

public enum LUTChannel: CaseIterable, Sendable {
    case red
    case green
    case blue
}

/// One channel's fully resolved transfer curve. `LUTParameters` describes a look
/// in terms a person can reason about; this is what the sampler actually runs.
public struct ChannelCurve: Equatable, Sendable {
    public let blackLift: Float
    public let gamma: Float
    public let contrast: Float
    public let contrastPivot: Float
    public let shadow: Float
    public let midtone: Float
    public let highlight: Float
    public let outputLevel: Float
    public let gain: Float
}

public enum LUTGenerator {
    /// The bump functions below peak at 16/27, so shadow, midtone, and highlight
    /// tints of the same magnitude move the curve by the same amount.
    private static let bumpPeak: Float = 16.0 / 27.0

    /// Build the table for `preset` at `strength` (0 = the baseline untouched,
    /// 1 = the full look). Intermediate strengths blend the two tables sample by
    /// sample, which keeps a monotonic look monotonic.
    public static func makeTable(
        from baseline: DisplayGammaTable,
        preset: ColorPreset,
        strength: Float = 1
    ) throws -> DisplayGammaTable {
        guard strength.isFinite else {
            throw DisplayColorError.invalidParameters
        }
        let amount = min(max(strength, 0), 1)
        guard preset != .neutral, amount > 0 else {
            return baseline
        }
        let graded = try makeTable(from: baseline, parameters: preset.parameters)
        guard amount < 1 else {
            return graded
        }
        return try blend(from: baseline, to: graded, amount: amount)
    }

    /// Build a table from parameters directly, so the curve engine can be
    /// exercised across the whole parameter space instead of only the shapes
    /// the shipped presets happen to use.
    public static func makeTable(
        from baseline: DisplayGammaTable,
        parameters: LUTParameters
    ) throws -> DisplayGammaTable {
        guard parameters.isUsable else {
            throw DisplayColorError.invalidParameters
        }
        return DisplayGammaTable(
            uncheckedRed: transform(baseline.red, curve: parameters.curve(for: .red)),
            green: transform(baseline.green, curve: parameters.curve(for: .green)),
            blue: transform(baseline.blue, curve: parameters.curve(for: .blue))
        )
    }

    /// Linear mix between two tables of the same length.
    public static func blend(
        from start: DisplayGammaTable,
        to end: DisplayGammaTable,
        amount: Float
    ) throws -> DisplayGammaTable {
        guard start.sampleCount == end.sampleCount, amount.isFinite else {
            throw DisplayColorError.invalidGammaTable
        }
        let t = min(max(amount, 0), 1)
        let count = start.sampleCount
        func mix(_ a: [Float], _ b: [Float]) -> [Float] {
            var result = [Float](repeating: 0, count: count)
            for index in 0..<count {
                let value = a[index] + ((b[index] - a[index]) * t)
                result[index] = clamp(value)
            }
            return result
        }
        return DisplayGammaTable(
            uncheckedRed: mix(start.red, end.red),
            green: mix(start.green, end.green),
            blue: mix(start.blue, end.blue)
        )
    }

    /// Transforms one channel in a single pass. Wherever the input baseline is
    /// non-decreasing (`input[i] >= input[i - 1]`), the output is guaranteed
    /// not to dip; descending pairs already present in a custom baseline are
    /// not artificially flattened.
    private static func transform(_ values: [Float], curve: ChannelCurve) -> [Float] {
        let count = values.count
        var output = [Float](repeating: 0, count: count)
        let scale = curve.outputLevel * curve.gain
        let oneMinusLift = 1 - curve.blackLift

        for index in 0..<count {
            let inputValue = values[index]
            let bounded = clamp(inputValue)
            let lifted = curve.blackLift + (oneMinusLift * bounded)
            let gammaAdjusted = powf(clamp(lifted), curve.gamma)
            let shaped = pivotedSmoothstep(gammaAdjusted, pivot: curve.contrastPivot)
            let contrasted = gammaAdjusted + (curve.contrast * (shaped - gammaAdjusted))

            let oneMinus = 1 - contrasted
            let shadowWeight = 4 * contrasted * oneMinus * oneMinus
            let midtoneWeight = bumpPeak * 4 * contrasted * oneMinus
            let highlightWeight = 4 * contrasted * contrasted * oneMinus

            let tonalValue = contrasted
                + (curve.shadow * shadowWeight)
                + (curve.midtone * midtoneWeight)
                + (curve.highlight * highlightWeight)

            var out = clamp(tonalValue * scale)
            if index > 0, inputValue >= values[index - 1], out < output[index - 1] {
                out = output[index - 1]
            }
            output[index] = out
        }
        return output
    }

    /// A smoothstep that holds `pivot` fixed instead of always hinging at 0.5.
    ///
    /// Tones below the pivot are pushed down and tones above it are pushed up, so
    /// raising the pivot leaves more of the image below the hinge and the look
    /// gains print density; lowering it lifts more of the image and reads airier.
    /// Both halves meet with matching slope at the pivot and the result stays
    /// monotonic. At a pivot of 0.5 this reduces exactly to the plain smoothstep.
    /// `LUTParameters.isUsable` enforces `pivot` in `0.05...0.95`.
    private static func pivotedSmoothstep(_ value: Float, pivot: Float) -> Float {
        let p = min(max(pivot, 0.05), 0.95)

        if value < p {
            let t = value / (2 * p)
            return smoothstep(t) * 2 * p
        }

        let t = 0.5 + ((value - p) / (2 * (1 - p)))
        return p + ((smoothstep(t) - 0.5) * 2 * (1 - p))
    }

    private static func smoothstep(_ value: Float) -> Float {
        value * value * (3 - (2 * value))
    }

    private static func clamp(_ value: Float) -> Float {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}

extension RGBAdjustment {
    public func value(for channel: LUTChannel) -> Float {
        switch channel {
        case .red: red
        case .green: green
        case .blue: blue
        }
    }
}

extension LUTParameters {
    public func curve(for channel: LUTChannel) -> ChannelCurve {
        ChannelCurve(
            blackLift: blackLift + channelBlackLift.value(for: channel),
            gamma: gamma * channelGamma.value(for: channel),
            contrast: contrast * channelContrast.value(for: channel),
            contrastPivot: contrastPivot,
            shadow: shadowAdjustment + shadowTint.value(for: channel),
            midtone: midtoneTint.value(for: channel),
            highlight: highlightAdjustment + highlightTint.value(for: channel),
            outputLevel: outputLevel,
            gain: channelGains.value(for: channel)
        )
    }

    /// The domain the curve engine is designed for. Anything outside it — a
    /// non-finite number, a negative gamma, a gain above 1 — is refused rather
    /// than clamped into something that merely looks plausible.
    public var isUsable: Bool {
        let adjustments = [
            channelGains, channelGamma, channelContrast, channelBlackLift,
            shadowTint, midtoneTint, highlightTint
        ]
        let scalars = [
            gamma, contrast, contrastPivot, outputLevel, blackLift,
            shadowAdjustment, highlightAdjustment
        ] + adjustments.flatMap { [$0.red, $0.green, $0.blue] }
        guard scalars.allSatisfy(\.isFinite) else {
            return false
        }

        return LUTChannel.allCases.allSatisfy { channel in
            let curve = curve(for: channel)
            return (0.2...5).contains(curve.gamma)
                && (0...1).contains(curve.contrast)
                && (0.05...0.95).contains(curve.contrastPivot)
                && (0.1...1).contains(curve.outputLevel)
                && (0.1...1).contains(curve.gain)
                && (0..<0.5).contains(curve.blackLift)
                && abs(curve.shadow) <= 0.25
                && abs(curve.midtone) <= 0.25
                && abs(curve.highlight) <= 0.25
        }
    }
}
