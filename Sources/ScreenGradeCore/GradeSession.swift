import AppKit
import CoreGraphics
import Foundation
import Observation
import ServiceManagement

/// Full macOS Login Item status, preserving `.requiresApproval` distinctly from
/// disabled/unregistered so the UI can guide approval or removal accurately.
public enum LaunchAtLoginState: Equatable, Sendable {
    case enabled
    case requiresApproval
    case disabled
    case unavailable
}

/// Reason a system display event fired, preserving provenance for reconciliation.
public enum DisplayEventReason: Equatable, Sendable {
    case wakeOrReconfiguration
    case colorSyncProfileChanged
}

@MainActor
public protocol LoginItemManaging: AnyObject {
    var state: LaunchAtLoginState { get }
    func register() throws
    func unregister() throws
    func openSystemSettings()
}

@MainActor
public final class SystemLoginItemManager: LoginItemManaging {
    public init() {}

    public var state: LaunchAtLoginState {
        switch SMAppService.mainApp.status {
        case .enabled: .enabled
        case .requiresApproval: .requiresApproval
        case .notRegistered: .disabled
        case .notFound: .unavailable
        @unknown default: .unavailable
        }
    }

    public func register() throws {
        try SMAppService.mainApp.register()
    }

    public func unregister() throws {
        try SMAppService.mainApp.unregister()
    }

    public func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

@MainActor
public protocol DisplayContextProviding: AnyObject {
    func screenCount() -> Int
    func displayName(for displayID: CGDirectDisplayID) -> String
}

@MainActor
public final class SystemDisplayContextProvider: DisplayContextProviding {
    public init() {}

    public func screenCount() -> Int {
        max(1, NSScreen.screens.count)
    }

    public func displayName(for displayID: CGDirectDisplayID) -> String {
        let screen = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == displayID
        }
        if let name = screen?.localizedName, !name.isEmpty {
            return name
        }
        return CGDisplayIsBuiltin(displayID) != 0 ? "the built-in display" : "your main display"
    }
}

/// Everything the panel, the menu-bar icon, and the right-click menu show, and
/// every action they can take. The display itself is owned by
/// `DisplayColorController`; this layer adds memory (last look, strengths,
/// favourites), timing (pause timers, post-wake checks), and plain language.
@MainActor
@Observable
public final class GradeSession {
    public enum PauseMode: Equatable, Sendable {
        case none
        case manual
        case timed(until: Date, token: UUID)
    }

    // What is selected and what the screen shows.
    public private(set) var selection: ColorPreset = .neutral
    public private(set) var strength: Float = 1
    public private(set) var status: DisplayStatus = .off
    public private(set) var pauseMode: PauseMode = .none
    public private(set) var isComparing = false
    public private(set) var activeGrayscaleBackend: GrayscaleBackend?
    public private(set) var pendingRetryPreset: ColorPreset?
    public private(set) var handoffWarning: String?
    public private(set) var hasPendingGrayscaleRecovery = false

    // Messages and confirmations (settings errors kept separate from display errors).
    public private(set) var errorMessage: String?
    public private(set) var loginItemError: String?
    public private(set) var pendingMonoPreset: ColorPreset?

    // Preferences.
    public private(set) var favorites: [ColorPreset]
    public private(set) var launchAtLoginState: LaunchAtLoginState = .disabled

    // Display context, for honest footer copy.
    public private(set) var displayName = "your main display"
    public private(set) var screenCount = 1

    // Panel geometry & accessibility (not per-card hover, which stays view-local).
    public private(set) var panelHeight: CGFloat = 600
    public private(set) var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    private let controller: DisplayColorController
    private let defaults: UserDefaults
    private let loginItemManager: any LoginItemManaging
    private let displayContextProvider: any DisplayContextProviding
    private let now: () -> Date
    private var strengths: [String: Double]
    private var favoriteSet: Set<ColorPreset>
    private var lastDisplayID: CGDirectDisplayID
    private var pauseTimer: Timer?
    private var watchTimer: Timer?
    private var strengthPersistWorkItem: DispatchWorkItem?
    private var pendingChecks: [DispatchWorkItem] = []

    private enum Key {
        static let selection = "selection"
        static let strengths = "strengths"
        static let favorites = "favorites"
        static let monoAcknowledged = "monoAcknowledged"
        static let hasLaunchedBefore = "hasLaunchedBefore"
    }

    public static let defaultFavorites: [ColorPreset] = [.naturalPunch, .washedOutFix]

