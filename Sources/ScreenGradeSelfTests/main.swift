import CoreGraphics
import Foundation
import ScreenGradeCore

struct TestFailure: Error, CustomStringConvertible {
    let description: String
}

func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else {
        throw TestFailure(description: message)
    }
}

func expectThrows(_ message: String, _ work: () throws -> Void) throws {
    do {
        try work()
    } catch {
        return
    }
    throw TestFailure(description: message)
}

func identityTable() throws -> DisplayGammaTable {
    let values = (0..<1_024).map { Float($0) / 1_023 }
    return try DisplayGammaTable(red: values, green: values, blue: values)
}

/// A non-identity, channel-asymmetric baseline: what a real display profile
/// with a tone curve and a slight white-point trim looks like.
func profileTable(darken: Float = 1.1, blueTrim: Float = 0.98) throws -> DisplayGammaTable {
    let values = (0..<1_024).map { Float($0) / 1_023 }
    return try DisplayGammaTable(
        red: values.map { powf($0, darken) },
        green: values.map { powf($0, darken) },
        blue: values.map { powf($0, darken) * blueTrim }
    )
}

let defaultProfile = try! profileTable()
let identity = try! identityTable()

/// The strongest per-channel difference between two presets as the eye sees
/// it: black & white looks are compared on luma, because the grayscale filter
/// collapses the channels.
func perceivedCurve(_ preset: ColorPreset) throws -> [[Float]] {
    let table = try LUTGenerator.makeTable(from: identityTable(), preset: preset)
    guard preset.forcesGrayscale else {
        return [table.red, table.green, table.blue]
    }
    return [table.red.indices.map {
        (0.2126 * table.red[$0]) + (0.7152 * table.green[$0]) + (0.0722 * table.blue[$0])
    }]
}

func perceivedDistance(_ a: [[Float]], _ b: [[Float]]) -> Float {
    var worst: Float = 0
    for channel in 0..<max(a.count, b.count) {
        let x = a[min(channel, a.count - 1)]
        let y = b[min(channel, b.count - 1)]
        for index in x.indices {
            worst = max(worst, abs(x[index] - y[index]))
        }
    }
    return worst
}

/// About three 8-bit steps. Natural Punch, the subtlest look people actually
/// reach for, sits at 3.4 steps from no grade at all.
let visibleDifference: Float = 3.0 / 255

