import CoreGraphics
import Foundation

public protocol DisplayGammaProviding: AnyObject {
    func mainDisplayID() -> CGDirectDisplayID
    func captureTable(for displayID: CGDirectDisplayID) throws -> DisplayGammaTable
    func applyTable(_ table: DisplayGammaTable, to displayID: CGDirectDisplayID) throws
    func restoreColorSyncSettings()
    func setGrayscaleEnabled(_ enabled: Bool, tint: GrayscaleTint)
    func isGrayscaleEnabled() -> Bool
    func recoverInterruptedGrayscale()
}

public final class CoreGraphicsDisplayGammaProvider: DisplayGammaProviding {
    public init() {}

    public func mainDisplayID() -> CGDirectDisplayID {
        CGMainDisplayID()
    }

    public func captureTable(for displayID: CGDirectDisplayID) throws -> DisplayGammaTable {
        let capacity = CGDisplayGammaTableCapacity(displayID)
        guard capacity > 0 else {
            throw DisplayColorError.invalidGammaCapacity
        }

        var red = [CGGammaValue](repeating: 0, count: Int(capacity))
        var green = [CGGammaValue](repeating: 0, count: Int(capacity))
        var blue = [CGGammaValue](repeating: 0, count: Int(capacity))
        var sampleCount: UInt32 = 0

        let result = red.withUnsafeMutableBufferPointer { redBuffer in
            green.withUnsafeMutableBufferPointer { greenBuffer in
                blue.withUnsafeMutableBufferPointer { blueBuffer in
                    CGGetDisplayTransferByTable(
                        displayID,
                        capacity,
                        redBuffer.baseAddress,
                        greenBuffer.baseAddress,
                        blueBuffer.baseAddress,
                        &sampleCount
                    )
                }
            }
        }

        guard result == .success else {
            throw DisplayColorError.captureFailed(result.rawValue)
        }
        guard sampleCount > 0, sampleCount <= capacity else {
            throw DisplayColorError.invalidGammaTable
        }

        let count = Int(sampleCount)
        return try DisplayGammaTable(
            red: Array(red.prefix(count)),
            green: Array(green.prefix(count)),
            blue: Array(blue.prefix(count))
        )
    }

    public func applyTable(
        _ table: DisplayGammaTable,
        to displayID: CGDirectDisplayID
    ) throws {
        let result = table.red.withUnsafeBufferPointer { redBuffer in
            table.green.withUnsafeBufferPointer { greenBuffer in
                table.blue.withUnsafeBufferPointer { blueBuffer in
                    CGSetDisplayTransferByTable(
                        displayID,
                        UInt32(table.sampleCount),
                        redBuffer.baseAddress,
                        greenBuffer.baseAddress,
                        blueBuffer.baseAddress
                    )
                }
            }
        }

        guard result == .success else {
            throw DisplayColorError.applyFailed(result.rawValue)
        }
    }

    public func restoreColorSyncSettings() {
        CGDisplayRestoreColorSyncSettings()
    }

    public func setGrayscaleEnabled(_ enabled: Bool, tint: GrayscaleTint) {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                DisplayGrayscale.setEnabled(enabled, tint: tint)
            }
        } else {
            DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    DisplayGrayscale.setEnabled(enabled, tint: tint)
                }
            }
        }
    }

    public func isGrayscaleEnabled() -> Bool {
        if Thread.isMainThread {
            return MainActor.assumeIsolated { DisplayGrayscale.isEnabled }
        }
        return DispatchQueue.main.sync {
            MainActor.assumeIsolated { DisplayGrayscale.isEnabled }
        }
    }

    public func recoverInterruptedGrayscale() {
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                DisplayGrayscale.recoverInterruptedGrayscale()
            }
        } else {
            DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    DisplayGrayscale.recoverInterruptedGrayscale()
                }
            }
        }
    }
}

public final class DisplayColorController {
    public private(set) var activePreset: ColorPreset = .neutral

    private let provider: any DisplayGammaProviding
    private var displayID: CGDirectDisplayID
    private var baseline: DisplayGammaTable

    public init(provider: any DisplayGammaProviding = CoreGraphicsDisplayGammaProvider()) throws {
        self.provider = provider
        let displayID = provider.mainDisplayID()
        self.displayID = displayID
        self.baseline = try provider.captureTable(for: displayID)

        // A previous run may have been killed while a mono look was active,
        // leaving the system-wide grayscale filter on. Clear it before we
        // capture any further state.
        provider.recoverInterruptedGrayscale()
    }

    public func apply(_ preset: ColorPreset) throws {
        let table = try LUTGenerator.makeTable(from: baseline, preset: preset)
        let previousGray = provider.isGrayscaleEnabled()
        let previousPreset = activePreset

        // Grayscale is a separate display-wide transform (not expressible with
        // per-channel gamma tables alone).
        provider.setGrayscaleEnabled(preset.forcesGrayscale, tint: preset.grayscaleTint)

        do {
            try provider.applyTable(table, to: displayID)
            activePreset = preset
        } catch {
            provider.setGrayscaleEnabled(previousGray, tint: previousPreset.grayscaleTint)
            throw error
        }
    }

    public func handleMainDisplayChange() throws {
        let newDisplayID = provider.mainDisplayID()
        guard newDisplayID != displayID else {
            // Same display, but this notification also fires for sleep/wake and
            // mode changes, which can reset the transfer table underneath us.
            // Re-assert the grade so the UI never claims a look that is gone.
            try reapplyActivePreset()
            return
        }

        restoreBaselineWithFallback()
        let newBaseline = try provider.captureTable(for: newDisplayID)
        let previousPreset = activePreset

        displayID = newDisplayID
        baseline = newBaseline

        do {
            let table = try LUTGenerator.makeTable(from: baseline, preset: previousPreset)
            provider.setGrayscaleEnabled(
                previousPreset.forcesGrayscale,
                tint: previousPreset.grayscaleTint
            )
            try provider.applyTable(table, to: displayID)
        } catch {
            restoreBaselineWithFallback()
            activePreset = .neutral
            throw error
        }
    }

    public func shutdown() {
        restoreBaselineWithFallback()
        activePreset = .neutral
    }

    private func reapplyActivePreset() throws {
        guard activePreset != .neutral else {
            return
        }
        let table = try LUTGenerator.makeTable(from: baseline, preset: activePreset)
        provider.setGrayscaleEnabled(
            activePreset.forcesGrayscale,
            tint: activePreset.grayscaleTint
        )
        try provider.applyTable(table, to: displayID)
    }

    private func restoreBaselineWithFallback() {
        provider.setGrayscaleEnabled(false, tint: .neutral)
        do {
            try provider.applyTable(baseline, to: displayID)
        } catch {
            provider.restoreColorSyncSettings()
        }
    }
}
