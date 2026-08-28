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

func identityTable() throws -> DisplayGammaTable {
    let values = (0..<1_024).map { Float($0) / 1_023 }
    return try DisplayGammaTable(red: values, green: values, blue: values)
}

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
        // Signature and Cinema looks are allowed to have a point of view.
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
    ("Dense Print deepens midtones vs Cinema Neutral", {
        let baseline = try identityTable()
        let neutral = try LUTGenerator.makeTable(from: baseline, preset: .cinemaNeutral)
        let dense = try LUTGenerator.makeTable(from: baseline, preset: .densePrint)
        try expect(dense.red[512] < neutral.red[512], "Dense Print should sit under Cinema Neutral in midtones")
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
    ("Open Air opens midtones without becoming a flat curve", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .openAir)
        try expect(result.red[256] > baseline.red[256], "Open Air did not lift the lower midtones")
        try expect(result.red[767] > baseline.red[767] - 0.02, "Open Air lost too much highlight energy")
    }),
    ("Low-Light Lift reveals dark video detail", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .lowLightLift)
        try expect(result.red[128] > baseline.red[128], "Low-Light Lift did not open deep shadows")
        try expect(result.red[896] < 0.94, "Low-Light Lift pushed bright tones too close to clipping")
    }),
    ("Shadow Detail protects near blacks from a crushed look", {
        let baseline = try identityTable()
        let detail = try LUTGenerator.makeTable(from: baseline, preset: .shadowDetail)
        let cinema = try LUTGenerator.makeTable(from: baseline, preset: .cinemaNeutral)
        try expect(detail.red[128] > cinema.red[128], "Shadow Detail did not preserve more near-black detail")
    }),
    ("Washed-Out Fix darkens midtones", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .washedOutFix)
        try expect(result.red[512] < baseline.red[512], "Washed-Out Fix did not darken midtones")
    }),
    ("Every non-neutral preset has a distinct curve signature", {
        let baseline = try identityTable()
        var signatures = Set<String>()
        for preset in ColorPreset.allCases where preset != .neutral {
            let table = try LUTGenerator.makeTable(from: baseline, preset: preset)
            let samples = [128, 384, 640, 896].flatMap { index in
                [table.red[index], table.green[index], table.blue[index]]
            }
            let signature = samples.map { String(format: "%.4f", $0) }.joined(separator: ",")
            try expect(signatures.insert(signature).inserted, "\(preset) duplicates another preset")
        }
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
    ("Golden Hour and Blue Hour carry distinct white points", {
        let baseline = try identityTable()
        let golden = try LUTGenerator.makeTable(from: baseline, preset: .goldenHour)
        let blue = try LUTGenerator.makeTable(from: baseline, preset: .blueHour)
        try expect(golden.red.last! > golden.blue.last!, "Golden Hour should warm the white point")
        try expect(blue.blue.last! > blue.red.last!, "Blue Hour should cool the white point")
    }),
    ("Velvet Night opens shadows and Sunwash lifts the toe", {
        let baseline = try identityTable()
        let velvet = try LUTGenerator.makeTable(from: baseline, preset: .velvetNight)
        let sunwash = try LUTGenerator.makeTable(from: baseline, preset: .sunwash)
        try expect(velvet.blue[128] > baseline.blue[128], "Velvet Night did not reveal night detail")
        try expect(sunwash.red[32] > baseline.red[32], "Sunwash did not lift the black point")
    }),
    ("Paper Print warms the mono curve", {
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
    ("Controller applies a transformed preset", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        try controller.apply(.warmPrint)
        try expect(controller.activePreset == .warmPrint, "Active preset did not update")
        try expect(provider.applications.count == 1, "Expected exactly one display write")
        try expect(provider.grayscaleEnabled == false, "Color presets should not force grayscale")
        try expect(
            provider.applications[0].table.blue.last! < provider.applications[0].table.red.last!,
            "Controller did not write the transformed table"
        )
    }),
    ("Mono presets enable and clear system grayscale", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        try controller.apply(.noir)
        try expect(provider.grayscaleEnabled == true, "Noir should enable grayscale")
        try expect(provider.grayscaleTint == .neutral, "Noir should use neutral mono tint")
        try controller.apply(.warmPrint)
        try expect(provider.grayscaleEnabled == false, "Leaving mono should clear grayscale")
        try controller.apply(.paperPrint)
        try expect(provider.grayscaleEnabled == true, "Paper Print should enable grayscale")
        try expect(provider.grayscaleTint == .warm, "Paper Print should use warm mono tint")
        try controller.apply(.silverScreen)
        try expect(provider.grayscaleTint == .silver, "Silver Screen should use silver mono tint")
        controller.shutdown()
        try expect(provider.grayscaleEnabled == false, "Shutdown should clear grayscale")
    }),
    ("Failed writes preserve the previous preset", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        try controller.apply(.dim)
        provider.applyError = .applyFailed(1)

        do {
            try controller.apply(.densePrint)
            throw TestFailure(description: "The failed display write did not throw")
        } catch let error as DisplayColorError {
            try expect(error == .applyFailed(1), "The wrong display error was reported")
        }
        try expect(controller.activePreset == .dim, "A failed write changed the active preset")
    }),
    ("Shutdown restores the captured baseline", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        try controller.apply(.cinemaNeutral)
        controller.shutdown()
        try expect(provider.applications.last?.table == provider.tables[1], "Baseline was not restored")
        try expect(controller.activePreset == .neutral, "Shutdown did not return to Neutral")
    }),
    ("Main-display changes restore and reapply", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        try controller.apply(.coolPrint)
        provider.currentDisplayID = 2
        try controller.handleMainDisplayChange()
        try expect(controller.activePreset == .coolPrint, "Preset was not retained for the new display")
        try expect(
            provider.applications.suffix(2).map(\.displayID) == [1, 2],
            "Old and new displays were not updated in order"
        )
        try expect(
            provider.applications[provider.applications.count - 2].table == provider.tables[1],
            "The old display baseline was not restored"
        )
    }),
    ("Restoration falls back to ColorSync", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        provider.applyError = .applyFailed(1)
        controller.shutdown()
        try expect(provider.colorSyncRestoreCount == 1, "ColorSync fallback was not invoked")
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

    // MARK: - Signature looks

    ("Signature looks commit to a point of view", {
        let baseline = try identityTable()
        for preset in ColorPreset.allCases where preset.category == .signature {
            let table = try LUTGenerator.makeTable(from: baseline, preset: preset)
            var worst: Float = 0
            for index in stride(from: 0, to: 1_024, by: 16) {
                for channel in [table.red, table.green, table.blue] {
                    worst = max(worst, abs(channel[index] - baseline.red[index]))
                }
            }
            try expect(worst > 0.03, "\(preset) is too timid to earn a place in Signature")
        }
    }),
    ("Blockbuster puts teal in the shadows and warmth in the highlights", {
        let table = try LUTGenerator.makeTable(from: identityTable(), preset: .blockbuster)
        try expect(table.blue[128] > table.red[128], "Blockbuster shadows should read cool")
        try expect(table.red[896] > table.blue[896], "Blockbuster highlights should read warm")
    }),
    ("Bleach Bypass is steeper than Cinema Neutral and stays near-neutral", {
        let baseline = try identityTable()
        let bleach = try LUTGenerator.makeTable(from: baseline, preset: .bleachBypass)
        let cinema = try LUTGenerator.makeTable(from: baseline, preset: .cinemaNeutral)
        let bleachRange = bleach.red[768] - bleach.red[256]
        let cinemaRange = cinema.red[768] - cinema.red[256]
        try expect(bleachRange > cinemaRange, "Bleach Bypass should separate tones harder")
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
    ("Startup clears grayscale left behind by an interrupted run", {
        let provider = MockDisplayGammaProvider()
        _ = try DisplayColorController(provider: provider)
        try expect(provider.recoveryCount == 1, "Startup did not attempt grayscale recovery")
    }),
    ("A screen change on the same display re-asserts the active grade", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        try controller.apply(.blockbuster)
        let writesAfterApply = provider.applications.count

        // Sleep/wake fires this notification without changing the display ID,
        // and can reset the transfer table underneath us.
        try controller.handleMainDisplayChange()

        try expect(
            provider.applications.count == writesAfterApply + 1,
            "The grade was not re-asserted after a same-display screen change"
        )
        try expect(
            provider.applications.last?.displayID == 1,
            "The grade was re-asserted to the wrong display"
        )
        try expect(controller.activePreset == .blockbuster, "The active preset changed unexpectedly")
    }),
    ("A screen change while Neutral does not touch the display", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        let writesBefore = provider.applications.count
        try controller.handleMainDisplayChange()
        try expect(
            provider.applications.count == writesBefore,
            "Neutral should leave the display alone on a screen change"
        )
    }),
    ("Chrome and Three-Strip separate primaries harder than Cinema Neutral", {
        let baseline = try identityTable()
        let cinema = try LUTGenerator.makeTable(from: baseline, preset: .cinemaNeutral)
        let cinemaRange = cinema.red[768] - cinema.red[256]
        for preset in [ColorPreset.chrome, .threeStrip] {
            let table = try LUTGenerator.makeTable(from: baseline, preset: preset)
            try expect(
                table.red[768] - table.red[256] > cinemaRange,
                "\(preset) should carry more tonal separation than Cinema Neutral"
            )
        }
    })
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

private final class MockDisplayGammaProvider: DisplayGammaProviding {
    struct Application {
        let displayID: CGDirectDisplayID
        let table: DisplayGammaTable
    }

    var currentDisplayID: CGDirectDisplayID = 1
    var applications: [Application] = []
    var applyError: DisplayColorError?
    var colorSyncRestoreCount = 0
    var recoveryCount = 0
    var grayscaleEnabled = false
    var grayscaleTint: GrayscaleTint = .neutral
    let tables: [CGDirectDisplayID: DisplayGammaTable]

    init() {
        let values = (0..<1_024).map { Float($0) / 1_023 }
        let baseline = try! DisplayGammaTable(red: values, green: values, blue: values)
        tables = [1: baseline, 2: baseline]
    }

    func mainDisplayID() -> CGDirectDisplayID {
        currentDisplayID
    }

    func captureTable(for displayID: CGDirectDisplayID) throws -> DisplayGammaTable {
        guard let table = tables[displayID] else {
            throw DisplayColorError.invalidGammaTable
        }
        return table
    }

    func applyTable(_ table: DisplayGammaTable, to displayID: CGDirectDisplayID) throws {
        if let applyError {
            throw applyError
        }
        applications.append(Application(displayID: displayID, table: table))
    }

    func restoreColorSyncSettings() {
        colorSyncRestoreCount += 1
    }

    func setGrayscaleEnabled(_ enabled: Bool, tint: GrayscaleTint) {
        grayscaleEnabled = enabled
        grayscaleTint = tint
    }

    func isGrayscaleEnabled() -> Bool {
        grayscaleEnabled
    }

    func recoverInterruptedGrayscale() {
        recoveryCount += 1
    }
}