let tests: [(String, () throws -> Void)] = [
    ("Neutral preserves the captured baseline", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .neutral)
        try expect(result == baseline, "Neutral modified the baseline")
    }),
    ("Every preset is bounded and monotonic", {
        let baseline = try identityTable()
        for preset in ColorPreset.allCases {
            let result = try LUTGenerator.makeTable(from: baseline, preset: preset)
            try expect(result.sampleCount == 1_024, "\(preset) changed the sample count")
            for channel in [result.red, result.green, result.blue] {
                try expect(
                    channel.allSatisfy { (0...1).contains($0) },
                    "\(preset) produced an out-of-range value"
                )
                try expect(
                    zip(channel, channel.dropFirst()).allSatisfy { $0 <= $1 },
                    "\(preset) produced a non-monotonic curve"
                )
            }
        }
    }),
    ("Accuracy-first looks respect the MacBook Air's calibrated white point", {
        // Essentials and Video Correction exist to stay truthful to the panel.
        // Film Looks, Night, and Cinema Tones are allowed to have a point of view.
        for preset in ColorPreset.allCases where preset.category.isRestrained {
            let gains = preset.parameters.channelGains
            for gain in [gains.red, gains.green, gains.blue] {
                try expect(
                    (0.97...1).contains(gain),
                    "\(preset) shifts the calibrated P3 white point too far"
                )
            }
            try expect(
                preset.parameters.blackLift <= 0.012,
                "\(preset) lifts the IPS black floor too far"
            )
        }
    }),
    ("Every look stays inside a usable range", {
        for preset in ColorPreset.allCases {
            let parameters = preset.parameters
            let gains = parameters.channelGains
            for gain in [gains.red, gains.green, gains.blue] {
                try expect(
                    (0.78...1).contains(gain),
                    "\(preset) pushes a channel gain outside the usable range"
                )
            }
            try expect(
                (0.4...0.6).contains(parameters.contrastPivot),
                "\(preset) uses an extreme contrast pivot"
            )
            for channel in LUTChannel.allCases {
                let curve = parameters.curve(for: channel)
                try expect(
                    curve.blackLift <= 0.04,
                    "\(preset) lifts the \(channel) black floor too far"
                )
                try expect(
                    curve.contrast < 1,
                    "\(preset) would flatten the \(channel) curve at the extremes"
                )
            }
        }
    }),
    ("Dim levels lower peak output", {
        let result = try LUTGenerator.makeTable(from: identityTable(), preset: .dim)
        let deepResult = try LUTGenerator.makeTable(from: identityTable(), preset: .deepDim)
        try expect(abs(result.red.last! - 0.80) < 0.0001, "Dim red peak was incorrect")
        try expect(abs(result.green.last! - 0.80) < 0.0001, "Dim green peak was incorrect")
        try expect(abs(result.blue.last! - 0.80) < 0.0001, "Dim blue peak was incorrect")
        try expect(abs(deepResult.red.last! - 0.60) < 0.0001, "Deep Dim peak was incorrect")
    }),
    ("Warm Print reduces blue more than green", {
        let result = try LUTGenerator.makeTable(from: identityTable(), preset: .warmPrint)
        try expect(result.red.last! > result.green.last!, "Warm red should exceed green")
        try expect(result.green.last! > result.blue.last!, "Warm green should exceed blue")
    }),
    ("Cool Print cools the white point", {
        let result = try LUTGenerator.makeTable(from: identityTable(), preset: .coolPrint)
        try expect(result.blue.last! > result.green.last!, "Cool blue should exceed green")
        try expect(result.green.last! > result.red.last!, "Cool green should exceed red")
    }),
    ("Dense Print deepens midtones vs Crisp", {
        let baseline = try identityTable()
        let neutral = try LUTGenerator.makeTable(from: baseline, preset: .crisp)
        let dense = try LUTGenerator.makeTable(from: baseline, preset: .densePrint)
        try expect(dense.red[512] < neutral.red[512], "Dense Print should sit under Crisp in midtones")
    }),
    ("Matte lifts the black point", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .matte)
        try expect(result.red[32] > baseline.red[32], "Matte should lift deep shadows")
    }),
    ("Natural Punch separates shadows and highlights", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .naturalPunch)
        try expect(result.red[256] < baseline.red[256], "Natural Punch did not darken shadows")
        try expect(result.red[767] > baseline.red[767], "Natural Punch did not lift highlights")
    }),
    ("Crisp sits between Natural Punch and Washed-Out Fix", {
        let baseline = try identityTable()
        let crisp = try LUTGenerator.makeTable(from: baseline, preset: .crisp)
        let punch = try LUTGenerator.makeTable(from: baseline, preset: .naturalPunch)
        let fix = try LUTGenerator.makeTable(from: baseline, preset: .washedOutFix)
        // Shadow density should land strictly between its two neighbors.
        try expect(crisp.red[256] < punch.red[256], "Crisp has less shadow density than Natural Punch")
        try expect(crisp.red[256] > fix.red[256], "Crisp has more shadow density than Washed-Out Fix")
    }),
    ("Deep Contrast adds more density than Washed-Out Fix without a cast", {
        let baseline = try identityTable()
        let deep = try LUTGenerator.makeTable(from: baseline, preset: .deepContrast)
        let fix = try LUTGenerator.makeTable(from: baseline, preset: .washedOutFix)
        try expect(deep.red[256] < fix.red[256], "Deep Contrast should be denser than Washed-Out Fix in shadows")
        // A restrained look must keep the three channels together at the white point.
        try expect(abs(deep.red.last! - deep.green.last!) < 0.001, "Deep Contrast shifted the white point")
        try expect(abs(deep.green.last! - deep.blue.last!) < 0.001, "Deep Contrast shifted the white point")
    }),
    ("Soft Clarity opens the toe while keeping some contrast", {
        let baseline = try identityTable()
        let soft = try LUTGenerator.makeTable(from: baseline, preset: .softClarity)
        try expect(soft.red[128] > baseline.red[128], "Soft Clarity did not open the near blacks")
        try expect(soft.red[896] > baseline.red[896] - 0.02, "Soft Clarity lost too much highlight energy")
    }),
    ("Bright Room lifts midtones and keeps highlights protected", {
        let baseline = try identityTable()
        let bright = try LUTGenerator.makeTable(from: baseline, preset: .brightRoom)
        try expect(bright.red[512] > baseline.red[512], "Bright Room did not open the midtones")
        try expect(bright.red[896] < 0.97, "Bright Room pushed highlights toward clipping")
    }),
    ("Evening lowers output to 78% but retains contrast", {
        let baseline = try identityTable()
        let evening = try LUTGenerator.makeTable(from: baseline, preset: .evening)
        try expect(abs(evening.red.last! - 0.78) < 0.0001, "Evening peak output was incorrect")
        try expect(evening.red[256] < baseline.red[256] * 0.78 + 0.02, "Evening lost its shadow contrast when dimming")
    }),
    ("Low-Light Lift reveals dark video detail", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .lowLightLift)
        try expect(result.red[128] > baseline.red[128], "Low-Light Lift did not open deep shadows")
        try expect(result.red[896] < 0.94, "Low-Light Lift pushed bright tones too close to clipping")
    }),
    ("Washed-Out Fix darkens midtones", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .washedOutFix)
        try expect(result.red[512] < baseline.red[512], "Washed-Out Fix did not darken midtones")
    }),
    ("Every preset belongs to exactly one menu category", {
        let groupedPresets = PresetCategory.allCases.flatMap { category in
            ColorPreset.allCases.filter { $0.category == category }
        }
        try expect(groupedPresets.count == ColorPreset.allCases.count, "A preset is missing from a category")
        try expect(Set(groupedPresets).count == groupedPresets.count, "A preset appears in multiple categories")
    }),
    ("Only mono presets force grayscale", {
        for preset in ColorPreset.allCases {
            let expected = preset.category == .mono
            try expect(
                preset.forcesGrayscale == expected,
                "\(preset) grayscale flag should be \(expected)"
            )
        }
        try expect(
            ColorPreset.allCases.contains(where: \.forcesGrayscale),
            "Expected at least one mono preset"
        )
    }),
    ("Noir is harder-contrast mono than Mono", {
        let baseline = try identityTable()
        let mono = try LUTGenerator.makeTable(from: baseline, preset: .mono)
        let noir = try LUTGenerator.makeTable(from: baseline, preset: .noir)
        try expect(noir.red[256] < mono.red[256], "Noir should crush shadows harder than Mono")
        try expect(noir.red[768] > mono.red[768], "Noir should push highlights harder than Mono")
    }),
    ("Warm Print and Blue Hour carry distinct white points", {
        let baseline = try identityTable()
        let golden = try LUTGenerator.makeTable(from: baseline, preset: .warmPrint)
        let blue = try LUTGenerator.makeTable(from: baseline, preset: .blueHour)
        try expect(golden.red.last! > golden.blue.last!, "Warm Print should warm the white point")
        try expect(blue.blue.last! > blue.red.last!, "Blue Hour should cool the white point")
    }),
    ("Velvet Night opens shadows and Sunwash lifts the toe", {
        let baseline = try identityTable()
        let velvet = try LUTGenerator.makeTable(from: baseline, preset: .velvetNight)
        let sunwash = try LUTGenerator.makeTable(from: baseline, preset: .sunwash)
        try expect(velvet.blue[128] > baseline.blue[128], "Velvet Night did not reveal night detail")
        try expect(sunwash.red[32] > baseline.red[32], "Sunwash did not lift the black point")
    }),
    ("Paper Print keeps its warm curve under the filter", {
        let result = try LUTGenerator.makeTable(from: identityTable(), preset: .paperPrint)
        try expect(result.red.last! > result.green.last!, "Paper Print red should exceed green")
        try expect(result.green.last! > result.blue.last!, "Paper Print green should exceed blue")
    }),
    ("High Key is an airy grayscale curve", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .highKey)
        try expect(result.red[256] > baseline.red[256], "High Key did not lift the lower midtones")
        try expect(ColorPreset.highKey.forcesGrayscale, "High Key should force grayscale")
    }),
    // MARK: - Curve engine

    ("A 0.5 contrast pivot matches the plain smoothstep", {
        let baseline = try identityTable()
        let explicit = try LUTGenerator.makeTable(
            from: baseline,
            parameters: LUTParameters(contrast: 0.35, contrastPivot: 0.5)
        )
        let implied = try LUTGenerator.makeTable(
            from: baseline,
            parameters: LUTParameters(contrast: 0.35)
        )
        try expect(explicit == implied, "The default pivot changed the legacy curve shape")
    }),
    ("The contrast pivot holds its own tone fixed", {
        let baseline = try identityTable()
        for pivot in [Float(0.42), 0.5, 0.58] {
            let table = try LUTGenerator.makeTable(
                from: baseline,
                parameters: LUTParameters(contrast: 0.45, contrastPivot: pivot)
            )
            let index = Int((pivot * 1_023).rounded())
            try expect(
                abs(table.red[index] - pivot) < 0.002,
                "Pivot \(pivot) did not hold its own tone"
            )
        }
    }),
    ("Raising the contrast pivot adds density", {
        let baseline = try identityTable()
        let airy = try LUTGenerator.makeTable(
            from: baseline,
            parameters: LUTParameters(contrast: 0.4, contrastPivot: 0.42)
        )
        let dense = try LUTGenerator.makeTable(
            from: baseline,
            parameters: LUTParameters(contrast: 0.4, contrastPivot: 0.58)
        )
        try expect(dense.red[256] < airy.red[256], "A higher pivot should deepen shadows")
        try expect(dense.red[896] < airy.red[896], "A higher pivot should hold back highlights")
    }),
    ("Per-channel contrast diverges the channel curves", {
        let table = try LUTGenerator.makeTable(
            from: identityTable(),
            parameters: LUTParameters(
                contrast: 0.4,
                channelContrast: RGBAdjustment(red: 1, green: 1, blue: 0.5)
            )
        )
        try expect(table.red[256] < table.blue[256], "The steeper channel should crush shadows harder")
        try expect(table.red[896] > table.blue[896], "The steeper channel should lift highlights harder")
    }),
    ("Per-channel black lift colors the toe without moving the white point", {
        let table = try LUTGenerator.makeTable(
            from: identityTable(),
            parameters: LUTParameters(
                channelBlackLift: RGBAdjustment(red: 0, green: 0, blue: 0.03)
            )
        )
        try expect(table.blue[0] > table.red[0] + 0.02, "The lifted channel did not raise the toe")
        try expect(
            abs(table.blue.last! - table.red.last!) < 0.001,
            "Channel black lift leaked into the white point"
        )
    }),
    ("Midtone tint moves the mids and leaves the endpoints alone", {
        let table = try LUTGenerator.makeTable(
            from: identityTable(),
            parameters: LUTParameters(
                midtoneTint: RGBAdjustment(red: 0.03, green: 0, blue: -0.03)
            )
        )
        try expect(table.red[512] > table.blue[512] + 0.02, "Midtone tint did not warm the mids")
        try expect(abs(table.red[0] - table.blue[0]) < 0.005, "Midtone tint leaked into black")
        try expect(
            abs(table.red.last! - table.blue.last!) < 0.005,
            "Midtone tint leaked into the white point"
        )
    }),
    ("The curve engine stays monotonic across the parameter space", {
        let baseline = try identityTable()
        for gamma in [Float(0.85), 1.0, 1.15] {
            for contrast in [Float(0), 0.3, 0.6] {
                for pivot in [Float(0.4), 0.5, 0.6] {
                    for adjustment in [Float(-0.05), 0, 0.05] {
                        let table = try LUTGenerator.makeTable(
                            from: baseline,
                            parameters: LUTParameters(
                                gamma: gamma,
                                contrast: contrast,
                                contrastPivot: pivot,
                                blackLift: 0.02,
                                shadowAdjustment: adjustment,
                                highlightAdjustment: -adjustment,
                                midtoneTint: RGBAdjustment(
                                    red: adjustment,
                                    green: 0,
                                    blue: -adjustment
                                )
                            )
                        )
                        for channel in [table.red, table.green, table.blue] {
                            try expect(
                                zip(channel, channel.dropFirst()).allSatisfy { $0 <= $1 },
                                """
                                gamma \(gamma) contrast \(contrast) pivot \(pivot) \
                                adjustment \(adjustment) produced a non-monotonic curve
                                """
                            )
                        }
                    }
                }
            }
        }
    }),

    // MARK: - Film looks

    ("Film looks commit to a point of view", {
        let baseline = try identityTable()
        for preset in ColorPreset.allCases where preset.category == .film {
            let table = try LUTGenerator.makeTable(from: baseline, preset: preset)
            var worst: Float = 0
            for index in stride(from: 0, to: 1_024, by: 16) {
                for channel in [table.red, table.green, table.blue] {
                    worst = max(worst, abs(channel[index] - baseline.red[index]))
                }
            }
            try expect(worst > 0.03, "\(preset) is too timid to earn a place in Film Looks")
        }
    }),
    ("Blockbuster puts teal in the shadows and warmth in the highlights", {
        let table = try LUTGenerator.makeTable(from: identityTable(), preset: .blockbuster)
        try expect(table.blue[128] > table.red[128], "Blockbuster shadows should read cool")
        try expect(table.red[896] > table.blue[896], "Blockbuster highlights should read warm")
    }),
    ("Bleach Bypass is steeper than Crisp and stays near-neutral", {
        let baseline = try identityTable()
        let bleach = try LUTGenerator.makeTable(from: baseline, preset: .bleachBypass)
        let cinema = try LUTGenerator.makeTable(from: baseline, preset: .crisp)
        let bleachRange = bleach.red[768] - bleach.red[256]
        let cinemaRange = cinema.red[768] - cinema.red[256]
        try expect(bleachRange > cinemaRange, "Bleach Bypass should separate tones harder than Crisp")
        try expect(
            abs(bleach.red[512] - bleach.blue[512]) < 0.02,
            "Bleach Bypass should read desaturated, not tinted"
        )
    }),
    ("Faded Film never lets the blue toe reach black", {
        let baseline = try identityTable()
        let table = try LUTGenerator.makeTable(from: baseline, preset: .fadedFilm)
        try expect(table.blue[0] > 0.02, "Faded Film should hold the blue toe off the floor")
        try expect(table.blue[0] > table.red[0], "Faded Film shadows should read blue, not warm")
        try expect(table.red.last! > table.blue.last!, "Faded Film highlights should read cream")
    }),
    ("Cross Process lifts and flattens the blue channel", {
        let table = try LUTGenerator.makeTable(from: identityTable(), preset: .crossProcess)
        try expect(table.blue[0] > table.red[0] + 0.005, "Cross Process needs a cyan toe")
        try expect(table.red[896] > table.blue[896], "Cross Process highlights should go acid warm")
    }),
    ("Moonlight is dim and cool without crushing the picture", {
        let baseline = try identityTable()
        let table = try LUTGenerator.makeTable(from: baseline, preset: .moonlight)
        try expect(table.red.last! < 0.75, "Moonlight should lower peak output")
        try expect(table.blue.last! > table.red.last!, "Moonlight should cool the white point")
        try expect(table.blue[128] > baseline.blue[128] * 0.8, "Moonlight should keep shadow detail")
    }),
    ("Ember goes far past Night Shift", {
        let table = try LUTGenerator.makeTable(from: identityTable(), preset: .ember)
        try expect(
            table.red.last! > table.blue.last! + 0.1,
            "Ember should cut blue hard against red"
        )
        try expect(table.red.last! < 0.9, "Ember should also lower overall output")
    }),
    ("Nordic cools the white point while Vintage Reel warms it", {
        let baseline = try identityTable()
        let nordic = try LUTGenerator.makeTable(from: baseline, preset: .nordic)
        let vintage = try LUTGenerator.makeTable(from: baseline, preset: .vintageReel)
        try expect(nordic.blue.last! > nordic.red.last!, "Nordic should cool the white point")
        try expect(vintage.red.last! > vintage.blue.last!, "Vintage Reel should warm the white point")
        try expect(vintage.red[0] > 0.01, "Vintage Reel should lift the black point")
    }),
    ("Chrome and Three-Strip separate primaries harder than Crisp", {
        let baseline = try identityTable()
        let cinema = try LUTGenerator.makeTable(from: baseline, preset: .crisp)
        let cinemaRange = cinema.red[768] - cinema.red[256]
        for preset in [ColorPreset.chrome, .threeStrip] {
            let table = try LUTGenerator.makeTable(from: baseline, preset: preset)
            try expect(
                table.red[768] - table.red[256] > cinemaRange,
                "\(preset) should carry more tonal separation than Crisp"
            )
        }
    }),

    // MARK: - Catalogue stays meaningful

    ("Every look is visibly different from Off", {
        let off = try perceivedCurve(.neutral)
        for preset in ColorPreset.allCases where preset != .neutral {
            let distance = perceivedDistance(try perceivedCurve(preset), off)
            try expect(
                distance >= visibleDifference,
                "\(preset) is only \(distance * 255)/255 away from Off — nobody will see it"
            )
        }
    }),
    ("No two looks are near-copies of each other", {
        let presets = ColorPreset.allCases.filter { $0 != .neutral }
        let curves = Dictionary(uniqueKeysWithValues: try presets.map { ($0, try perceivedCurve($0)) })
        for (offset, first) in presets.enumerated() {
            for second in presets.dropFirst(offset + 1)
            where first.forcesGrayscale == second.forcesGrayscale {
                let distance = perceivedDistance(curves[first]!, curves[second]!)
                try expect(
                    distance >= visibleDifference,
                    "\(first) and \(second) are only \(distance * 255)/255 apart"
                )
            }
        }
    }),
    ("Persisted identifiers stay stable", {
        // Favourites, the remembered look, and per-look strength are stored by
        // raw value. Renaming one of these silently loses someone's settings.
        for raw in ["neutral", "naturalPunch", "washedOutFix", "crisp", "evening", "noir"] {
            try expect(ColorPreset(rawValue: raw) != nil, "Preset id \(raw) disappeared")
        }
    }),

    // MARK: - Strength and validation

    ("Strength 0 is exactly the baseline and 1 is the full look", {
        let baseline = try profileTable()
        let zero = try LUTGenerator.makeTable(from: baseline, preset: .washedOutFix, strength: 0)
        let full = try LUTGenerator.makeTable(from: baseline, preset: .washedOutFix, strength: 1)
        let implicit = try LUTGenerator.makeTable(from: baseline, preset: .washedOutFix)
        try expect(zero == baseline, "Strength 0 changed the display")
        try expect(full == implicit, "Strength 1 is not the full look")
    }),
    ("Half strength sits between Off and the full look and stays monotonic", {
        let baseline = try identityTable()
        let half = try LUTGenerator.makeTable(from: baseline, preset: .deepContrast, strength: 0.5)
        let full = try LUTGenerator.makeTable(from: baseline, preset: .deepContrast)
        try expect(half.red[256] < baseline.red[256], "Half strength lost the look's direction")
        try expect(half.red[256] > full.red[256], "Half strength is as strong as the full look")
        try expect(zip(half.red, half.red.dropFirst()).allSatisfy { $0 <= $1 }, "Half strength is not monotonic")
    }),
    ("Out-of-range strength is clamped and non-finite strength is refused", {
        let baseline = try identityTable()
        let over = try LUTGenerator.makeTable(from: baseline, preset: .dim, strength: 4)
        let full = try LUTGenerator.makeTable(from: baseline, preset: .dim)
        try expect(over == full, "Strength above 1 was not clamped")
        try expectThrows("NaN strength was accepted") {
            _ = try LUTGenerator.makeTable(from: baseline, preset: .dim, strength: .nan)
        }
    }),
    ("Invalid parameters are refused instead of producing a broken curve", {
        let baseline = try identityTable()
        for parameters in [
            LUTParameters(gamma: -1),
            LUTParameters(gamma: .nan),
            LUTParameters(contrast: .infinity),
            LUTParameters(contrastPivot: 0.01),
            LUTParameters(contrastPivot: 0.99),
            LUTParameters(outputLevel: 0),
            LUTParameters(outputLevel: 1.5),
            LUTParameters(channelGains: RGBAdjustment(red: 0, green: 0, blue: 0)),
            LUTParameters(channelGains: RGBAdjustment(red: 2, green: 1, blue: 1)),
            LUTParameters(shadowAdjustment: 1)
        ] {
            try expectThrows("Accepted invalid parameters \(parameters)") {
                _ = try LUTGenerator.makeTable(from: baseline, parameters: parameters)
            }
        }
    }),
    ("Tables with non-finite or single-sample entries are rejected", {
        try expectThrows("A NaN sample was accepted") {
            _ = try DisplayGammaTable(red: [0, .nan], green: [0, 1], blue: [0, 1])
        }
        try expectThrows("An infinite sample was accepted") {
            _ = try DisplayGammaTable(red: [0, 1], green: [0, .infinity], blue: [0, 1])
        }
        try expectThrows("A 1-sample constant table was accepted") {
            _ = try DisplayGammaTable(red: [0.5], green: [0.5], blue: [0.5])
        }
        let clamped = try DisplayGammaTable(red: [-0.2, 1.3], green: [0, 1], blue: [0, 1])
        try expect(clamped.red == [0, 1], "Out-of-range samples were not clamped")
    }),
    ("Random valid parameters always give a bounded, monotonic curve", {
        var generator = SeededGenerator(seed: 0x5C12_EE6A)
        let baseline = try identityTable()
        func random(_ range: ClosedRange<Float>) -> Float {
            Float.random(in: range, using: &generator)
        }
        func randomRGB(_ range: ClosedRange<Float>) -> RGBAdjustment {
            RGBAdjustment(red: random(range), green: random(range), blue: random(range))
        }
        for _ in 0..<400 {
            let parameters = LUTParameters(
                gamma: random(0.7...1.4),
                contrast: random(0...0.7),
                contrastPivot: random(0.3...0.7),
                outputLevel: random(0.4...1),
                channelGains: randomRGB(0.75...1),
                channelGamma: randomRGB(0.9...1.1),
                channelContrast: randomRGB(0.7...1.2),
                blackLift: random(0...0.04),
                channelBlackLift: randomRGB(0...0.04),
                shadowAdjustment: random(-0.12...0.12),
                highlightAdjustment: random(-0.12...0.12),
                shadowTint: randomRGB(-0.05...0.05),
                midtoneTint: randomRGB(-0.05...0.05),
                highlightTint: randomRGB(-0.05...0.05)
            )
            guard parameters.isUsable else { continue }
            let table = try LUTGenerator.makeTable(from: baseline, parameters: parameters)
            for channel in [table.red, table.green, table.blue] {
                try expect(channel.allSatisfy { $0.isFinite && (0...1).contains($0) }, "\(parameters) left [0, 1]")
                try expect(
                    zip(channel, channel.dropFirst()).allSatisfy { $0 <= $1 },
                    "\(parameters) produced a non-monotonic curve"
                )
            }
        }
    }),

    // MARK: - Controller: startup and recovery

    ("Black & white recovery runs first, even when the display can't be read", {
        let display = FakeDisplay()
        display.captureErrors[1] = .captureFailed(1001)
        let controller = DisplayColorController(provider: display)
        try expect(display.log.first == "recover", "Recovery did not run before the first capture")
        try expect(display.recoveryCount == 1, "Recovery did not run")
        guard case .unavailable = controller.status else {
            throw TestFailure(description: "An unreadable display was not reported as unavailable")
        }
    }),
    ("A display that becomes readable again recovers by itself", {
        let display = FakeDisplay()
        display.captureErrors[1] = .captureFailed(1001)
        let controller = DisplayColorController(provider: display)
        display.captureErrors[1] = nil
        try controller.reconcile(afterSystemEvent: false)
        try expect(controller.status == .off, "Did not recover once the display could be read")
        try controller.select(.crisp)
        try expect(controller.status == .applied, "Could not apply after recovering")
    }),

    // MARK: - Controller: applying

    ("Selecting a look writes it on top of the real baseline and verifies it", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.warmPrint)
        let expected = try LUTGenerator.makeTable(from: profileTable(), preset: .warmPrint)
        try expect(display.shown[1] == expected, "The look was not built on the captured baseline")
        try expect(controller.status == .applied, "A verified write was not reported as applied")
        try expect(controller.selection == .warmPrint, "Selection did not update")
    }),
    ("A repeat tap on the active look does not rewrite the display", {
        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        try controller.select(.crisp)
        let writes = display.writes.count
        try controller.select(.crisp)
        try expect(display.writes.count == writes, "The same look was written twice")
    }),
    ("Strength changes rewrite the display; strength while paused waits", {
        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        try controller.select(.washedOutFix, strength: 1)
        try controller.setStrength(0.4)
        let expected = try LUTGenerator.makeTable(from: identityTable(), preset: .washedOutFix, strength: 0.4)
        try expect(display.shown[1] == expected, "Strength was not applied")
        try controller.setPaused(true)
        let writes = display.writes.count
        try controller.setStrength(0.9)
        try expect(display.writes.count == writes, "Strength wrote to the display while paused")
        try controller.setPaused(false)
        let resumed = try LUTGenerator.makeTable(from: identityTable(), preset: .washedOutFix, strength: 0.9)
        try expect(display.shown[1] == resumed, "Resume did not use the new strength")
    }),
    ("Pause shows the screen's own colours and keeps the selection", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.noir)
        try controller.setPaused(true)
        try expect(display.shown[1] == defaultProfile, "Pause did not restore the baseline")
        try expect(!display.grayscaleOn, "Pause left black & white on")
        try expect(controller.status == .paused, "Status is not paused")
        try expect(controller.selection == .noir, "Pause forgot the selected look")
        try controller.setPaused(false)
        try expect(display.grayscaleOn, "Resume did not bring black & white back")
        try expect(controller.status == .applied, "Resume did not re-apply")
    }),
    ("A failed write keeps the previous look and selection", {
        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        try controller.select(.dim)
        display.applyErrors[1] = .applyFailed(1)
        try expectThrows("The failed write did not throw") {
            try controller.select(.densePrint)
        }
        try expect(controller.selection == .dim, "A failed write changed the selection")
        try expect(controller.status == .applied, "A failed write changed the status of the old look")
    }),
    ("A display that ignores writes is reported, not shown as applied", {
        let display = FakeDisplay()
        display.ignoresWrites = true
        let controller = DisplayColorController(provider: display)
        try expectThrows("An ignored write was reported as success") {
            try controller.select(.chrome)
        }
        try expect(controller.status == .unavailable(.didNotStick), "Ignored write was not reported")
        try expect(!controller.ownsDisplay, "Claimed ownership of a table that never landed")
    }),
    ("Black & white lands after the curve, never before", {
        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        display.log.removeAll()
        try controller.select(.mono)
        let write = display.log.firstIndex(of: "write:1")
        let gray = display.log.firstIndex(of: "gray:on")
        try expect(write != nil && gray != nil && write! < gray!, "Grayscale was enabled before the curve: \(display.log)")
    }),
    ("When black & white is unavailable the curve is rolled back", {
        let display = FakeDisplay(baseline: try profileTable())
        display.grayscaleAvailable = false
        let controller = DisplayColorController(provider: display)
        try controller.select(.crisp)
        let crispTable = display.shown[1]
        try expectThrows("Unavailable grayscale was reported as success") {
            try controller.select(.noir)
        }
        try expect(display.shown[1] == crispTable, "The Noir curve was left on without its filter")
        try expect(controller.selection == .crisp, "Selection moved to an unavailable look")
    }),
    ("Leaving black & white turns the filter off", {
        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        try controller.select(.noir)
        try expect(display.grayscaleOn, "Noir did not turn grayscale on")
        try controller.select(.warmPrint)
        try expect(!display.grayscaleOn, "Leaving black & white did not turn it off")
        try controller.select(.paperPrint)
        controller.shutdown()
        try expect(!display.grayscaleOn, "Quit did not turn grayscale off")
    }),

    // MARK: - Controller: staying honest

    ("A macOS reset (wake) is re-applied", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.blockbuster)
        let graded = display.shown[1]
        display.shown[1] = try profileTable() // macOS puts the profile back
        try controller.reconcile(afterSystemEvent: true)
        try expect(display.shown[1] == graded, "The look was not re-applied after a reset")
        try expect(controller.status == .applied, "Status did not return to applied")
    }),
    ("A new colour profile after a system event becomes the new Off", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.crisp)
        let newProfile = try profileTable(darken: 0.95, blueTrim: 1)
        display.shown[1] = newProfile
        try controller.reconcile(afterSystemEvent: true)
        let expected = try LUTGenerator.makeTable(from: newProfile, preset: .crisp)
        try expect(display.shown[1] == expected, "The look was not rebuilt on the new profile")
        try controller.select(.neutral)
        try expect(display.shown[1] == newProfile, "Off restored the stale profile")
    }),
    ("Another app writing colours makes ScreenGrade step back, not fight", {
        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        try controller.select(.chrome)
        let foreign = try profileTable(darken: 1.3, blueTrim: 0.7)
        display.shown[1] = foreign
        try controller.reconcile(afterSystemEvent: false) // challenged once
        try expect(controller.status == .applied, "Gave up after a single foreign write")
        display.shown[1] = foreign
        try controller.reconcile(afterSystemEvent: false) // it came back: yield
        try expect(controller.status == .overridden(.anotherApp), "Did not report the other app")
        let writes = display.writes.count
        try controller.reconcile(afterSystemEvent: false)
        controller.shutdown()
        try expect(display.writes.count == writes, "Kept writing after stepping back")
        try expect(display.shown[1] == foreign, "Quit overwrote the other app's colours")
        try controller.retry()
        try expect(controller.status == .applied, "Retry did not take the screen back")
    }),
    ("A reset storm stops re-applying after a bounded number of tries", {
        let display = FakeDisplay(baseline: try profileTable())
        var clock = Date(timeIntervalSince1970: 1_000)
        let controller = DisplayColorController(provider: display, now: { clock })
        try controller.select(.nordic)
        for _ in 0...DisplayColorController.maxResetsPerMinute {
            display.shown[1] = try profileTable()
            clock.addTimeInterval(2)
            try controller.reconcile(afterSystemEvent: false)
        }
        try expect(controller.status == .overridden(.anotherApp), "Re-applied forever")
    }),
    ("Black & white turned off in System Settings is respected", {
        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        try controller.select(.noir)
        display.grayscaleOn = false // the person switched Color Filters off
        try controller.reconcile(afterSystemEvent: false)
        try expect(controller.status == .overridden(.grayscaleTurnedOff), "Did not notice")
        try expect(!display.grayscaleOn, "Fought the person's choice")
        try controller.retry()
        try expect(display.grayscaleOn, "Retry did not turn black & white back on")
    }),
    ("While Off, quitting never writes a stale baseline", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        let newer = try profileTable(darken: 0.9, blueTrim: 0.95)
        display.shown[1] = newer // another utility or a profile change
        try controller.reconcile(afterSystemEvent: false)
        controller.shutdown()
        try expect(display.writes.isEmpty, "An ungraded quit wrote to the display")
        try expect(display.shown[1] == newer, "Quit undid a newer calibration")
        try controller.select(.crisp)
        let expected = try LUTGenerator.makeTable(from: newer, preset: .crisp)
        try expect(display.shown[1] == expected, "The next look ignored the newer calibration")
    }),
    ("Quit hands back exactly the captured baseline", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.densePrint)
        controller.shutdown()
        try expect(display.shown[1] == defaultProfile, "Quit did not restore the baseline")
        try expect(controller.status == .off, "Quit did not report Off")
    }),

    // MARK: - Controller: switching displays

    ("Switching the main display moves the look", {
        let display = FakeDisplay()
        display.shown[2] = try profileTable()
        let controller = DisplayColorController(provider: display)
        try controller.select(.coolPrint)
        display.mainID = 2
        try controller.reconcile(afterSystemEvent: true)
        try expect(display.shown[1] == identity, "The old display was not handed back")
        let expected = try LUTGenerator.makeTable(from: profileTable(), preset: .coolPrint)
        try expect(display.shown[2] == expected, "The look did not move to the new display")
        try expect(controller.displayID == 2, "Target did not update")
    }),
    ("An unreadable new display is reported and never written to the old one", {
        let display = FakeDisplay()
        display.shown[2] = try identityTable()
        display.captureErrors[2] = .captureFailed(1001)
        let controller = DisplayColorController(provider: display)
        try controller.select(.noir)
        display.mainID = 2
        try expectThrows("An unreadable display switch was reported as success") {
            try controller.switchToMainDisplay()
        }
        try expect(controller.displayID == 2, "The controller still targets the old display")
        guard case .unavailable = controller.status else {
            throw TestFailure(description: "Status still claims the look is applied")
        }
        try expect(!display.grayscaleOn, "Black & white left on for a look that isn't showing")
        display.captureErrors[2] = nil
        display.writes.removeAll()
        try controller.retry()
        try expect(display.writes.allSatisfy { $0 == 2 }, "A later write went to the old display")
        try expect(controller.status == .applied, "Retry did not apply on the new display")
    }),
    ("An unplugged old display never causes a global reset", {
        let display = FakeDisplay()
        display.shown[2] = try identityTable()
        let controller = DisplayColorController(provider: display)
        try controller.select(.matte)
        display.activeDisplays.remove(1)
        display.applyErrors[1] = .applyFailed(1001) // display 1 is gone
        display.mainID = 2
        try controller.switchToMainDisplay()
        try expect(controller.status == .applied, "Losing the old display broke the new one")
        try expect(controller.lastHandoffWarning == nil, "Unplugged old display produced a spurious handoff warning")
    }),

    // MARK: - Black & white ownership

    ("Black & white restores the person's previous Color Filter", {
        let preferences = FakeColorFilterPreferences(
            state: ColorFilterState(enabled: true, type: 4, grayscaleIntensity: 0.3)
        )
        let store = FakeRecoveryStore()
        let owner = GrayscaleFilterOwner(preferences: preferences, store: store)
        try expect(owner.enable(), "Enable failed")
        try expect(preferences.state.isGrayscaleOn, "Grayscale is not on")
        try expect(store.saved != nil, "Nothing was recorded for crash recovery")
        try expect(owner.restore(), "Restore failed")
        try expect(preferences.state == ColorFilterState(enabled: true, type: 4, grayscaleIntensity: 0.3), "Not restored")
        try expect(store.saved == nil, "Recovery record left behind")
    }),
    ("A Color Filter changed in System Settings is never overwritten", {
        let preferences = FakeColorFilterPreferences(
            state: ColorFilterState(enabled: false, type: 1, grayscaleIntensity: 1)
        )
        let store = FakeRecoveryStore()
        let owner = GrayscaleFilterOwner(preferences: preferences, store: store)
        _ = owner.enable()
        let personsChoice = ColorFilterState(enabled: true, type: 5, grayscaleIntensity: 1)
        preferences.state = personsChoice
        try expect(owner.restore(), "Restore should succeed when honoring user choice")
        try expect(preferences.state == personsChoice, "Restore overwrote a newer choice")
        try expect(store.saved == nil, "Recovery record left behind")
    }),
    ("A crash record is restored on next launch, unless already fixed", {
        let store = FakeRecoveryStore()
        store.saved = GrayscaleRecoveryRecord(
            previous: ColorFilterState(enabled: false, type: 1, grayscaleIntensity: 0),
            applied: .screenGradeGrayscale
        )
        let stuck = FakeColorFilterPreferences(state: .screenGradeGrayscale)
        try expect(GrayscaleFilterOwner(preferences: stuck, store: store).recoverOrphan(), "Orphan recovery failed")
        try expect(!stuck.state.enabled, "A stuck grayscale filter was not turned off")
        try expect(store.saved == nil, "Recovery record left behind")

        store.saved = GrayscaleRecoveryRecord(
            previous: ColorFilterState(enabled: false, type: 1, grayscaleIntensity: 0),
            applied: .screenGradeGrayscale
        )
        let fixed = FakeColorFilterPreferences(state: ColorFilterState(enabled: true, type: 5, grayscaleIntensity: 1))
        try expect(GrayscaleFilterOwner(preferences: fixed, store: store).recoverOrphan(), "Orphan recovery failed")
        try expect(fixed.state.type == 5 && fixed.state.enabled, "Recovery overwrote the person's own fix")
        try expect(store.saved == nil, "Record was not cleared after user already fixed it")
    }),
    ("A missing Color Filter API retains the recovery record until resolved or discarded", {
        let store = FakeRecoveryStore()
        store.saved = GrayscaleRecoveryRecord(
            previous: ColorFilterState(enabled: false, type: 1, grayscaleIntensity: 0),
            applied: .screenGradeGrayscale
        )
        let missing = FakeColorFilterPreferences(state: .screenGradeGrayscale)
        missing.isAvailable = false
        let owner = GrayscaleFilterOwner(preferences: missing, store: store)
        try expect(!owner.recoverOrphan(), "Reported recovery success while API was unavailable")
        try expect(store.saved != nil, "Discarded the only undo snapshot while API was unavailable")
        try expect(!owner.enable(), "Reported success without an API")

        // When the API returns, recovery succeeds.
        missing.isAvailable = true
        try expect(owner.recoverOrphan(), "Did not recover once API became available")
        try expect(!missing.state.enabled, "Did not turn off stuck grayscale")
        try expect(store.saved == nil, "Record not cleared after verified recovery")
    }),
    ("A Color Filter setter that does nothing is reported as failure", {
        let preferences = FakeColorFilterPreferences(state: ColorFilterState(enabled: false, type: 1, grayscaleIntensity: 0))
        preferences.ignoresWrites = true
        let store = FakeRecoveryStore()
        let owner = GrayscaleFilterOwner(preferences: preferences, store: store)
        try expect(!owner.enable(), "A no-op setter was reported as success")
        try expect(store.saved == nil, "A failed enable that left system unchanged kept a recovery record")
    }),
    ("Re-selecting black & white after the person turned it off starts fresh", {
        let preferences = FakeColorFilterPreferences(state: ColorFilterState(enabled: false, type: 1, grayscaleIntensity: 0))
        let store = FakeRecoveryStore()
        let owner = GrayscaleFilterOwner(preferences: preferences, store: store)
        _ = owner.enable()
        let personsChoice = ColorFilterState(enabled: true, type: 3, grayscaleIntensity: 1)
        preferences.state = personsChoice
        try expect(owner.enable(), "Could not turn grayscale back on")
        try expect(owner.restore(), "Restore failed")
        try expect(preferences.state == personsChoice, "Did not restore to the person's newer choice")
    }),

    // MARK: - Audit regressions (D01–D16, A01–A11, CRIT/HIGH/MED)

    ("D01: Transient read error preserves ownership and never double-grades", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.dim)
        let dimTable = display.shown[1]!

        display.captureErrors[1] = .captureFailed(1002)
        try controller.reconcile(trigger: .periodic)
        guard case .unavailable = controller.status else {
            throw TestFailure(description: "Unreadable display did not report unavailable")
        }

        // Reads succeed again without table having changed: must NOT adopt Dim as baseline!
        display.captureErrors[1] = nil
        try controller.reconcile(trigger: .periodic)
        try expect(controller.status == .applied, "Did not return to applied when table still matched")
        try expect(display.shown[1] == dimTable, "Transient read error double-graded the display")

        try controller.select(.neutral)
        try expect(display.shown[1] == defaultProfile, "Off did not restore original baseline after transient read error")
    }),
    ("D02: Off, Pause, Quit, and display handoff preserve a newer foreign calibration", {
        let foreign = try profileTable(darken: 1.35, blueTrim: 0.75)

        // Off
        do {
            let display = FakeDisplay(baseline: try profileTable())
            let controller = DisplayColorController(provider: display)
            try controller.select(.crisp)
            display.shown[1] = foreign
            let writesBefore = display.writes.count
            try controller.select(.neutral)
            try expect(display.writes.count == writesBefore, "Off overwrote a newer foreign calibration")
            try expect(display.shown[1] == foreign, "Off clobbered foreign table")
        }

        // Quit
        do {
            let display = FakeDisplay(baseline: try profileTable())
            let controller = DisplayColorController(provider: display)
            try controller.select(.crisp)
            display.shown[1] = foreign
            let writesBefore = display.writes.count
            controller.shutdown()
            try expect(display.writes.count == writesBefore, "Quit overwrote a newer foreign calibration")
            try expect(display.shown[1] == foreign, "Quit clobbered foreign table")
        }

        // Main-display handoff
        do {
            let display = FakeDisplay(baseline: try profileTable())
            display.shown[2] = try identityTable()
            let controller = DisplayColorController(provider: display)
            try controller.select(.crisp)
            display.shown[1] = foreign
            display.mainID = 2
            try controller.switchToMainDisplay()
            try expect(display.shown[1] == foreign, "Display handoff overwrote foreign calibration on old display")
        }
    }),
    ("D03: Selecting from Off and resuming from Pause refresh the live baseline", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        let newer = try profileTable(darken: 0.9, blueTrim: 0.92)
        display.shown[1] = newer

        // Select from Off without any prior reconcile
        try controller.select(.warmPrint)
        let expected = try LUTGenerator.makeTable(from: newer, preset: .warmPrint)
        try expect(display.shown[1] == expected, "Select from Off used stale baseline")

        // Pause, then change calibration underneath, then resume
        try controller.setPaused(true)
        try expect(display.shown[1] == newer, "Pause did not restore fresh baseline")
        let evenNewer = try profileTable(darken: 1.2, blueTrim: 0.88)
        display.shown[1] = evenNewer
        try controller.setPaused(false)
        let resumedExpected = try LUTGenerator.makeTable(from: evenNewer, preset: .warmPrint)
        try expect(display.shown[1] == resumedExpected, "Resume used stale baseline")
    }),
    ("D04: Failed read-back after write reports unverified, and ignored 10% Natural Punch is caught", {
        // Failed read-back after successful write
        do {
            let display = FakeDisplay()
            let controller = DisplayColorController(provider: display)
            display.captureErrorAfterNextWrite[1] = .captureFailed(99)
            try controller.select(.dim)
            guard case .unverified = controller.status else {
                throw TestFailure(description: "Write without read-back was falsely reported as \(controller.status)")
            }
            // Subsequent successful read matching written table promotes back to .applied
            try controller.reconcile(trigger: .periodic)
            try expect(controller.status == .applied, "Matching read did not promote .unverified to .applied")
        }

        // Tolerance blind spot: 10% Natural Punch ignored by display
        do {
            let display = FakeDisplay()
            display.ignoresWrites = true
            let controller = DisplayColorController(provider: display)
            try expectThrows("Ignored 10% Natural Punch write was accepted") {
                try controller.select(.naturalPunch, strength: 0.1)
            }
            try expect(controller.status == .unavailable(.didNotStick), "Ignored 10% Natural Punch did not report .didNotStick")
        }
    }),
    ("D05: Failed wake rebuild and display switch never retain stale .applied status", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.crisp)

        // New profile arrives, apply fails
        display.shown[1] = try profileTable(darken: 0.9, blueTrim: 1)
        display.applyErrors[1] = .applyFailed(42)
        try expectThrows("Failed wake rebuild did not throw") {
            try controller.reconcile(trigger: .displayProfileChange)
        }
        guard case .unavailable(.applyFailed(42)) = controller.status else {
            throw TestFailure(description: "Failed wake rebuild kept stale status: \(controller.status)")
        }

        // Display switch to readable monitor whose apply fails
        display.applyErrors[1] = nil
        display.shown[2] = try identityTable()
        display.applyErrors[2] = .applyFailed(77)
        display.mainID = 2
        try expectThrows("Failed switch apply did not throw") {
            try controller.switchToMainDisplay()
        }
        guard case .unavailable(.applyFailed(77)) = controller.status else {
            throw TestFailure(description: "Failed display switch kept stale status: \(controller.status)")
        }
    }),
    ("D06 / HIGH-1: Failed Pause/Off gamma restore keeps grayscale on; failed rollback never fakes ownership", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.noir)
        display.applyErrors[1] = .applyFailed(5)
        try expectThrows("Failed Pause did not throw") {
            try controller.setPaused(true)
        }
        try expect(!controller.isPaused, "Failed Pause left controller paused")
        try expect(display.grayscaleOn, "Failed Pause turned off grayscale while Noir stayed active")
        try expect(controller.status == .applied, "Failed Pause corrupted status")

        // Failed grayscale restore reports degraded
        display.applyErrors[1] = nil
        display.grayscaleRestoreSucceeds = false
        try expectThrows("Failed grayscale restore did not throw") {
            try controller.select(.neutral)
        }
        try expect(controller.status == .degraded(.grayscaleRestoreFailed), "Did not report degraded on failed grayscale restore")
    }),
    ("D07 / HIGH-2: Yielding gamma conflict disables grayscale; grayscale override survives wake and display switch", {
        // Yielding gamma conflict on Noir must disable grayscale
        do {
            let display = FakeDisplay()
            let controller = DisplayColorController(provider: display)
            try controller.select(.noir)
            let foreign = try profileTable(darken: 1.3, blueTrim: 0.7)
            display.shown[1] = foreign
            try controller.reconcile(trigger: .periodic)
            display.shown[1] = foreign
            try controller.reconcile(trigger: .periodic)
            try expect(controller.status == .overridden(.anotherApp), "Did not yield")
            try expect(!display.grayscaleOn, "Yielding gamma conflict left whole system stuck in grayscale")
        }

        // Manual grayscale turn-off must NOT flip back to .applied on wake or display switch
        do {
            let display = FakeDisplay(baseline: try profileTable())
            display.shown[2] = try identityTable()
            let controller = DisplayColorController(provider: display)
            try controller.select(.noir)
            display.grayscaleOn = false
            try controller.reconcile(trigger: .periodic)
            try expect(controller.status == .overridden(.grayscaleTurnedOff), "Did not record grayscale override")

            // Wake reset must NOT flip back to .applied
            display.shown[1] = try profileTable()
            try controller.reconcile(trigger: .systemEvent)
            try expect(controller.status == .overridden(.grayscaleTurnedOff), "Wake cleared grayscale override")
            try expect(!display.grayscaleOn, "Wake re-enabled grayscale without retry")

            // Main display switch must preserve override
            display.mainID = 2
            try controller.reconcile(trigger: .systemEvent)
            try expect(controller.status == .overridden(.grayscaleTurnedOff), "Display switch cleared grayscale override")
            try expect(!display.grayscaleOn, "Display switch re-enabled grayscale")
        }
    }),
    ("D08 / HIGH-6: System event rebases at most once and intermittent foreign writes still yield", {
        let display = FakeDisplay(baseline: try profileTable())
        var uptime: TimeInterval = 100
        let controller = DisplayColorController(provider: display, monotonicNow: { uptime })
        try controller.select(.crisp)

        // Intermittent foreign app with matching poll in between still yields within 60s
        let foreign = try profileTable(darken: 1.25, blueTrim: 0.8)
        display.shown[1] = foreign
        try controller.reconcile(trigger: .periodic) // strike 1, challenged
        uptime += 5
        try controller.reconcile(trigger: .periodic) // matches our rewrite
        uptime += 5
        display.shown[1] = foreign
        try controller.reconcile(trigger: .periodic) // strike 2 within 60s -> yield!
        try expect(controller.status == .overridden(.anotherApp), "Intermittent foreign utility was never yielded to")
    }),
    ("D09 / D10: Grayscale restore preserves user intensity edits and retains record on failed restore", {
        // User nudges grayscale intensity in System Settings -> restore must NOT overwrite it
        do {
            let preferences = FakeColorFilterPreferences(
                state: ColorFilterState(enabled: false, type: 1, grayscaleIntensity: 0)
            )
            let store = FakeRecoveryStore()
            let owner = GrayscaleFilterOwner(preferences: preferences, store: store)
            try expect(owner.enable(intensity: 1.0), "Enable failed")
            let userTweaked = ColorFilterState(enabled: true, type: 1, grayscaleIntensity: 0.45)
            preferences.state = userTweaked
            try expect(!owner.isStillActive, "Did not detect user intensity tweak")
            try expect(owner.restore(), "Restore failed")
            try expect(preferences.state == userTweaked, "Restore overwrote user's newer grayscale intensity")
        }

        // Setter ignores restore -> undo record MUST be retained
        do {
            let preferences = FakeColorFilterPreferences(
                state: ColorFilterState(enabled: false, type: 1, grayscaleIntensity: 0)
            )
            let store = FakeRecoveryStore()
            let owner = GrayscaleFilterOwner(preferences: preferences, store: store)
            try expect(owner.enable(intensity: 1.0), "Enable failed")
            preferences.ignoresWrites = true
            try expect(!owner.restore(), "Ignored restore reported success")
            try expect(store.saved != nil, "Ignored restore discarded the only undo snapshot")
            try expect(owner.ownsFilter, "Ignored restore dropped ownership prematurely")
        }

        // Pre-existing matching grayscale is not claimed as ScreenGrade-owned
        do {
            let preferences = FakeColorFilterPreferences(state: .screenGradeGrayscale)
            let store = FakeRecoveryStore()
            let owner = GrayscaleFilterOwner(preferences: preferences, store: store)
            try expect(owner.enable(intensity: 1.0), "Enable should succeed when user already has grayscale on")
            try expect(!owner.ownsFilter, "Claimed ownership over user's pre-existing grayscale")
            try expect(store.saved == nil, "Wrote unnecessary recovery record for pre-existing grayscale")
        }
    }),
    ("D11: Still-connected old display failing handoff restore records a warning", {
        let display = FakeDisplay(baseline: try profileTable())
        display.shown[2] = try identityTable()
        let controller = DisplayColorController(provider: display)
        try controller.select(.matte)
        display.applyErrors[1] = .applyFailed(1001) // display 1 still active!
        display.mainID = 2
        try controller.switchToMainDisplay()
        try expect(controller.lastHandoffWarning != nil, "Still-connected old display restore failure was silently dropped")
    }),
    ("D12 / HIGH-4: Strength 0% releases display and B&W grayscale scales with strength", {
        let display = FakeDisplay(baseline: try profileTable())
        let controller = DisplayColorController(provider: display)
        try controller.select(.noir, strength: 0.4)
        try expect(display.grayscaleOn, "Noir at 40% did not enable grayscale")
        try expect(abs(display.grayscaleIntensity - 0.4) < 0.001, "Grayscale intensity did not scale with strength")

        try controller.setStrength(0)
        try expect(!display.grayscaleOn, "0% Noir left grayscale turned on")
        try expect(!controller.ownsDisplay, "0% strength kept gamma ownership")
        try expect(display.shown[1] == defaultProfile, "0% strength did not restore baseline")
        try expect(controller.selection == .noir, "0% strength forgot selected look")
        try expect(controller.status == .applied, "0% strength should stay applied")
    }),
    ("D13 / MED-8: Strength slider while overridden stages strength without fighting", {
        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        try controller.select(.crisp, strength: 1.0)
        let foreign = try profileTable(darken: 1.3, blueTrim: 0.7)
        display.shown[1] = foreign
        try controller.reconcile(trigger: .periodic)
        display.shown[1] = foreign
        try controller.reconcile(trigger: .periodic)
        try expect(controller.status == .overridden(.anotherApp), "Did not yield")

        let writesBefore = display.writes.count
        try controller.setStrength(0.5)
        try expect(display.writes.count == writesBefore, "setStrength fought the other app while overridden")
        try expect(controller.strength == 0.5, "Staged strength was not stored")
        try expect(display.shown[1] == foreign, "Foreign table was overwritten")

        try controller.retry()
        let expected = try LUTGenerator.makeTable(from: foreign, preset: .crisp, strength: 0.5)
        try expect(display.shown[1] == expected, "Retry did not apply staged strength")
    }),
    ("D14 / MED-7: Explicit select and Off clear reset accounting", {
        let display = FakeDisplay(baseline: try profileTable())
        var uptime: TimeInterval = 1_000
        let controller = DisplayColorController(provider: display, monotonicNow: { uptime })
        try controller.select(.nordic)
        for _ in 0..<DisplayColorController.maxResetsPerMinute {
            display.shown[1] = try profileTable()
            uptime += 2
            try controller.reconcile(trigger: .periodic)
        }
        try expect(controller.status == .applied, "Yielded before hitting budget")
        // Explicit new selection clears reset budget
        try controller.select(.crisp)
        display.shown[1] = try profileTable()
        uptime += 2
        try controller.reconcile(trigger: .periodic)
        try expect(controller.status == .applied, "Old reset history caused immediate yield after new selection")
    }),

    // MARK: - GradeSession regressions (A01–A11, HIGH-3, HIGH-7, MED-1..5)

    ("A01 / HIGH-3: Failed Pause, Resume, Compare, and Select keep session flags and deadlines consistent", {
        let display = FakeDisplay(baseline: try profileTable())
        let clock = Date(timeIntervalSince1970: 10_000)
        let defaults = makeIsolatedDefaults()
        let controller = DisplayColorController(provider: display)
        let session = GradeSession(
            controller: controller,
            defaults: defaults,
            loginItemManager: FakeLoginItemManager(),
            displayContextProvider: FakeDisplayContextProvider(),
            now: { clock }
        )

        session.select(.dim)
        display.applyErrors[1] = .applyFailed(9)
        session.pause(for: 3_600)
        try expect(!session.isPaused, "Failed pause left session.isPaused true")
        try expect(session.pausedUntil == nil, "Failed pause left pausedUntil set")

        // Succeed a timed pause, then fail selecting another look -> deadline MUST survive
        display.applyErrors[1] = nil
        session.pause(for: 3_600)
        try expect(session.isPaused && session.pausedUntil != nil, "Timed pause did not engage")
        let deadline = session.pausedUntil

        display.applyErrors[1] = .applyFailed(10)
        session.select(.crisp)
        try expect(session.selection == .dim, "Failed select changed selection")
        try expect(session.isPaused, "Failed select cleared pause flag")
        try expect(session.pausedUntil == deadline, "Failed select wiped timed pause deadline")

        // Failed resume keeps pause state
        session.resume()
        try expect(session.isPaused, "Failed resume cleared isPaused")

        // Succeed resume, then fail beginCompare
        display.applyErrors[1] = nil
        session.resume()
        try expect(!session.isPaused, "Resume did not clear pause")
        display.applyErrors[1] = .applyFailed(11)
        session.beginCompare()
        try expect(!session.isComparing, "Failed beginCompare left session comparing")
    }),
    ("A02 / HIGH-7: Failed select from Off keeps attention active and retries the requested look", {
        let display = FakeDisplay()
        display.ignoresWrites = true
        let defaults = makeIsolatedDefaults()
        let controller = DisplayColorController(provider: display)
        let session = GradeSession(
            controller: controller,
            defaults: defaults,
            loginItemManager: FakeLoginItemManager(),
            displayContextProvider: FakeDisplayContextProvider()
        )

        session.select(.chrome)
        try expect(session.selection == .neutral, "Failed select from Off did not keep neutral")
        try expect(session.needsAttention, "needsAttention was false after failed select from Off")
        try expect(session.pendingRetryPreset == .chrome, "Did not remember failed preset for Try Again")

        display.ignoresWrites = false
        session.retry()
        try expect(session.selection == .chrome, "Try Again retried Off instead of Chrome")
        try expect(session.status == .applied, "Retry did not apply Chrome")
    }),
    ("A04 / MED-3: Timed pause resumes immediately on wake once wall clock passes deadline", {
        let display = FakeDisplay(baseline: try profileTable())
        var clock = Date(timeIntervalSince1970: 50_000)
        let defaults = makeIsolatedDefaults()
        let controller = DisplayColorController(provider: display)
        let session = GradeSession(
            controller: controller,
            defaults: defaults,
            loginItemManager: FakeLoginItemManager(),
            displayContextProvider: FakeDisplayContextProvider(),
            now: { clock }
        )

        session.select(.evening)
        session.pause(for: 3_600)
        try expect(session.isPaused, "Timed pause did not start")

        // Simulate sleeping 8 hours
        clock.addTimeInterval(8 * 3_600)
        session.reconcilePauseExpiry()
        try expect(!session.isPaused, "Timed pause did not resume after wall clock passed deadline")
        try expect(session.status == .applied, "Look did not re-apply after wake expiry")
    }),
    ("A05 / MED-2: Display switch updates displayName in sync and scopeLine reflects state truthfully", {
        let display = FakeDisplay()
        display.shown[2] = try profileTable()
        let context = FakeDisplayContextProvider(names: [1: "Built-in Display", 2: "Studio Display"], count: 2)
        let defaults = makeIsolatedDefaults()
        let controller = DisplayColorController(provider: display)
        let session = GradeSession(
            controller: controller,
            defaults: defaults,
            loginItemManager: FakeLoginItemManager(),
            displayContextProvider: context
        )

        session.select(.crisp)
        try expect(session.displayName == "Built-in Display", "Wrong initial display name")
        session.pause(for: nil)
        try expect(session.scopeLine.contains("Paused"), "Scope line claimed active change while paused: \(session.scopeLine)")
        session.resume()

        display.mainID = 2
        try controller.reconcile(trigger: .systemEvent)
        session.retry()
        try expect(session.displayName == "Studio Display", "displayName stayed stale after display switch")
    }),
    ("A06 / MED-5: Login item errors survive unavailable display status and preserve requiresApproval", {
        let display = FakeDisplay()
        display.captureErrors[1] = .captureFailed(1001)
        let loginManager = FakeLoginItemManager()
        loginManager.shouldThrowOnRegister = true
        let defaults = makeIsolatedDefaults()
        let controller = DisplayColorController(provider: display)
        let session = GradeSession(
            controller: controller,
            defaults: defaults,
            loginItemManager: loginManager,
            displayContextProvider: FakeDisplayContextProvider()
        )

        try expect(!session.toggleLaunchAtLogin(), "Expected login toggle failure")
        try expect(session.loginItemError != nil, "Login item error was lost while display unavailable")
        session.retry() // still unavailable; must NOT wipe loginItemError
        try expect(session.loginItemError != nil, "sync() wiped loginItemError during .unavailable status")

        loginManager.shouldThrowOnRegister = false
        loginManager.state = .requiresApproval
        session.refreshLaunchAtLogin()
        try expect(session.launchAtLoginState == .requiresApproval, "Collapsed requiresApproval")
        _ = session.toggleLaunchAtLogin()
        try expect(loginManager.openedSettingsCount == 1, "requiresApproval did not open System Settings")
    }),
    ("A07 / MED-1: Retired presets migrate cleanly, duplicates/neutral filtered, failed strength not persisted", {
        let defaults = makeIsolatedDefaults()
        defaults.set("goldenHour", forKey: "selection")
        defaults.set(["openAir", "neutral", "softClarity", "shadowDetail", "shadowDetail"], forKey: "favorites")
        defaults.set(["goldenHour": 0.65, "crisp": 1.5, "dim": Double.nan], forKey: "strengths")

        let display = FakeDisplay()
        let controller = DisplayColorController(provider: display)
        let session = GradeSession(
            controller: controller,
            defaults: defaults,
            loginItemManager: FakeLoginItemManager(),
            displayContextProvider: FakeDisplayContextProvider()
        )

        try expect(session.favorites == [.softClarity, .naturalPunch], "Favorites migration/dedup failed: \(session.favorites)")
        try expect(abs(session.strength(for: .warmPrint) - 0.65) < 0.001, "Retired strength key did not migrate")
        try expect(session.strength(for: .crisp) == 1.0, "Out-of-range strength was not clamped")
        try expect(session.strength(for: .dim) == 1.0, "NaN strength was not ignored")

        session.restoreRememberedLook()
        try expect(session.selection == .warmPrint, "Retired selection 'goldenHour' did not migrate to Warm Print")

        // MED-1: Failed setStrength must NOT persist rejected value
        display.applyErrors[1] = .applyFailed(55)
        session.setStrength(0.25, commit: true)
        try expect(abs(session.strength - 0.65) < 0.001, "Failed setStrength mutated session strength")
        try expect(abs(session.strength(for: .warmPrint) - 0.65) < 0.001, "Failed setStrength persisted rejected value")
    }),
    ("A11: Closing the popover cancels pending black & white confirmation", {
        let display = FakeDisplay()
        let defaults = makeIsolatedDefaults()
        let controller = DisplayColorController(provider: display)
        let session = GradeSession(
            controller: controller,
            defaults: defaults,
            loginItemManager: FakeLoginItemManager(),
            displayContextProvider: FakeDisplayContextProvider()
        )

        session.select(.noir)
        try expect(session.pendingMonoPreset == .noir, "Expected pending mono confirmation")
        session.popoverDidClose()
        try expect(session.pendingMonoPreset == nil, "Pending mono confirmation survived popover close")
    }),
]

