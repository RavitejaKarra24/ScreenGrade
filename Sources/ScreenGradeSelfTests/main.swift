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
    ("Color grades respect the MacBook Air's calibrated white point", {
        for preset in ColorPreset.allCases where !preset.forcesGrayscale {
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
}
