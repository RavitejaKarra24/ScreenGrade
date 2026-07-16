import Foundation

public enum LUTGenerator {
    public static func makeTable(
        from baseline: DisplayGammaTable,
        preset: ColorPreset
    ) throws -> DisplayGammaTable {
        guard preset != .neutral else {
            return baseline
        }

        let parameters = preset.parameters
        return try DisplayGammaTable(
            red: transform(
                baseline.red,
                parameters: parameters,
                gain: parameters.channelGains.red,
                shadowTint: parameters.shadowTint.red,
                highlightTint: parameters.highlightTint.red
            ),
            green: transform(
                baseline.green,
                parameters: parameters,
                gain: parameters.channelGains.green,
                shadowTint: parameters.shadowTint.green,
                highlightTint: parameters.highlightTint.green
            ),
            blue: transform(
                baseline.blue,
                parameters: parameters,
                gain: parameters.channelGains.blue,
                shadowTint: parameters.shadowTint.blue,
                highlightTint: parameters.highlightTint.blue
            )
        )
    }

    private static func transform(
        _ values: [Float],
        parameters: LUTParameters,
        gain: Float,
        shadowTint: Float,
        highlightTint: Float
    ) -> [Float] {
        values.map { value in
            let bounded = clamp(value)
            let lifted = parameters.blackLift + ((1 - parameters.blackLift) * bounded)
            let gammaAdjusted = powf(clamp(lifted), parameters.gamma)
            let smooth = gammaAdjusted * gammaAdjusted * (3 - (2 * gammaAdjusted))
            let contrasted = gammaAdjusted
                + (parameters.contrast * (smooth - gammaAdjusted))
            let shadowWeight = 4 * contrasted * powf(1 - contrasted, 2)
            let highlightWeight = 4 * powf(contrasted, 2) * (1 - contrasted)
            let tonalValue = contrasted
                + ((parameters.shadowAdjustment + shadowTint) * shadowWeight)
                + ((parameters.highlightAdjustment + highlightTint) * highlightWeight)
            return clamp(tonalValue * parameters.outputLevel * gain)
        }
    }

    private static func clamp(_ value: Float) -> Float {
        min(max(value, 0), 1)
    }
}