var failures = 0
for (name, test) in tests {
    do {
        try test()
        print("PASS  \(name)")
    } catch {
        failures += 1
        print("FAIL  \(name): \(error)")
    }
}

if failures == 0 {
    print("\nAll \(tests.count) ScreenGrade self-tests passed.")
} else {
    print("\n\(failures) of \(tests.count) ScreenGrade self-tests failed.")
    exit(1)
}

// MARK: - Fakes

private func makeIsolatedDefaults() -> UserDefaults {
    let suite = "local.ravitejakarra.ScreenGrade.selftest.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return defaults
}

/// A display system with real state: what each display shows, which can be
/// changed underneath the controller, reads and writes that can fail, and a
/// display that can silently ignore writes.
@MainActor
private final class FakeDisplay: DisplayGammaProviding {
    var mainID: CGDirectDisplayID = 1
    var activeDisplays: Set<CGDirectDisplayID> = [1, 2]
    var shown: [CGDirectDisplayID: DisplayGammaTable]
    var captureErrors: [CGDirectDisplayID: DisplayColorError] = [:]
    var oneShotCaptureErrors: [CGDirectDisplayID: DisplayColorError] = [:]
    var captureErrorAfterNextWrite: [CGDirectDisplayID: DisplayColorError] = [:]
    var applyErrors: [CGDirectDisplayID: DisplayColorError] = [:]
    var ignoresWrites = false
    var writes: [CGDirectDisplayID] = []
    var log: [String] = []

