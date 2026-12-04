import AppKit
import CoreGraphics
import Observation
import ScreenGradeCore
import ServiceManagement

/// Everything the panel, the menu-bar icon, and the right-click menu show, and
/// every action they can take. The display itself is owned by
/// `DisplayColorController`; this layer adds memory (last look, strengths,
/// favourites), timing (pause timers, post-wake checks), and plain language.
@MainActor
@Observable
final class GradeSession {
    // What is selected and what the screen shows.
    private(set) var selection: ColorPreset = .neutral
    private(set) var strength: Float = 1
    private(set) var status: DisplayStatus = .off
    private(set) var isPaused = false
    private(set) var isComparing = false
    private(set) var pausedUntil: Date?

    // Messages and confirmations.
    private(set) var errorMessage: String?
    private(set) var pendingMonoPreset: ColorPreset?

    // Preferences.
    private(set) var favorites: [ColorPreset]
    private(set) var launchesAtLogin = false

    // Display context, for honest footer copy.
    private(set) var displayName = "your main display"
    private(set) var screenCount = 1

    // Panel presentation (kept here so the SwiftUI layer needs no `@State`,
    // which needs Xcode's SwiftUI macro plugin to compile).
    var hoveredPreset: ColorPreset?
    private(set) var panelHeight: CGFloat = 600
    private(set) var reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

    private let controller: DisplayColorController
    private let defaults = ScreenGradeDefaults.shared
    private var strengths: [String: Double]
    private var pauseTimer: Timer?
    private var watchTimer: Timer?
    private var pendingChecks: [DispatchWorkItem] = []

    private enum Key {
        static let selection = "selection"
        static let strengths = "strengths"
        static let favorites = "favorites"
        static let monoAcknowledged = "monoAcknowledged"
        static let hasLaunchedBefore = "hasLaunchedBefore"
    }

    static let defaultFavorites: [ColorPreset] = [.naturalPunch, .washedOutFix]

    init(controller: DisplayColorController) {
        self.controller = controller
        self.strengths = defaults.dictionary(forKey: Key.strengths) as? [String: Double] ?? [:]
        if let stored = defaults.array(forKey: Key.favorites) as? [String] {
            self.favorites = stored.compactMap(ColorPreset.init(rawValue:))
        } else {
            self.favorites = Self.defaultFavorites
        }
        refreshLaunchAtLogin()
        refreshDisplayContext()
        sync()
    }

    // MARK: - Derived state

    var isGrading: Bool {
        selection != .neutral
    }

    var isFirstLaunch: Bool {
        !defaults.bool(forKey: Key.hasLaunchedBefore)
    }

    var needsAttention: Bool {
        switch status {
        case .overridden, .unavailable: true
        default: errorMessage != nil
        }
    }

    /// One line describing what the screen is doing right now.
    var statusLine: String {
        if isComparing { return "Comparing — showing your screen’s own colours" }
        switch status {
        case .off:
            return "Off — your screen’s own colours"
        case .applied:
            return "\(selection.displayName) · \(Int((strength * 100).rounded()))%"
        case .paused:
            if let pausedUntil {
                return "Paused until \(pausedUntil.formatted(date: .omitted, time: .shortened))"
            }
            return "Paused — \(selection.displayName) is waiting"
        case .overridden:
            return "Stepped back — another change took over"
        case .unavailable:
            return "Can’t change this screen right now"
        }
    }

    /// Where the look applies, stated plainly.
    var scopeLine: String {
        guard isGrading else {
            return "Looks apply to \(displayName)"
        }
        var line = screenCount > 1 ? "Only \(displayName) is changed" : "On \(displayName)"
        if selection.forcesGrayscale {
            line += screenCount > 1 ? " · black & white affects all screens" : ""
        }
        return line
    }

    func strength(for preset: ColorPreset) -> Float {
        Float(strengths[preset.rawValue] ?? 1)
    }

    func isFavorite(_ preset: ColorPreset) -> Bool {
        favorites.contains(preset)
    }

    // MARK: - Launch

    /// Bring back the look from last time.
    func restoreRememberedLook() {
        defer {
            defaults.set(true, forKey: Key.hasLaunchedBefore)
            startWatching()
        }
        guard
            let raw = defaults.string(forKey: Key.selection),
            let preset = ColorPreset(rawValue: raw),
            preset != .neutral
        else {
            return
        }
        perform { try controller.select(preset, strength: strength(for: preset)) }
    }

    // MARK: - Choosing looks

    func select(_ preset: ColorPreset) {
        if preset.forcesGrayscale, !defaults.bool(forKey: Key.monoAcknowledged), !selection.forcesGrayscale {
            pendingMonoPreset = preset
            return
        }
        pendingMonoPreset = nil
        cancelPauseTimer()
        isComparing = false
        isPaused = false
        let succeeded = perform { try controller.select(preset, strength: strength(for: preset)) }
        // On failure the controller keeps the previous selection and pause state.
        isPaused = controller.isPaused
        if succeeded {
            defaults.set(preset.rawValue, forKey: Key.selection)
        }
        startWatching()
    }

