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

    public static func makeTable(
        from baseline: DisplayGammaTable,
        preset: ColorPreset
    ) throws -> DisplayGammaTable {
        guard preset != .neutral else {
            return baseline
        }
        return try makeTable(from: baseline, parameters: preset.parameters)
    }

    /// Build a table from parameters directly, so the curve engine can be
    /// exercised across the whole parameter space instead of only the shapes
    /// the shipped presets happen to use.
    public static func makeTable(
        from baseline: DisplayGammaTable,
        parameters: LUTParameters
    ) throws -> DisplayGammaTable {
        try DisplayGammaTable(
            red: transform(baseline.red, curve: parameters.curve(for: .red)),
            green: transform(baseline.green, curve: parameters.curve(for: .green)),
            blue: transform(baseline.blue, curve: parameters.curve(for: .blue))
        )
    }

    private static func transform(_ values: [Float], curve: ChannelCurve) -> [Float] {
        values.map { value in
            let bounded = clamp(value)
            let lifted = curve.blackLift + ((1 - curve.blackLift) * bounded)
            let gammaAdjusted = powf(clamp(lifted), curve.gamma)
            let shaped = pivotedSmoothstep(gammaAdjusted, pivot: curve.contrastPivot)
            let contrasted = gammaAdjusted + (curve.contrast * (shaped - gammaAdjusted))

            let shadowWeight = 4 * contrasted * powf(1 - contrasted, 2)
            let midtoneWeight = bumpPeak * 4 * contrasted * (1 - contrasted)
            let highlightWeight = 4 * powf(contrasted, 2) * (1 - contrasted)

            let tonalValue = contrasted
                + (curve.shadow * shadowWeight)
                + (curve.midtone * midtoneWeight)
                + (curve.highlight * highlightWeight)

            return clamp(tonalValue * curve.outputLevel * curve.gain)
        }
    }

    /// A smoothstep that holds `pivot` fixed instead of always hinging at 0.5.
    ///
    /// Tones below the pivot are pushed down and tones above it are pushed up, so
    /// raising the pivot leaves more of the image below the hinge and the look
    /// gains print density; lowering it lifts more of the image and reads airier.
    /// Both halves meet with matching slope at the pivot and the result stays
    /// monotonic. At a pivot of 0.5 this reduces exactly to the plain smoothstep.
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
        min(max(value, 0), 1)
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
}