    var grayscaleAvailable = true
    var grayscaleRestoreSucceeds = true
    var grayscaleOn = false
    var grayscaleIntensity: Double = 0
    private(set) var grayscaleOwned = false
    var recoveryCount = 0

    init(baseline: DisplayGammaTable? = nil) {
        shown = [1: baseline ?? (try! identityTable())]
    }

    func mainDisplayID() -> CGDirectDisplayID {
        mainID
    }

    func isDisplayActive(_ displayID: CGDirectDisplayID) -> Bool {
        activeDisplays.contains(displayID)
    }

    func captureTable(for displayID: CGDirectDisplayID) throws -> DisplayGammaTable {
        log.append("capture:\(displayID)")
        if let oneShot = oneShotCaptureErrors.removeValue(forKey: displayID) { throw oneShot }
        if let error = captureErrors[displayID] { throw error }
        guard let table = shown[displayID] else { throw DisplayColorError.invalidGammaTable }
        return table
    }

    func applyTable(_ table: DisplayGammaTable, to displayID: CGDirectDisplayID) throws {
        if let error = applyErrors[displayID] { throw error }
        log.append("write:\(displayID)")
        writes.append(displayID)
        if !ignoresWrites {
            shown[displayID] = table
        }
        if let nextCaptureErr = captureErrorAfterNextWrite.removeValue(forKey: displayID) {
            oneShotCaptureErrors[displayID] = nextCaptureErr
        }
    }