    public init(
        controller: DisplayColorController,
        defaults: UserDefaults = ScreenGradeDefaults.shared,
        loginItemManager: (any LoginItemManaging)? = nil,
        displayContextProvider: (any DisplayContextProviding)? = nil,
        now: @escaping () -> Date = Date.init
    ) {
        self.controller = controller
        self.defaults = defaults
        self.loginItemManager = loginItemManager ?? SystemLoginItemManager()
        self.displayContextProvider = displayContextProvider ?? SystemDisplayContextProvider()
        self.now = now
        self.lastDisplayID = controller.displayID

        // Normalize and migrate persisted strengths (finite values in 0...1).
        var normalizedStrengths: [String: Double] = [:]
        if let rawStrengths = defaults.dictionary(forKey: Key.strengths) {
            for (rawKey, rawValue) in rawStrengths {
                guard let preset = ColorPreset.migrated(from: rawKey), preset != .neutral else { continue }
                let numeric: Double?
                if let d = rawValue as? Double {
                    numeric = d
                } else if let n = rawValue as? NSNumber {
                    numeric = n.doubleValue
                } else {
                    numeric = nil
                }
                guard let numeric, numeric.isFinite else { continue }
                let clamped = min(max(numeric, 0), 1)
                // Prefer direct current key over a migrated retired key.
                if normalizedStrengths[preset.rawValue] == nil || rawKey == preset.rawValue {
                    normalizedStrengths[preset.rawValue] = clamped
                }
            }
        }
        self.strengths = normalizedStrengths

        // Migrate, deduplicate, and filter out `.neutral` from persisted favourites.
        if let stored = defaults.array(forKey: Key.favorites) as? [String] {
            var seen = Set<ColorPreset>()
            var loaded: [ColorPreset] = []
            for raw in stored {
                guard let preset = ColorPreset.migrated(from: raw),
                      preset != .neutral,
                      seen.insert(preset).inserted
                else { continue }
                loaded.append(preset)
            }
            self.favorites = loaded
            self.favoriteSet = seen
        } else {
            self.favorites = Self.defaultFavorites
            self.favoriteSet = Set(Self.defaultFavorites)
        }

        refreshLaunchAtLogin()
        refreshDisplayContext()
        sync()
    }

    // MARK: - Derived state

    public var isGrading: Bool {
        selection != .neutral
    }

    public var isPaused: Bool {
        pauseMode != .none
    }

    public var pausedUntil: Date? {
        if case let .timed(until, _) = pauseMode { return until }
        return nil
    }

    public var launchesAtLogin: Bool {
        launchAtLoginState == .enabled
    }

    public var isFirstLaunch: Bool {
        !defaults.bool(forKey: Key.hasLaunchedBefore)
    }

    public var needsAttention: Bool {
        switch status {
        case .overridden, .unavailable, .unverified, .degraded:
            return true
        default:
            return errorMessage != nil || loginItemError != nil || handoffWarning != nil || hasPendingGrayscaleRecovery
        }
    }

    public var canRetry: Bool {
        switch status {
        case .overridden, .unavailable, .unverified, .degraded:
            return true
        default:
            return pendingRetryPreset != nil
        }
    }

    public var retryTargetName: String? {
        if selection != .neutral { return selection.displayName }
        return pendingRetryPreset?.displayName
    }

    public var isStrengthStaged: Bool {
        guard isGrading, !isPaused else { return false }
        switch status {
        case .overridden, .unavailable: return true
        default: return false
        }
    }

    /// One line describing what the screen is doing right now.
    public var statusLine: String {
        if isComparing { return "Comparing — showing your screen’s own colours" }
        switch status {
        case .off:
            return "Off — your screen’s own colours"
        case .applied:
            let pct = Int((strength * 100).rounded())
            if pct == 0 {
                return "\(selection.displayName) · 0% (no change)"
            }
            return "\(selection.displayName) · \(pct)%"
        case .unverified:
            return "\(selection.displayName) · verification pending"
        case .paused:
            if let pausedUntil {
                return "Paused until \(pausedUntil.formatted(date: .omitted, time: .shortened))"
            }
            return "Paused — \(selection.displayName) is waiting"
        case .overridden:
            return "Stepped back — another change took over"
        case .unavailable:
            return "Can’t change this screen right now"
        case .degraded:
            return "Needs attention — partial screen restore"
        }
    }

