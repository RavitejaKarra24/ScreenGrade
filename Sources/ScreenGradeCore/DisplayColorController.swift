import CoreGraphics
import Foundation

@MainActor
public protocol DisplayGammaProviding: AnyObject {
    func mainDisplayID() -> CGDirectDisplayID
    func isDisplayActive(_ displayID: CGDirectDisplayID) -> Bool
    func captureTable(for displayID: CGDirectDisplayID) throws -> DisplayGammaTable
    func applyTable(_ table: DisplayGammaTable, to displayID: CGDirectDisplayID) throws

    /// Turn black & white on at `intensity` in `(0, 1]`, and say which mechanism did it.
    func enableGrayscale(intensity: Double) -> GrayscaleBackend
    /// Turn off black & white that ScreenGrade turned on. Never touches a
    /// Color Filter the person set up themselves. Returns true if restored and
    /// verified (or confirmed already changed by the user).
    @discardableResult
    func disableGrayscale() -> Bool
    /// True while ScreenGrade owns an active black & white filter/overlay.
    var ownsGrayscale: Bool { get }
    /// The backend currently producing grayscale, if any.
    var activeGrayscaleBackend: GrayscaleBackend? { get }
    /// True while black & white ScreenGrade switched on is still in effect.
    func isOwnedGrayscaleStillActive() -> Bool
    /// Undo black & white left behind by a run that never got to clean up.
    @discardableResult
    func recoverInterruptedGrayscale() -> Bool
    /// True if a retained grayscale recovery record still needs attention.
    var hasPendingGrayscaleRecovery: Bool { get }
    /// Discard a retained grayscale recovery record after manual resolution.
    func discardGrayscaleRecoveryRecord()
}

public extension DisplayGammaProviding {
    func isDisplayActive(_ displayID: CGDirectDisplayID) -> Bool {
        true
    }

    func enableGrayscale() -> GrayscaleBackend {
        enableGrayscale(intensity: 1)
    }

    var activeGrayscaleBackend: GrayscaleBackend? {
        ownsGrayscale ? .systemFilter : nil
    }

    var hasPendingGrayscaleRecovery: Bool {
        false
    }

    func discardGrayscaleRecoveryRecord() {}
}

@MainActor
public final class CoreGraphicsDisplayGammaProvider: DisplayGammaProviding {
    public init() {}

    public func mainDisplayID() -> CGDirectDisplayID {
        CGMainDisplayID()
    }

    public func isDisplayActive(_ displayID: CGDirectDisplayID) -> Bool {
        CGDisplayIsOnline(displayID) != 0 && CGDisplayIsActive(displayID) != 0
    }