    func enableGrayscale(intensity: Double) -> GrayscaleBackend {
        guard grayscaleAvailable else { return .unavailable }
        log.append("gray:on")
        grayscaleOn = true
        grayscaleIntensity = intensity
        grayscaleOwned = true
        return .systemFilter
    }

    @discardableResult
    func disableGrayscale() -> Bool {
        log.append("gray:off")
        guard grayscaleRestoreSucceeds else { return false }
        grayscaleOn = false
        grayscaleIntensity = 0
        grayscaleOwned = false
        return true
    }

    var ownsGrayscale: Bool {
        grayscaleOwned
    }

    var activeGrayscaleBackend: GrayscaleBackend? {
        grayscaleOwned ? .systemFilter : nil
    }

    func isOwnedGrayscaleStillActive() -> Bool {
        grayscaleOwned && grayscaleOn
    }

    @discardableResult
    func recoverInterruptedGrayscale() -> Bool {
        log.append("recover")
        recoveryCount += 1
        return true
    }
}

private final class FakeColorFilterPreferences: ColorFilterPreferences {
    var state: ColorFilterState
    var isAvailable = true
    var ignoresWrites = false

    init(state: ColorFilterState) {
        self.state = state
    }

    func read() -> ColorFilterState {
        state
    }

    func write(_ state: ColorFilterState) {
        if !ignoresWrites {
            self.state = state
        }
    }
}

