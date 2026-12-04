import CoreGraphics
import Foundation

public protocol DisplayGammaProviding: AnyObject {
    func mainDisplayID() -> CGDirectDisplayID
    func captureTable(for displayID: CGDirectDisplayID) throws -> DisplayGammaTable
    func applyTable(_ table: DisplayGammaTable, to displayID: CGDirectDisplayID) throws

    /// Turn black & white on, and say which mechanism did it.
    func enableGrayscale() -> GrayscaleBackend
    /// Turn off black & white that ScreenGrade turned on. Never touches a
    /// Color Filter the person set up themselves.
    func disableGrayscale()
    /// True while ScreenGrade has black & white switched on.
    var ownsGrayscale: Bool { get }
    /// True while black & white ScreenGrade switched on is still in effect.
    func isOwnedGrayscaleStillActive() -> Bool
    /// Undo black & white left behind by a run that never got to clean up.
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

    public func enableGrayscale() -> GrayscaleBackend {
        onMain { DisplayGrayscale.enable() }
    }

    public func disableGrayscale() {
        onMain { DisplayGrayscale.disable() }
    }

    public var ownsGrayscale: Bool {
        onMain { DisplayGrayscale.isOwned }
    }

    public func isOwnedGrayscaleStillActive() -> Bool {
        onMain { DisplayGrayscale.isStillActive }
    }

    public func recoverInterruptedGrayscale() {
        onMain { DisplayGrayscale.recoverInterruptedGrayscale() }
    }

    private func onMain<T: Sendable>(_ work: @MainActor () -> T) -> T {
        if Thread.isMainThread {
            return MainActor.assumeIsolated { work() }
        }
        return DispatchQueue.main.sync {
            MainActor.assumeIsolated { work() }
        }
    }
}

/// What is actually on the screen right now, as far as ScreenGrade can tell.
public enum DisplayStatus: Equatable, Sendable {
    /// No look selected; ScreenGrade is not changing the screen.
    case off
    /// The selected look was written and read back from the display.
    case applied
    /// A look is selected but the screen is showing its own colours (pause or compare).
    case paused
    /// Something outside ScreenGrade changed the screen, and ScreenGrade stepped back
    /// instead of fighting it.
    case overridden(OverrideReason)
    /// The screen can't be read or graded right now.
    case unavailable(DisplayColorError)
}

public enum OverrideReason: Equatable, Sendable {
    /// Another app (or the system) keeps writing its own colour table.
    case anotherApp
    /// The black & white Color Filter was turned off outside ScreenGrade.
    case grayscaleTurnedOff
}

/// Owns everything ScreenGrade does to the main display.
///
/// It keeps three things apart that the first version conflated:
/// - the look the person **selected** (`selection`, `strength`, `isPaused`),
/// - the table ScreenGrade **wrote** and therefore owns (`written`),
/// - and what the display **shows** (`status`, verified by reading it back).
///
/// It never calls `CGDisplayRestoreColorSyncSettings()`: that resets every
/// display, clobbers other apps' adjustments, and with some ICC profiles has a
/// long-standing bug that leaves the screen black.
public final class DisplayColorController {
    public private(set) var selection: ColorPreset = .neutral
    public private(set) var strength: Float = 1
    public private(set) var isPaused = false
    public private(set) var status: DisplayStatus = .off
    public private(set) var displayID: CGDirectDisplayID

    /// Read-back may be quantised by the display hardware; two 8-bit steps of
    /// slack still catches every real override.
    public static let matchTolerance: Float = 2.0 / 255
    /// How many times in a minute macOS may reset the screen before ScreenGrade
    /// stops re-applying and reports the conflict instead.
    public static let maxResetsPerMinute = 5

    private let provider: any DisplayGammaProviding
    private let now: () -> Date
    /// The display's colours without ScreenGrade: what "Off" means.
    private var baseline: DisplayGammaTable?
    /// The table ScreenGrade last wrote and still owns. Nil when ScreenGrade is
    /// not responsible for what the display shows.
    private var written: DisplayGammaTable?
    private var foreignStrikes = 0
    private var recentResets: [Date] = []