    /// Where the look applies, stated plainly and truthfully for the current state.
    public var scopeLine: String {
        if isComparing {
            return "Comparing — \(displayName) is showing its own colours"
        }
        switch status {
        case .off:
            return "Looks apply to \(displayName)"
        case .paused:
            return "Paused — \(displayName) is showing its own colours"
        case .overridden:
            return "Stepped back — \(displayName) is not being changed"
        case .unavailable:
            return "Not changing \(displayName) right now"
        case .degraded:
            return "Check \(displayName) and Accessibility Color Filters"
        case .applied, .unverified:
            guard isGrading else {
                return "Looks apply to \(displayName)"
            }
            if strength == 0 {
                return "0% strength — \(displayName) is showing its own colours"
            }
            if selection.forcesGrayscale {
                if screenCount > 1 {
                    let bwScope = activeGrayscaleBackend == .overlay
                        ? "black & white overlay on all \(screenCount) screens"
                        : "black & white on all \(screenCount) screens"
                    return "\(displayName) tone curve · \(bwScope)"
                }
                return "On \(displayName) (black & white)"
            }
            return screenCount > 1 ? "Only \(displayName) is changed" : "On \(displayName)"
        }
    }

    public func strength(for preset: ColorPreset) -> Float {
        Float(strengths[preset.rawValue] ?? 1)
    }

    public func isFavorite(_ preset: ColorPreset) -> Bool {
        favoriteSet.contains(preset)
    }

    // MARK: - Launch

    /// Bring back the look from last time.
    public func restoreRememberedLook() {
        defer {
            defaults.set(true, forKey: Key.hasLaunchedBefore)
            updateWatching()
        }
        guard
            let raw = defaults.string(forKey: Key.selection),
            let preset = ColorPreset.migrated(from: raw),
            preset != .neutral
        else {
            return
        }
        perform { try controller.select(preset, strength: strength(for: preset)) }
    }

    // MARK: - Choosing looks

    public func select(_ preset: ColorPreset) {
        if preset.forcesGrayscale, !defaults.bool(forKey: Key.monoAcknowledged), !selection.forcesGrayscale {
            pendingMonoPreset = preset
            return
        }
        pendingMonoPreset = nil

        // Do not clear pause timer or compare intent before the controller
        // succeeds — if selection fails, the prior pause/deadline stays intact.
        let succeeded = perform { try controller.select(preset, strength: strength(for: preset)) }
        if succeeded {
            cancelPauseTimer()
            pauseMode = .none
            isComparing = false
            defaults.set(preset.rawValue, forKey: Key.selection)
        }
        updateWatching()
    }

    public func confirmMono() {
        guard let preset = pendingMonoPreset else { return }
        defaults.set(true, forKey: Key.monoAcknowledged)
        pendingMonoPreset = nil
        select(preset)
    }

    public func cancelMono() {
        pendingMonoPreset = nil
    }

    public func turnOff() {
        select(.neutral)
    }

    /// Adjust strength. Pass `commit: false` during continuous slider drags to
    /// debounce disk persistence and defer read-back verification until drag end
    /// (`commit: true`).
    public func setStrength(_ value: Float, commit: Bool = true) {
        guard isGrading, value.isFinite else { return }
        let clamped = min(max(value, 0), 1)
        let previousSaved = strengths[selection.rawValue]

        let succeeded = perform { try controller.setStrength(clamped, verify: commit) }
        if succeeded {
            strengths[selection.rawValue] = Double(clamped)
            if commit {
                flushStrengthPersistence()
            } else {
                scheduleStrengthPersistence()
            }
        } else if let previousSaved {
            strengths[selection.rawValue] = previousSaved
        } else {
            strengths.removeValue(forKey: selection.rawValue)
        }
        updateWatching()
    }

    public func toggleFavorite(_ preset: ColorPreset) {
        guard preset != .neutral else { return }
        if let index = favorites.firstIndex(of: preset) {
            favorites.remove(at: index)
            favoriteSet.remove(preset)
        } else {
            favorites.append(preset)
            favoriteSet.insert(preset)
        }
        defaults.set(favorites.map(\.rawValue), forKey: Key.favorites)
    }

    // MARK: - Pause and compare

    public func togglePause() {
        isPaused ? resume() : pause(for: nil)
    }