private final class FakeRecoveryStore: ColorFilterRecoveryStore {
    var saved: GrayscaleRecoveryRecord?

    func load() -> GrayscaleRecoveryRecord? {
        saved
    }

    func save(_ record: GrayscaleRecoveryRecord?) {
        saved = record
    }
}

@MainActor
private final class FakeLoginItemManager: LoginItemManaging {
    var state: LaunchAtLoginState = .disabled
    var shouldThrowOnRegister = false
    var shouldThrowOnUnregister = false
    var openedSettingsCount = 0

    func register() throws {
        if shouldThrowOnRegister {
            throw NSError(domain: "Test", code: 1)
        }
        state = .enabled
    }

    func unregister() throws {
        if shouldThrowOnUnregister {
            throw NSError(domain: "Test", code: 2)
        }
        state = .disabled
    }

    func openSystemSettings() {
        openedSettingsCount += 1
    }
}

@MainActor
private final class FakeDisplayContextProvider: DisplayContextProviding {
    var names: [CGDirectDisplayID: String]
    var count: Int

    init(names: [CGDirectDisplayID: String] = [1: "Main Display"], count: Int = 1) {
        self.names = names
        self.count = count
    }

    func screenCount() -> Int {
        count
    }

    func displayName(for displayID: CGDirectDisplayID) -> String {
        names[displayID] ?? "Display \(displayID)"
    }
}

/// Deterministic randomness so a failing fuzz case reproduces.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