    public init(
        provider: any DisplayGammaProviding = CoreGraphicsDisplayGammaProvider(),
        now: @escaping () -> Date = Date.init
    ) {
        self.provider = provider
        self.now = now

        // First, before anything that can fail: a previous run may have been
        // killed while black & white was on, leaving the system-wide filter set.
        provider.recoverInterruptedGrayscale()

        displayID = provider.mainDisplayID()
        do {
            baseline = try provider.captureTable(for: displayID)
        } catch {
            status = .unavailable(Self.colorError(error))
        }
    }

    public var ownsDisplay: Bool {
        written != nil
    }

    // MARK: - Choices

    /// Select a look (and optionally its strength) and show it. Selecting a look
    /// also ends a pause. On failure the previous selection is kept.
    public func select(_ preset: ColorPreset, strength newStrength: Float? = nil) throws {
        let previous = (selection, strength, isPaused)
        let requestedStrength = newStrength.map(Self.clampStrength) ?? strength

        if preset == selection, requestedStrength == strength, !isPaused, status == .applied {
            return // Nothing to do; don't rewrite the display for a repeat tap.
        }

        selection = preset
        strength = requestedStrength
        isPaused = false
        do {
            try render()
        } catch {
            (selection, strength, isPaused) = previous
            throw error
        }
    }

    /// Change the strength of the selected look.
    public func setStrength(_ newStrength: Float) throws {
        let previous = strength
        strength = Self.clampStrength(newStrength)
        guard selection != .neutral, !isPaused, strength != previous else {
            return
        }
        do {
            try render()
        } catch {
            strength = previous
            throw error
        }
    }

    /// Show the screen's own colours without forgetting the selected look.
    public func setPaused(_ paused: Bool) throws {
        guard selection != .neutral, paused != isPaused else {
            return
        }
        isPaused = paused
        do {
            try render()
        } catch {
            isPaused = !paused
            throw error
        }
    }

    /// After an override or an unavailable display, try the selected look again.
    public func retry() throws {
        foreignStrikes = 0
        recentResets = []
        if baseline == nil {
            baseline = try capture()
        }
        try render()
    }

    // MARK: - Keeping the screen honest

    /// Compare the display against what ScreenGrade expects and react.
    ///
    /// - `afterSystemEvent`: true when called in the seconds after a wake,
    ///   display reconfiguration, or colour-profile change. In that window a
    ///   new table is most likely macOS installing a new profile curve, so it is
    ///   adopted as the new "Off" and the look is rebuilt on top of it. Outside
    ///   that window a new table means another app, which ScreenGrade challenges
    ///   once and then yields to.
    public func reconcile(afterSystemEvent: Bool) throws {
        if provider.mainDisplayID() != displayID {
            try switchToMainDisplay()
            return
        }

        let current: DisplayGammaTable
        do {
            current = try capture()
        } catch {
            if written != nil || baseline == nil {
                written = nil
                status = .unavailable(Self.colorError(error))
            }
            return
        }

        // Recovering from a display that could not be read earlier.
        guard let baseline else {
            self.baseline = current
            try render()
            return
        }

        guard let written else {
            // ScreenGrade owns nothing on the display. Keep "Off" in step with the
            // system (a new profile, another app's adjustment) so a later look
            // builds on what the screen really shows, and so quitting never
            // writes back something stale. While overridden, wait for the person.
            if case .overridden = status { return }
            if current.maxDifference(to: baseline) > Self.matchTolerance {
                self.baseline = current
            }
            // A display that was briefly unreadable (asleep, mid-reconnect) is
            // readable again: bring the selected look back by itself.
            if case let .unavailable(error) = status, error != .didNotStick {
                try render()
            }
            return
        }

        if selection.forcesGrayscale, !isPaused, provider.ownsGrayscale,
           !provider.isOwnedGrayscaleStillActive() {
            // Turned off in System Settings. That was a deliberate choice; respect it.
            provider.disableGrayscale()
            status = .overridden(.grayscaleTurnedOff)
            return
        }

        if current.maxDifference(to: written) <= Self.matchTolerance {
            foreignStrikes = 0
            return
        }

        if current.maxDifference(to: baseline) <= Self.matchTolerance {
            // macOS put the display back to its own colours (wake, mode change).
            // Re-apply — but a reset storm means something keeps fighting us.
            let cutoff = now().addingTimeInterval(-60)
            recentResets = recentResets.filter { $0 > cutoff } + [now()]
            if recentResets.count > Self.maxResetsPerMinute {
                yield()
                return
            }
            try rewrite(written)
            return
        }

        if afterSystemEvent {
            self.baseline = current
            self.written = nil
            try render()
            return
        }

        foreignStrikes += 1
        if foreignStrikes >= 2 {
            yield()
            return
        }
        try rewrite(written)
    }