    /// Pause, optionally coming back by itself after `duration`.
    /// Commits pause intent and timer ONLY after the display controller succeeds.
    public func pause(for duration: TimeInterval?) {
        guard isGrading else { return }
        if let duration, (!duration.isFinite || duration <= 0) {
            return
        }

        // If already paused on the display (or comparing), switch pause mode without re-pausing.
        let controllerSucceeded: Bool
        if controller.isPaused {
            controllerSucceeded = true
        } else {
            controllerSucceeded = perform { try controller.setPaused(true) }
        }
        guard controllerSucceeded else {
            updateWatching()
            return
        }

        isComparing = false
        cancelPauseTimer()
        if let duration {
            let until = now().addingTimeInterval(duration)
            let token = UUID()
            pauseMode = .timed(until: until, token: token)
            schedulePauseTimer(until: until, token: token)
        } else {
            pauseMode = .manual
        }
        updateWatching()
    }

    public func resume() {
        guard isPaused else { return }
        let targetControllerPaused = isComparing
        let succeeded = perform { try controller.setPaused(targetControllerPaused) }
        guard succeeded else {
            updateWatching()
            return
        }
        cancelPauseTimer()
        pauseMode = .none
        updateWatching()
    }

    /// Press-and-hold: show the screen's own colours until released.
    public func beginCompare() {
        guard isGrading, !isComparing, !isPaused else { return }
        let succeeded = perform { try controller.setPaused(true) }
        if succeeded {
            isComparing = true
        }
        updateWatching()
    }

    public func endCompare() {
        guard isComparing else { return }
        let targetControllerPaused = isPaused
        let succeeded = perform { try controller.setPaused(targetControllerPaused) }
        if succeeded {
            isComparing = false
        }
        updateWatching()
    }

    private func schedulePauseTimer(until: Date, token: UUID) {
        pauseTimer?.invalidate()
        let remaining = max(0.05, until.timeIntervalSince(now()))
        let timer = Timer(timeInterval: remaining, repeats: false) { [weak self] _ in
            Task { @MainActor in
                self?.handlePauseTimerFired(token: token)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pauseTimer = timer
    }

    private func handlePauseTimerFired(token: UUID) {
        guard case let .timed(until, activeToken) = pauseMode, activeToken == token else {
            return
        }
        if now() >= until {
            resume()
        } else {
            schedulePauseTimer(until: until, token: token)
        }
    }

    /// Reconciles timed pause expiry against the authoritative wall clock (for
    /// example right after waking from sleep).
    public func reconcilePauseExpiry() {
        guard case let .timed(until, token) = pauseMode else { return }
        if now() >= until {
            resume()
        } else {
            schedulePauseTimer(until: until, token: token)
        }
    }

    private func cancelPauseTimer() {
        pauseTimer?.invalidate()
        pauseTimer = nil
    }

    // MARK: - Recovery

    /// "Re-apply" / "Try Again" after an override, unavailable display, or failed selection.
    public func retry() {
        perform { try controller.retry() }
        updateWatching()
    }

    public func dismissError() {
        errorMessage = nil
    }

    public func dismissLoginItemError() {
        loginItemError = nil
    }

    public func dismissHandoffWarning() {
        handoffWarning = nil
    }

    public func openAccessibilityColorFiltersSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Seeing_Display") {
            NSWorkspace.shared.open(url)
        }
    }

    public func discardGrayscaleRecoveryRecord() {
        controller.discardGrayscaleRecoveryRecord()
        sync()
        updateWatching()
    }

    // MARK: - Watching the display