    func confirmMono() {
        guard let preset = pendingMonoPreset else { return }
        defaults.set(true, forKey: Key.monoAcknowledged)
        pendingMonoPreset = nil
        select(preset)
    }

    func cancelMono() {
        pendingMonoPreset = nil
    }

    func turnOff() {
        select(.neutral)
    }

    func setStrength(_ value: Float) {
        guard isGrading else { return }
        let clamped = min(max(value, 0), 1)
        strengths[selection.rawValue] = Double(clamped)
        defaults.set(strengths, forKey: Key.strengths)
        perform { try controller.setStrength(clamped) }
    }

    func toggleFavorite(_ preset: ColorPreset) {
        if let index = favorites.firstIndex(of: preset) {
            favorites.remove(at: index)
        } else {
            favorites.append(preset)
        }
        defaults.set(favorites.map(\.rawValue), forKey: Key.favorites)
    }

    // MARK: - Pause and compare

    func togglePause() {
        isPaused ? resume() : pause(for: nil)
    }

    /// Pause, optionally coming back by itself after `duration`.
    func pause(for duration: TimeInterval?) {
        guard isGrading else { return }
        cancelPauseTimer()
        if let duration {
            pausedUntil = Date().addingTimeInterval(duration)
            let timer = Timer(timeInterval: duration, repeats: false) { [weak self] _ in
                Task { @MainActor in self?.resume() }
            }
            RunLoop.main.add(timer, forMode: .common)
            pauseTimer = timer
        }
        isPaused = true
        perform { try controller.setPaused(true) }
    }

    func resume() {
        cancelPauseTimer()
        isPaused = false
        perform { try controller.setPaused(isComparing) }
    }

    /// Press-and-hold: show the screen's own colours until released.
    func beginCompare() {
        guard isGrading, !isComparing, !isPaused else { return }
        isComparing = true
        perform { try controller.setPaused(true) }
    }

    func endCompare() {
        guard isComparing else { return }
        isComparing = false
        perform { try controller.setPaused(isPaused) }
    }

    private func cancelPauseTimer() {
        pauseTimer?.invalidate()
        pauseTimer = nil
        pausedUntil = nil
    }

    // MARK: - Recovery

    /// "Re-apply" after an override or an unavailable display.
    func retry() {
        perform { try controller.retry() }
        startWatching()
    }

    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Watching the display

    /// Called for wake, display reconfiguration, and colour-profile changes.
    /// macOS can reset the transfer table a few hundred milliseconds *after*
    /// these events, so the check runs a few times over the next seconds.
    func systemDisplayEventOccurred() {
        refreshDisplayContext()
        pendingChecks.forEach { $0.cancel() }
        pendingChecks = [0.4, 1.5, 4.0].map { delay in
            let work = DispatchWorkItem { [weak self] in
                self?.check(afterSystemEvent: true)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
            return work
        }
    }

    private func check(afterSystemEvent: Bool) {
        guard !isComparing else { return }
        perform(reportingErrors: false) { try controller.reconcile(afterSystemEvent: afterSystemEvent) }
    }

    /// A light periodic check (one table read every few seconds) while a look
    /// is on, so the panel never claims a look that another app replaced.
    private func startWatching() {
        guard watchTimer == nil else { return }
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                switch self.status {
                case .applied, .unavailable:
                    self.check(afterSystemEvent: false)
                case .off:
                    self.watchTimer?.invalidate()
                    self.watchTimer = nil
                case .paused, .overridden:
                    break
                }
            }
        }
        timer.tolerance = 1.5
        RunLoop.main.add(timer, forMode: .common)
        watchTimer = timer
    }

    // MARK: - Panel presentation

    func preparePanel(for screen: NSScreen?) {
        let available = (screen ?? NSScreen.main)?.visibleFrame.height ?? 800
        panelHeight = max(360, min(620, available - 40))
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        refreshDisplayContext()
        refreshLaunchAtLogin()
    }

    func accessibilityOptionsChanged() {
        reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    // MARK: - Launch at login

    func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
            errorMessage = nil
        } catch {
            errorMessage = "macOS didn’t allow ScreenGrade to change its login setting. You can add it yourself in System Settings → General → Login Items."
        }
        refreshLaunchAtLogin()
    }

    private func refreshLaunchAtLogin() {
        launchesAtLogin = SMAppService.mainApp.status == .enabled
    }

    // MARK: - Quit

    func shutdown() {
        pendingChecks.forEach { $0.cancel() }
        watchTimer?.invalidate()
        cancelPauseTimer()
        controller.shutdown()
        sync()
    }

    func quit() {
        shutdown()
        NSApp.terminate(nil)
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
        if case .unavailable = status {
            // The banner shows the reason; don't repeat it as a separate error.
            errorMessage = nil
        }
    }

    private func refreshDisplayContext() {
        screenCount = NSScreen.screens.count
        let id = controller.displayID
        let screen = NSScreen.screens.first {
            ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
        }
        if let name = screen?.localizedName, !name.isEmpty {
            displayName = name
        } else {
            displayName = CGDisplayIsBuiltin(id) != 0 ? "the built-in display" : "your main display"
        }
    }
}