    /// The main display changed (menu bar moved, screen unplugged, clamshell).
    public func switchToMainDisplay() throws {
        let newDisplayID = provider.mainDisplayID()
        guard newDisplayID != displayID else {
            try reconcile(afterSystemEvent: true)
            return
        }

        // Capture the new display before touching anything, so a failure cannot
        // leave the controller pointing at the old display with a stale status.
        let newBaseline: DisplayGammaTable?
        var captureError: Error?
        do {
            newBaseline = try provider.captureTable(for: newDisplayID)
        } catch {
            newBaseline = nil
            captureError = error
        }

        // Hand the old display back. It may already be unplugged; that's fine,
        // and it is never a reason to reset every other display.
        if written != nil, let baseline {
            try? provider.applyTable(baseline, to: displayID)
        }

        displayID = newDisplayID
        baseline = newBaseline
        written = nil
        foreignStrikes = 0
        recentResets = []

        if let captureError {
            if provider.ownsGrayscale {
                provider.disableGrayscale()
            }
            status = .unavailable(Self.colorError(captureError))
            throw captureError
        }
        try render()
    }

    /// Hand the display back on quit. Writes only what ScreenGrade owns.
    public func shutdown() {
        if provider.ownsGrayscale {
            provider.disableGrayscale()
        }
        if written != nil, let baseline {
            try? provider.applyTable(baseline, to: displayID)
        }
        written = nil
        status = .off
    }

    // MARK: - Rendering

    private func render() throws {
        let target = isPaused ? ColorPreset.neutral : selection

        guard target != .neutral else {
            if provider.ownsGrayscale {
                provider.disableGrayscale()
            }
            if written != nil, let baseline {
                try write(baseline)
            }
            written = nil
            foreignStrikes = 0
            status = selection == .neutral ? .off : .paused
            return
        }

        if baseline == nil {
            baseline = try capture()
        }
        guard let baseline else { return }

        let table = try LUTGenerator.makeTable(from: baseline, preset: target, strength: strength)
        let previouslyWritten = written

        // Curve first, filter second: turning grayscale on before the curve
        // lands shows a visible two-step change.
        try write(table)

        if target.forcesGrayscale {
            if provider.enableGrayscale() == .unavailable {
                try? write(previouslyWritten ?? baseline)
                written = previouslyWritten
                throw DisplayColorError.grayscaleUnavailable
            }
        } else if provider.ownsGrayscale {
            provider.disableGrayscale()
        }

        foreignStrikes = 0
        status = .applied
    }

    /// Write a table and confirm the display kept it.
    private func write(_ table: DisplayGammaTable) throws {
        do {
            try provider.applyTable(table, to: displayID)
        } catch {
            throw Self.colorError(error)
        }
        if let readBack = try? provider.captureTable(for: displayID),
           readBack.maxDifference(to: table) > Self.matchTolerance {
            written = nil
            status = .unavailable(.didNotStick)
            throw DisplayColorError.didNotStick
        }
        written = table
    }

    private func rewrite(_ table: DisplayGammaTable) throws {
        do {
            try write(table)
            status = .applied
        } catch {
            if case .unavailable = status {} else {
                status = .unavailable(Self.colorError(error))
            }
            throw error
        }
    }

    private func yield() {
        written = nil
        status = .overridden(.anotherApp)
    }

    private func capture() throws -> DisplayGammaTable {
        do {
            return try provider.captureTable(for: displayID)
        } catch {
            throw Self.colorError(error)
        }
    }

    private static func clampStrength(_ value: Float) -> Float {
        guard value.isFinite else { return 1 }
        return min(max(value, 0), 1)
    }

    private static func colorError(_ error: Error) -> DisplayColorError {
        (error as? DisplayColorError) ?? .applyFailed(-1)
    }
}