    public func captureTable(for displayID: CGDirectDisplayID) throws -> DisplayGammaTable {
        let capacity = CGDisplayGammaTableCapacity(displayID)
        guard capacity >= 2 else {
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
        guard sampleCount >= 2, sampleCount <= capacity else {
            throw DisplayColorError.invalidGammaTable
        }

        let count = Int(sampleCount)
        if count == Int(capacity) {
            return try DisplayGammaTable(red: red, green: green, blue: blue)
        }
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

    public func enableGrayscale(intensity: Double) -> GrayscaleBackend {
        DisplayGrayscale.enable(intensity: intensity)
    }

    @discardableResult
    public func disableGrayscale() -> Bool {
        DisplayGrayscale.disable()
    }

    public var ownsGrayscale: Bool {
        DisplayGrayscale.isOwned
    }

    public var activeGrayscaleBackend: GrayscaleBackend? {
        DisplayGrayscale.activeBackend
    }

    public func isOwnedGrayscaleStillActive() -> Bool {
        DisplayGrayscale.isStillActive
    }

    @discardableResult
    public func recoverInterruptedGrayscale() -> Bool {
        DisplayGrayscale.recoverInterruptedGrayscale()
    }

    public var hasPendingGrayscaleRecovery: Bool {
        DisplayGrayscale.hasPendingRecoveryRecord
    }

    public func discardGrayscaleRecoveryRecord() {
        DisplayGrayscale.discardRecoveryRecord()
    }
}

/// What is actually on the screen right now, as far as ScreenGrade can tell.
public enum DisplayStatus: Equatable, Sendable {
    /// No look selected; ScreenGrade is not changing the screen.
    case off
    /// The selected look was written and verified on the display (or cleanly released at 0%).
    case applied
    /// The look was written, but read-back verification failed so ScreenGrade cannot
    /// confirm what the screen kept yet.
    case unverified(DisplayColorError)
    /// A look is selected but the screen is showing its own colours (pause or compare).
    case paused
    /// Something outside ScreenGrade changed the screen, and ScreenGrade stepped back
    /// instead of fighting it.
    case overridden(OverrideReason)
    /// The screen can't be read or graded right now.
    case unavailable(DisplayColorError)
    /// One component could not be cleanly restored or rolled back.
    case degraded(DisplayColorError)
}

public enum OverrideReason: Equatable, Sendable {
    /// Another app (or the system) keeps writing its own colour table.
    case anotherApp
    /// The black & white Color Filter was turned off or altered outside ScreenGrade.
    case grayscaleTurnedOff
}

/// Why a reconciliation check is running, so confirmed profile changes can be
/// distinguished from wake/reconfiguration events and periodic polls.
public enum ReconcileTrigger: Equatable, Sendable {
    case periodic
    case systemEvent
    case displayProfileChange
}

/// Owns everything ScreenGrade does to the main display.
///
/// It separates:
/// - user intent (`selection`, `strength`, `isPaused`),
/// - gamma ownership (`unowned`, `ownedVerified`, `ownedUnverified`, `uncertain`),
/// - grayscale ownership (delegated to `DisplayGammaProviding`),
/// - and verified display state (`status`).
///
/// It never calls `CGDisplayRestoreColorSyncSettings()`: that resets every
/// display, clobbers other apps' adjustments, and with some ICC profiles has a
/// long-standing bug that leaves the screen black.
@MainActor
public final class DisplayColorController {
    public private(set) var selection: ColorPreset = .neutral
    public private(set) var strength: Float = 1
    public private(set) var isPaused = false
    public private(set) var status: DisplayStatus = .off
    public private(set) var displayID: CGDirectDisplayID
    /// When selecting a look from Off fails (for example `.didNotStick`), the
    /// requested preset is remembered so `retry()` retries that look instead of Off.
    public private(set) var pendingRetrySelection: (preset: ColorPreset, strength: Float)?
    /// Non-nil when handing back a still-connected display failed during a main-display switch.
    public private(set) var lastHandoffWarning: String?

    /// Read-back may be quantised by the display hardware; two 8-bit steps of
    /// slack still catches every real override.
    public static let matchTolerance: Float = 2.0 / 255
    /// Minimum table difference expected to move on 10-bit+ LUT read-back.
    /// Catches ignored subtle writes (e.g. 10% Natural Punch) that fall inside `matchTolerance`.
    public static let measurableChangeFloor: Float = 1.0 / 1024
    /// How many times in a minute macOS may reset the screen before ScreenGrade
    /// stops re-applying and reports the conflict instead.
    public static let maxResetsPerMinute = 5

    private enum GammaOwnership {
        case unowned
        case ownedVerified(DisplayGammaTable)
        case ownedUnverified(DisplayGammaTable)
        case uncertain(lastWritten: DisplayGammaTable)

        var table: DisplayGammaTable? {
            switch self {
            case .unowned: nil
            case let .ownedVerified(t), let .ownedUnverified(t), let .uncertain(t): t
            }
        }

        var isActivelyOwned: Bool {
            switch self {
            case .ownedVerified, .ownedUnverified: true
            case .unowned, .uncertain: false
            }
        }
    }

    private enum WriteOutcome {
        case verified
        case unverified(DisplayColorError)
    }

    private enum RestoreOutcome {
        case restored
        case alreadyRestored
        case preservedForeign(DisplayGammaTable)
        case failed(DisplayColorError, keptOwnershipUncertain: Bool)
    }

    private let provider: any DisplayGammaProviding
    private let monotonicNow: () -> TimeInterval
    /// The display's colours without ScreenGrade: what "Off" means.
    private var baseline: DisplayGammaTable?
    /// Tracks ownership of the display's gamma table across read failures.
    private var gammaOwnership: GammaOwnership = .unowned
    /// Cached full-strength table for `(baseline, preset)` so strength drags
    /// only execute a single linear blend pass.
    private var fullTableCache: (baseline: DisplayGammaTable, preset: ColorPreset, table: DisplayGammaTable)?
    /// Monotonic timestamps of recent foreign-table detections within 60 seconds.
    private var foreignStrikeTimes: [TimeInterval] = []
    /// Monotonic timestamps of recent baseline resets within 60 seconds.
    private var recentResets: [TimeInterval] = []
    /// Prevents repeated rebasing on back-to-back system-event checks if a
    /// competing app writes multiple curves during a wake window.
    private var systemEventRebased = false

    public init(
        provider: any DisplayGammaProviding = CoreGraphicsDisplayGammaProvider(),
        now: (() -> Date)? = nil,
        monotonicNow: (() -> TimeInterval)? = nil
    ) {
        self.provider = provider
        if let monotonicNow {
            self.monotonicNow = monotonicNow
        } else if let now {
            self.monotonicNow = { now().timeIntervalSinceReferenceDate }
        } else {
            self.monotonicNow = { ProcessInfo.processInfo.systemUptime }
        }

        // First, before anything that can fail: a previous run may have been
        // killed while black & white was on, leaving the system-wide filter set.
        let recovered = provider.recoverInterruptedGrayscale()

        displayID = provider.mainDisplayID()
        do {
            baseline = try provider.captureTable(for: displayID)
            if !recovered && provider.hasPendingGrayscaleRecovery {
                status = .degraded(.grayscaleRestoreFailed)
            }
        } catch {
            status = .unavailable(Self.colorError(error, default: .captureFailed(-1)))
        }
    }

    public var ownsDisplay: Bool {
        gammaOwnership.isActivelyOwned
    }

    public var activeGrayscaleBackend: GrayscaleBackend? {
        provider.activeGrayscaleBackend
    }

    public var hasPendingGrayscaleRecovery: Bool {
        provider.hasPendingGrayscaleRecovery
    }

    public func discardGrayscaleRecoveryRecord() {
        provider.discardGrayscaleRecoveryRecord()
        if case .degraded(.grayscaleRestoreFailed) = status {
            status = selection == .neutral ? .off : (isPaused ? .paused : .applied)
        }
    }

    // MARK: - Choices

    /// Select a look (and optionally its strength) and show it. Selecting a look
    /// also ends a pause. On failure the previous selection is kept.
    public func select(_ preset: ColorPreset, strength newStrength: Float? = nil) throws {
        let previous = (selection, strength, isPaused)
        let requestedStrength = newStrength.map(Self.clampStrength) ?? strength

        if preset == selection, requestedStrength == strength, !isPaused,
           status == .applied, pendingRetrySelection == nil {
            return // Nothing to do; don't rewrite the display for a repeat tap.
        }

        foreignStrikeTimes = []
        recentResets = []
        systemEventRebased = false
        lastHandoffWarning = nil

        selection = preset
        strength = requestedStrength
        isPaused = false
        do {
            try render(refreshBaselineIfUnowned: true, verify: true)
            pendingRetrySelection = nil
        } catch {
            (selection, strength, isPaused) = previous
            if previous.0 == .neutral, preset != .neutral {
                pendingRetrySelection = (preset, requestedStrength)
            }
            throw error
        }
    }

    /// Change the strength of the selected look.
    ///
    /// While paused, overridden, or unavailable, the new strength is staged
    /// without fighting the screen; resuming or retrying applies it.
    public func setStrength(_ newStrength: Float, verify: Bool = true) throws {
        let clamped = Self.clampStrength(newStrength)
        let previous = strength
        guard selection != .neutral else {
            strength = clamped
            return
        }
        guard clamped != previous || (verify && isVerificationPending) else {
            return
        }

        if isPaused {
            strength = clamped
            return
        }
        switch status {
        case .overridden, .unavailable:
            // Stage the requested strength rather than silently fighting another
            // app or bypassing an override without explicit retry.
            strength = clamped
            return
        default:
            break
        }

        strength = clamped
        do {
            try render(refreshBaselineIfUnowned: !ownsDisplay, verify: verify)
        } catch {
            strength = previous
            throw error
        }
    }

    private var isVerificationPending: Bool {
        if case .ownedUnverified = gammaOwnership { return true }
        return false
    }

    /// Show the screen's own colours without forgetting the selected look.
    public func setPaused(_ paused: Bool) throws {
        guard selection != .neutral, paused != isPaused else {
            return
        }
        let previous = isPaused
        isPaused = paused
        do {
            try render(refreshBaselineIfUnowned: !paused, verify: true)
        } catch {
            isPaused = previous
            throw error
        }
    }

    /// After an override, an unavailable display, or a failed initial selection,
    /// try the intended look again.
    public func retry() throws {
        foreignStrikeTimes = []
        recentResets = []
        systemEventRebased = false
        lastHandoffWarning = nil

        if selection == .neutral, let pending = pendingRetrySelection {
            try select(pending.preset, strength: pending.strength)
            return
        }

        if selection == .neutral {
            baseline = try capture()
            fullTableCache = nil
            status = .off
            return
        }

        try render(refreshBaselineIfUnowned: true, verify: true)
    }

    // MARK: - Keeping the screen honest

    /// Compatibility overload forwarding to `reconcile(trigger:)`.
    public func reconcile(afterSystemEvent: Bool) throws {
        try reconcile(trigger: afterSystemEvent ? .systemEvent : .periodic)
    }

    /// Compare the display against what ScreenGrade expects and react.
    public func reconcile(trigger: ReconcileTrigger) throws {
        if trigger == .displayProfileChange || trigger == .systemEvent {
            // Allow at most one rebase per system event burst unless another
            // explicit profile change arrives.
            if trigger == .displayProfileChange {
                systemEventRebased = false
            }
        }

        if provider.mainDisplayID() != displayID {
            try switchToMainDisplay()
            return
        }

        // Preserve user/external overrides across wake and system events until
        // the user explicitly clicks Re-apply or selects a new look.
        if case .overridden = status {
            return
        }

        // While paused we own nothing and will refresh the baseline on resume;
        // do not silently overwrite `baseline` with a foreign curve in the meantime.
        if selection != .neutral, isPaused {
            return
        }

        let current: DisplayGammaTable
        do {
            current = try capture()
        } catch {
            let colorErr = Self.colorError(error, default: .captureFailed(-1))
            switch gammaOwnership {
            case let .ownedVerified(table), let .ownedUnverified(table):
                // Preserve last known baseline & written table as uncertain so a
                // transient read error never makes us adopt our own grade as baseline.
                gammaOwnership = .uncertain(lastWritten: table)
                status = .unavailable(colorErr)
            case .uncertain:
                status = .unavailable(colorErr)
            case .unowned:
                if baseline == nil || selection != .neutral {
                    status = .unavailable(colorErr)
                }
            }
            return
        }

        // Recovering from a display that could not be read at startup.
        guard let currentBaseline = baseline else {
            baseline = current
            fullTableCache = nil
            if selection == .neutral {
                status = .off
            } else {
                try render(refreshBaselineIfUnowned: false, verify: true)
            }
            return
        }

        // Recovering from a transient read error where we preserved lastWritten.
        if case let .uncertain(lastWritten) = gammaOwnership {
            if current.maxDifference(to: lastWritten) <= Self.matchTolerance {
                gammaOwnership = .ownedVerified(lastWritten)
                if selection.forcesGrayscale, strength > 0, provider.ownsGrayscale,
                   !provider.isOwnedGrayscaleStillActive() {
                    handleGrayscaleTurnedOffExternally()
                    return
                }
                status = .applied
                return
            }
            if current.maxDifference(to: currentBaseline) <= Self.matchTolerance {
                gammaOwnership = .ownedVerified(lastWritten)
                try handleBaselineReset(rewriting: lastWritten, previousTable: current)
                return
            }
            // A third table appeared while unreadable: classify using lastWritten
            // rather than adopting our own grade.
            gammaOwnership = .ownedVerified(lastWritten)
        }

        guard let expected = gammaOwnership.table else {
            // ScreenGrade owns no gamma table on the display.
            if selection == .neutral {
                if current.maxDifference(to: currentBaseline) > Self.matchTolerance {
                    baseline = current
                    fullTableCache = nil
                }
                if case .unavailable = status {
                    status = .off
                }
                return
            }

            if strength == 0 {
                if current.maxDifference(to: currentBaseline) > Self.matchTolerance {
                    baseline = current
                    fullTableCache = nil
                }
                status = .applied
                return
            }

            // A display that was briefly unreadable is readable again: bring the
            // selected look back automatically (except after `.didNotStick`).
            if case let .unavailable(error) = status, error != .didNotStick {
                baseline = current
                fullTableCache = nil
                try render(refreshBaselineIfUnowned: false, verify: true)
            }
            return
        }

        if selection.forcesGrayscale, strength > 0, !isPaused, provider.ownsGrayscale,
           !provider.isOwnedGrayscaleStillActive() {
            handleGrayscaleTurnedOffExternally()
            return
        }

        if current.maxDifference(to: expected) <= Self.matchTolerance {
            // Confirm verified ownership and clear stale unverified/unavailable status.
            gammaOwnership = .ownedVerified(expected)
            if status != .applied {
                status = .applied
            }
            return
        }

        if current.maxDifference(to: currentBaseline) <= Self.matchTolerance {
            try handleBaselineReset(rewriting: expected, previousTable: current)
            return
        }

        if trigger == .displayProfileChange || (trigger == .systemEvent && !systemEventRebased) {
            if trigger == .systemEvent {
                systemEventRebased = true
            }
            baseline = current
            fullTableCache = nil
            gammaOwnership = .unowned
            try render(refreshBaselineIfUnowned: false, verify: true)
            return
        }

        let nowTime = monotonicNow()
        let cutoff = nowTime - 60
        foreignStrikeTimes = foreignStrikeTimes.filter { $0 > cutoff } + [nowTime]
        if foreignStrikeTimes.count >= 2 {
            yield()
            return
        }
        try rewrite(expected, previousTable: current)
    }

    /// The main display changed (menu bar moved, screen unplugged, clamshell).
    public func switchToMainDisplay() throws {
        let newDisplayID = provider.mainDisplayID()
        guard newDisplayID != displayID else {
            try reconcile(trigger: .systemEvent)
            return
        }

        let preservedOverride: OverrideReason?
        if case let .overridden(reason) = status {
            preservedOverride = reason
        } else {
            preservedOverride = nil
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

        // Hand the old display back safely: check ownership before writing so we
        // never overwrite a newer calibration on the old display, and distinguish
        // unplugged displays from still-active monitors that reject restoration.
        let oldDisplayID = displayID
        lastHandoffWarning = nil
        if let tracked = gammaOwnership.table, let oldBaseline = baseline {
            let outcome = restoreOwnedGammaIfUnchanged(
                on: oldDisplayID,
                expected: tracked,
                baseline: oldBaseline
            )
            if case let .failed(error, _) = outcome, provider.isDisplayActive(oldDisplayID) {
                lastHandoffWarning = error.errorDescription
            }
        }

        displayID = newDisplayID
        baseline = newBaseline
        fullTableCache = nil
        gammaOwnership = .unowned
        foreignStrikeTimes = []
        recentResets = []
        systemEventRebased = false

        if let preservedOverride {
            if provider.ownsGrayscale {
                _ = provider.disableGrayscale()
            }
            status = .overridden(preservedOverride)
            return
        }

        if let captureError {
            if provider.ownsGrayscale {
                _ = provider.disableGrayscale()
            }
            status = .unavailable(Self.colorError(captureError, default: .captureFailed(-1)))
            throw captureError
        }

        if selection == .neutral {
            status = .off
            return
        }
        if isPaused {
            status = .paused
            return
        }

        try render(refreshBaselineIfUnowned: false, verify: true)
    }

    /// Hand the display back on quit. Checks live ownership before restoring so
    /// a newer calibration from another utility is never overwritten, and reports
    /// truthfully if the system grayscale filter could not be restored.
    public func shutdown() {
        if let tracked = gammaOwnership.table, let currentBaseline = baseline {
            _ = restoreOwnedGammaIfUnchanged(
                on: displayID,
                expected: tracked,
                baseline: currentBaseline
            )
        }
        let grayscaleRestored: Bool
        if provider.ownsGrayscale {
            grayscaleRestored = provider.disableGrayscale()
        } else {
            grayscaleRestored = true
        }
        gammaOwnership = .unowned
        fullTableCache = nil
        status = grayscaleRestored ? .off : .degraded(.grayscaleRestoreFailed)
    }

    // MARK: - Rendering

    private func render(refreshBaselineIfUnowned: Bool, verify: Bool) throws {
        let target = (isPaused || strength == 0) ? ColorPreset.neutral : selection

        guard target != .neutral else {
            // Restore gamma FIRST before disabling grayscale, so a failed gamma
            // restore never leaves a B&W preset half-applied in color.
            if let tracked = gammaOwnership.table, let currentBaseline = baseline {
                switch restoreOwnedGammaIfUnchanged(on: displayID, expected: tracked, baseline: currentBaseline) {
                case .restored, .alreadyRestored:
                    gammaOwnership = .unowned
                case let .preservedForeign(live):
                    baseline = live
                    fullTableCache = nil
                    gammaOwnership = .unowned
                case let .failed(error, keptUncertain):
                    if keptUncertain {
                        gammaOwnership = .uncertain(lastWritten: tracked)
                    } else if error == .didNotStick {
                        gammaOwnership = .unowned
                        status = .unavailable(.didNotStick)
                    }
                    throw error
                }
            }

            if provider.ownsGrayscale {
                guard provider.disableGrayscale() else {
                    status = .degraded(.grayscaleRestoreFailed)
                    throw DisplayColorError.grayscaleRestoreFailed
                }
            }

            foreignStrikeTimes = []
            if selection == .neutral {
                status = .off
            } else if isPaused {
                status = .paused
            } else {
                // Active preset at 0% strength: display cleanly unowned.
                status = .applied
            }
            return
        }

        if baseline == nil || (refreshBaselineIfUnowned && !ownsDisplay) {
            let live: DisplayGammaTable
            do {
                live = try capture()
            } catch {
                let colorErr = Self.colorError(error, default: .captureFailed(-1))
                status = .unavailable(colorErr)
                throw colorErr
            }
            // Never adopt our own uncertain grade as the fresh baseline.
            if case let .uncertain(lastWritten) = gammaOwnership,
               live.maxDifference(to: lastWritten) <= Self.matchTolerance,
               baseline != nil {
                gammaOwnership = .ownedVerified(lastWritten)
            } else {
                baseline = live
                fullTableCache = nil
                if case .uncertain = gammaOwnership {
                    gammaOwnership = .unowned
                }
            }
        }
        guard let currentBaseline = baseline else {
            let err = DisplayColorError.invalidGammaTable
            status = .unavailable(err)
            throw err
        }

        let table = try makeCachedTable(from: currentBaseline, preset: target, strength: strength)
        let previousOwnership = gammaOwnership
        let previousTable = previousOwnership.table ?? currentBaseline

        // Curve first, filter second: turning grayscale on before the curve
        // lands shows a visible two-step change.
        let writeOutcome: WriteOutcome
        do {
            writeOutcome = try write(table, previousTable: previousTable, verify: verify)
        } catch {
            let colorErr = Self.colorError(error, default: .applyFailed(-1))
            if !previousOwnership.isActivelyOwned {
                status = .unavailable(colorErr)
            }
            throw colorErr
        }

        if target.forcesGrayscale {
            if provider.enableGrayscale(intensity: Double(strength)) == .unavailable {
                // Roll back the gamma curve and record ownership honestly based on
                // whether rollback actually succeeded.
                do {
                    let rollbackOutcome = try write(previousTable, previousTable: table, verify: true)
                    switch rollbackOutcome {
                    case .verified:
                        if previousOwnership.isActivelyOwned {
                            gammaOwnership = previousOwnership
                            status = .applied
                        } else {
                            gammaOwnership = .unowned
                        }
                    case let .unverified(verifyErr):
                        gammaOwnership = .ownedUnverified(previousTable)
                        status = .unverified(verifyErr)
                    }
                } catch {
                    gammaOwnership = .uncertain(lastWritten: table)
                    status = .degraded(.grayscaleUnavailable)
                }
                throw DisplayColorError.grayscaleUnavailable
            }
        } else if provider.ownsGrayscale {
            guard provider.disableGrayscale() else {
                status = .degraded(.grayscaleRestoreFailed)
                throw DisplayColorError.grayscaleRestoreFailed
            }
        }

        foreignStrikeTimes = []
        switch writeOutcome {
        case .verified:
            status = .applied
        case let .unverified(verifyErr):
            status = .unverified(verifyErr)
        }
    }

    private func makeCachedTable(
        from currentBaseline: DisplayGammaTable,
        preset: ColorPreset,
        strength: Float
    ) throws -> DisplayGammaTable {
        guard strength.isFinite else {
            throw DisplayColorError.invalidParameters
        }
        let amount = min(max(strength, 0), 1)
        guard preset != .neutral, amount > 0 else {
            return currentBaseline
        }

        let fullTable: DisplayGammaTable
        if let cache = fullTableCache, cache.baseline == currentBaseline, cache.preset == preset {
            fullTable = cache.table
        } else {
            fullTable = try LUTGenerator.makeTable(from: currentBaseline, parameters: preset.parameters)
            fullTableCache = (currentBaseline, preset, fullTable)
        }

        guard amount < 1 else {
            return fullTable
        }
        return try LUTGenerator.blend(from: currentBaseline, to: fullTable, amount: amount)
    }

    /// Write a table and (unless deferred during live drag) confirm the display kept it.
    private func write(
        _ table: DisplayGammaTable,
        previousTable: DisplayGammaTable?,
        verify: Bool
    ) throws -> WriteOutcome {
        do {
            try provider.applyTable(table, to: displayID)
        } catch {
            throw Self.colorError(error, default: .applyFailed(-1))
        }

        guard verify else {
            gammaOwnership = .ownedUnverified(table)
            return .verified
        }

        let readBack: DisplayGammaTable
        do {
            readBack = try provider.captureTable(for: displayID)
        } catch {
            let colorErr = Self.colorError(error, default: .captureFailed(-1))
            gammaOwnership = .ownedUnverified(table)
            return .unverified(colorErr)
        }

        if readBack.maxDifference(to: table) > Self.matchTolerance {
            gammaOwnership = .unowned
            status = .unavailable(.didNotStick)
            throw DisplayColorError.didNotStick
        }

        // Catch subtle ignored writes whose full delta fits inside `matchTolerance`
        // by verifying the display actually moved away from `previousTable`.
        if let previousTable {
            let expectedDelta = table.maxDifference(to: previousTable)
            if expectedDelta >= Self.measurableChangeFloor {
                let movedFromPrevious = readBack.maxDifference(to: previousTable)
                let residualToTarget = readBack.maxDifference(to: table)
                if movedFromPrevious < expectedDelta * 0.25 && residualToTarget >= expectedDelta * 0.75 {
                    gammaOwnership = .unowned
                    status = .unavailable(.didNotStick)
                    throw DisplayColorError.didNotStick
                }
            }
        }

        gammaOwnership = .ownedVerified(table)
        return .verified
    }

    private func rewrite(_ table: DisplayGammaTable, previousTable: DisplayGammaTable) throws {
        do {
            let outcome = try write(table, previousTable: previousTable, verify: true)
            switch outcome {
            case .verified:
                status = .applied
            case let .unverified(verifyErr):
                status = .unverified(verifyErr)
            }
        } catch {
            let colorErr = Self.colorError(error, default: .applyFailed(-1))
            if case .unavailable = status {} else {
                status = .unavailable(colorErr)
            }
            throw colorErr
        }
    }

    /// Compare the live table immediately before restoring `baseline`, so a newer
    /// calibration written by another app or ColorSync is never overwritten.
    private func restoreOwnedGammaIfUnchanged(
        on targetDisplayID: CGDirectDisplayID,
        expected: DisplayGammaTable,
        baseline: DisplayGammaTable
    ) -> RestoreOutcome {
        let live: DisplayGammaTable
        do {
            live = try provider.captureTable(for: targetDisplayID)
        } catch {
            return .failed(Self.colorError(error, default: .captureFailed(-1)), keptOwnershipUncertain: true)
        }

        if live.maxDifference(to: expected) > Self.matchTolerance {
            if live.maxDifference(to: baseline) <= Self.matchTolerance {
                return .alreadyRestored
            }
            return .preservedForeign(live)
        }

        do {
            try provider.applyTable(baseline, to: targetDisplayID)
        } catch {
            return .failed(Self.colorError(error, default: .applyFailed(-1)), keptOwnershipUncertain: false)
        }

        do {
            let readBack = try provider.captureTable(for: targetDisplayID)
            if readBack.maxDifference(to: baseline) > Self.matchTolerance {
                return .failed(.didNotStick, keptOwnershipUncertain: false)
            }
            let expectedDelta = baseline.maxDifference(to: live)
            if expectedDelta >= Self.measurableChangeFloor {
                let moved = readBack.maxDifference(to: live)
                let residual = readBack.maxDifference(to: baseline)
                if moved < expectedDelta * 0.25 && residual >= expectedDelta * 0.75 {
                    return .failed(.didNotStick, keptOwnershipUncertain: false)
                }
            }
        } catch {
            return .failed(Self.colorError(error, default: .captureFailed(-1)), keptOwnershipUncertain: true)
        }

        return .restored
    }

    private func handleBaselineReset(rewriting table: DisplayGammaTable, previousTable: DisplayGammaTable) throws {
        let nowTime = monotonicNow()
        let cutoff = nowTime - 60
        recentResets = recentResets.filter { $0 > cutoff } + [nowTime]
        if recentResets.count > Self.maxResetsPerMinute {
            yield()
            return
        }
        try rewrite(table, previousTable: previousTable)
    }

    private func handleGrayscaleTurnedOffExternally() {
        // The user changed or disabled Color Filters in System Settings. Honor
        // their choice, release grayscale ownership, and restore our owned gamma
        // curve if it is still unchanged so we don't leave a partial look behind.
        _ = provider.disableGrayscale()
        if let tracked = gammaOwnership.table, let currentBaseline = baseline {
            _ = restoreOwnedGammaIfUnchanged(on: displayID, expected: tracked, baseline: currentBaseline)
        }
        gammaOwnership = .unowned
        status = .overridden(.grayscaleTurnedOff)
    }

    private func yield() {
        gammaOwnership = .unowned
        // Release owned global grayscale too so ScreenGrade never promises to
        // step back while leaving the whole Mac stuck in black & white.
        if provider.ownsGrayscale {
            _ = provider.disableGrayscale()
        }
        status = .overridden(.anotherApp)
    }

    private func capture() throws -> DisplayGammaTable {
        do {
            return try provider.captureTable(for: displayID)
        } catch {
            throw Self.colorError(error, default: .captureFailed(-1))
        }
    }

    private static func clampStrength(_ value: Float) -> Float {
        guard value.isFinite else { return 1 }
        return min(max(value, 0), 1)
    }

    private static func colorError(_ error: Error, default fallback: DisplayColorError) -> DisplayColorError {
        (error as? DisplayColorError) ?? fallback
    }
}
