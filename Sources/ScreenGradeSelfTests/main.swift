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
    ("Dim levels lower peak output", {
        let result = try LUTGenerator.makeTable(from: identityTable(), preset: .dim)
        let deepResult = try LUTGenerator.makeTable(from: identityTable(), preset: .deepDim)
        try expect(abs(result.red.last! - 0.78) < 0.0001, "Dim red peak was incorrect")
        try expect(abs(result.green.last! - 0.78) < 0.0001, "Dim green peak was incorrect")
        try expect(abs(result.blue.last! - 0.78) < 0.0001, "Dim blue peak was incorrect")
        try expect(abs(deepResult.red.last! - 0.52) < 0.0001, "Deep Dim peak was incorrect")
    }),
    ("Warm Cinema reduces blue more than green", {
        let result = try LUTGenerator.makeTable(from: identityTable(), preset: .warmCinema)
        try expect(result.red.last! > result.green.last!, "Warm red should exceed green")
        try expect(result.green.last! > result.blue.last!, "Warm green should exceed blue")
    }),
    ("Cool Steel reduces red more than green", {
        let result = try LUTGenerator.makeTable(from: identityTable(), preset: .coolSteel)
        try expect(result.red.last! < result.green.last!, "Cool Steel red should be below green")
        try expect(result.green.last! < result.blue.last!, "Cool Steel green should be below blue")
    }),
    ("Natural Punch separates shadows and highlights", {
        let baseline = try identityTable()
        let result = try LUTGenerator.makeTable(from: baseline, preset: .naturalPunch)
        try expect(result.red[256] < baseline.red[256], "Natural Punch did not darken shadows")
        try expect(result.red[767] > baseline.red[767], "Natural Punch did not lift highlights")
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
    ("Controller applies a transformed preset", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        try controller.apply(.warmCinema)
        try expect(controller.activePreset == .warmCinema, "Active preset did not update")
        try expect(provider.applications.count == 1, "Expected exactly one display write")
        try expect(
            provider.applications[0].table.blue.last! < provider.applications[0].table.red.last!,
            "Controller did not write the transformed table"
        )
    }),
    ("Failed writes preserve the previous preset", {
        let provider = MockDisplayGammaProvider()
        let controller = try DisplayColorController(provider: provider)
        try controller.apply(.dim)
        provider.applyError = .applyFailed(1)

        do {
            try controller.apply(.coolSteel)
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
        try controller.apply(.coolSteel)
        provider.currentDisplayID = 2
        try controller.handleMainDisplayChange()
        try expect(controller.activePreset == .coolSteel, "Preset was not retained for the new display")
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
}