    /// Called for wake, display reconfiguration, and colour-profile changes.
    /// macOS can reset the transfer table a few hundred milliseconds *after*
    /// these events, so the check runs a few times over the next seconds.
    /// Only ColorSync notifications use `.displayProfileChange`; wake/reconfig
    /// uses `.systemEvent` on the immediate check and `.periodic` on follow-ups
    /// so a competing app writing seconds later cannot stack grades.
    public func systemDisplayEventOccurred(reason: DisplayEventReason = .wakeOrReconfiguration) {
        reconcilePauseExpiry()
        refreshDisplayContext()
        pendingChecks.forEach { $0.cancel() }

        let schedule: [(TimeInterval, ReconcileTrigger)] = switch reason {
        case .colorSyncProfileChanged:
            [(0.2, .displayProfileChange), (1.2, .periodic)]
        case .wakeOrReconfiguration:
            [(0.4, .systemEvent), (1.5, .periodic), (4.0, .periodic)]
        }

        pendingChecks = schedule.map { delay, trigger in
            let work = DispatchWorkItem { [weak self] in
                self?.check(trigger: trigger)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return work
        }
    }

    private func check(trigger: ReconcileTrigger) {
        guard !isComparing else { return }
        reconcilePauseExpiry()
        perform(reportingErrors: false) { try controller.reconcile(trigger: trigger) }
        updateWatching()
    }

    /// Run the periodic 5-second watch timer ONLY when actively grading or
    /// waiting for a transient display unavailability to clear. Never wakes the
    /// process while Off, Paused, or Overridden.
    private func updateWatching() {
        let shouldWatch: Bool = {
            guard !isPaused, !isComparing else { return false }
            switch status {
            case .applied, .unverified, .unavailable, .degraded:
                return true
            case .off, .paused, .overridden:
                return false
            }
        }()

        if shouldWatch {
            guard watchTimer == nil else { return }
            let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.check(trigger: .periodic)
                }
            }
            timer.tolerance = 1.5
            RunLoop.main.add(timer, forMode: .common)
            watchTimer = timer
        } else {
            watchTimer?.invalidate()
            watchTimer = nil
        }
    }

    // MARK: - Panel presentation

    public func preparePanel(for screen: NSScreen?) {
        let available = (screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        panelHeight = max(280, min(620, available - 40))
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        reconcilePauseExpiry()
        refreshDisplayContext()
        refreshLaunchAtLogin()
    }

    public func popoverDidClose() {
        endCompare()
        cancelMono()
        flushStrengthPersistence()
    }

    public func accessibilityOptionsChanged() {
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    // MARK: - Launch at login

    @discardableResult
    public func toggleLaunchAtLogin() -> Bool {
        refreshLaunchAtLogin()
        do {
            switch launchAtLoginState {
            case .enabled:
                try loginItemManager.unregister()
            case .requiresApproval:
                loginItemManager.openSystemSettings()
                loginItemError = nil
                return true
            case .disabled, .unavailable:
                try loginItemManager.register()
            }
            loginItemError = nil
            refreshLaunchAtLogin()
            return true
        } catch {
            loginItemError = "macOS didn’t allow ScreenGrade to change its login setting. You can manage it in System Settings → General → Login Items."
            refreshLaunchAtLogin()
            return false
        }
    }

    @discardableResult
    public func unregisterLaunchAtLogin() -> Bool {
        do {
            try loginItemManager.unregister()
            loginItemError = nil
            refreshLaunchAtLogin()
            return true
        } catch {
            loginItemError = "macOS didn’t allow ScreenGrade to turn off Launch at Login. You can remove it in System Settings → General → Login Items."
            refreshLaunchAtLogin()
            return false
        }
    }

    public func openLoginItemsSettings() {
        loginItemManager.openSystemSettings()
    }

    public func refreshLaunchAtLogin() {
        launchAtLoginState = loginItemManager.state
    }

    // MARK: - Quit

    public func shutdown() {
        flushStrengthPersistence()
        pendingChecks.forEach { $0.cancel() }
        pendingChecks.removeAll()
        watchTimer?.invalidate()
        watchTimer = nil
        cancelPauseTimer()
        pauseMode = .none
        isComparing = false
        controller.shutdown()
        sync()
    }

    public func quit() {
        shutdown()
        NSApp.terminate(nil)
    }

    // MARK: - Persistence helpers

    private func scheduleStrengthPersistence() {
        strengthPersistWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.flushStrengthPersistence()
        }
        strengthPersistWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    public func flushStrengthPersistence() {
        strengthPersistWorkItem?.cancel()
        strengthPersistWorkItem = nil
        defaults.set(strengths, forKey: Key.strengths)
    }

    // MARK: - Plumbing

    @discardableResult
    private func perform(reportingErrors: Bool = true, _ action: () throws -> Void) -> Bool {
        defer { sync() }
        do {
            try action()
            if reportingErrors { errorMessage = nil }
            return true
        } catch {
            if reportingErrors {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            return false
        }
    }

    private func sync() {
        selection = controller.selection
        strength = controller.strength
        status = controller.status
        activeGrayscaleBackend = controller.activeGrayscaleBackend
        pendingRetryPreset = controller.pendingRetrySelection?.preset
        handoffWarning = controller.lastHandoffWarning
        hasPendingGrayscaleRecovery = controller.hasPendingGrayscaleRecovery

        if controller.displayID != lastDisplayID {
            lastDisplayID = controller.displayID
            refreshDisplayContext()
        }

        if case .unavailable = status {
            // Display unavailability is shown in its own status banner; keep
            // `loginItemError` completely intact!
            errorMessage = nil
        }
    }

    private func refreshDisplayContext() {
        screenCount = displayContextProvider.screenCount()
        displayName = displayContextProvider.displayName(for: controller.displayID)
    }
}
