import AppKit
import CoreFoundation
import Foundation
import QuartzCore

/// How black & white is being produced, when ScreenGrade has it on.
public enum GrayscaleBackend: Equatable, Sendable {
    /// The system Accessibility Color Filter (sharp, all displays).
    case systemFilter
    /// A fullscreen backdrop overlay, used only when the system filter is unavailable.
    case overlay
    /// Neither path works on this macOS.
    case unavailable
}

// MARK: - Ownership of the system Color Filter preference

/// The three values of the Accessibility Color Filter preference ScreenGrade touches.
public struct ColorFilterState: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var type: Int
    public var grayscaleIntensity: Double

    public init(enabled: Bool, type: Int, grayscaleIntensity: Double) {
        self.enabled = enabled
        self.type = type
        self.grayscaleIntensity = grayscaleIntensity
    }

    /// The Color Filter type macOS uses for grayscale.
    public static let grayscaleType = 1

    /// What ScreenGrade writes when a black & white look is on at full strength.
    public static let screenGradeGrayscale = screenGradeGrayscale(intensity: 1)

    /// What ScreenGrade writes for a black & white look at a given intensity in `0...1`.
    public static func screenGradeGrayscale(intensity: Double) -> ColorFilterState {
        let clamped = intensity.isFinite ? min(max(intensity, 0), 1) : 1
        return ColorFilterState(
            enabled: true,
            type: grayscaleType,
            grayscaleIntensity: clamped
        )
    }

    /// True when the preference shows grayscale enabled at any intensity.
    public var isGrayscaleOn: Bool {
        enabled && type == Self.grayscaleType
    }

    /// Compares all settings ScreenGrade actually controls so user adjustments
    /// (including changing grayscale intensity in System Settings) are recognized
    /// as a newer preference rather than overwritten.
    public func matches(_ other: ColorFilterState, intensityTolerance: Double = 0.02) -> Bool {
        guard enabled == other.enabled else { return false }
        guard enabled else { return true }
        return type == other.type && abs(grayscaleIntensity - other.grayscaleIntensity) <= intensityTolerance
    }
}

/// Write-ahead recovery record storing both what the Color Filter looked like
/// before ScreenGrade touched it and the exact state ScreenGrade wrote.
public struct GrayscaleRecoveryRecord: Codable, Equatable, Sendable {
    public let version: Int
    public let previous: ColorFilterState
    public let applied: ColorFilterState

    public init(previous: ColorFilterState, applied: ColorFilterState, version: Int = 3) {
        self.version = version
        self.previous = previous
        self.applied = applied
    }
}

/// Read/write access to the system Color Filter preference.
public protocol ColorFilterPreferences: AnyObject {
    var isAvailable: Bool { get }
    func read() -> ColorFilterState
    func write(_ state: ColorFilterState)
}

/// Durable storage for "what the Color Filter looked like before ScreenGrade
/// changed it", so a crash or force quit can be undone on the next launch.
public protocol ColorFilterRecoveryStore: AnyObject {
    func load() -> GrayscaleRecoveryRecord?
    func save(_ record: GrayscaleRecoveryRecord?)
}

/// Turns system grayscale on and off without trampling choices the person makes
/// in System Settings in the meantime.
///
/// - Before changing anything it records both the previous and target states durably.
/// - If the person already has grayscale enabled at the requested intensity, it
///   does not claim ownership or overwrite their preference.
/// - It only restores `previousState` if the preference still matches what
///   ScreenGrade wrote (enabled, type, and intensity), and it keeps the recovery
///   record until restoration is verified or a conflicting user choice is confirmed.
/// - A record left behind by a crash is resolved the same way on next launch.
public final class GrayscaleFilterOwner {
    private let preferences: ColorFilterPreferences
    private let store: ColorFilterRecoveryStore
    public private(set) var previousState: ColorFilterState?
    public private(set) var appliedState: ColorFilterState?

    public init(preferences: ColorFilterPreferences, store: ColorFilterRecoveryStore) {
        self.preferences = preferences
        self.store = store
    }

    public var ownsFilter: Bool {
        previousState != nil && appliedState != nil
    }

    /// True if an unrecovered crash/restore snapshot still exists on disk.
    public var hasPendingRecoveryRecord: Bool {
        store.load() != nil
    }

    /// True while ScreenGrade owns the filter and the preference still matches
    /// what ScreenGrade wrote.
    public var isStillActive: Bool {
        guard ownsFilter, let appliedState, preferences.isAvailable else {
            return false
        }
        return preferences.read().matches(appliedState)
    }

    /// Turn grayscale on at `intensity` in `(0, 1]`. Returns false if the
    /// preference is unavailable or the write did not take.
    public func enable(intensity: Double = 1) -> Bool {
        guard preferences.isAvailable, intensity.isFinite, intensity > 0 else {
            return false
        }
        let target = ColorFilterState.screenGradeGrayscale(intensity: intensity)

        if let previousState, let appliedState {
            let current = preferences.read()
            if current.matches(appliedState) {
                if current.matches(target) {
                    return true
                }
                let updatedRecord = GrayscaleRecoveryRecord(previous: previousState, applied: target)
                store.save(updatedRecord)
                preferences.write(target)
                guard preferences.read().matches(target) else {
                    store.save(GrayscaleRecoveryRecord(previous: previousState, applied: appliedState))
                    return false
                }
                self.appliedState = target
                return true
            }
            // The person changed Color Filters themselves. Honor that choice
            // and start fresh from what they selected.
            self.previousState = nil
            self.appliedState = nil
            store.save(nil)
        }

        let before = preferences.read()
        if before.matches(target) {
            // Existing Accessibility state already satisfies the requested
            // grayscale; do not claim ownership over the user's own setting.
            return true
        }

        // Write-ahead durable record before touching the system preference.
        let record = GrayscaleRecoveryRecord(previous: before, applied: target)
        store.save(record)
        preferences.write(target)

        let after = preferences.read()
        guard after.matches(target) else {
            // The write did not stick. Attempt rollback and only clear the
            // recovery record if we verify the system is back to `before`.
            if !after.matches(before) {
                preferences.write(before)
            }
            if preferences.read().matches(before) {
                store.save(nil)
            }
            return false
        }

        previousState = before
        appliedState = target
        return true
    }

    /// Put back the state from before `enable`, unless the person changed it since.
    /// Returns true once restored and verified (or confirmed already changed by
    /// the user). Retains the undo record if the API is unavailable or ignores
    /// the restore write.
    @discardableResult
    public func restore() -> Bool {
        guard let previousState, let appliedState else {
            return true
        }
        guard preferences.isAvailable else {
            return false
        }

        let current = preferences.read()
        if current.matches(appliedState) {
            preferences.write(previousState)
            guard preferences.read().matches(previousState) else {
                // Setter ignored the restore; retain the undo record so a retry
                // or next launch can still recover it.
                return false
            }
        }

        self.previousState = nil
        self.appliedState = nil
        store.save(nil)
        return true
    }

    /// Resolve a record a previous run left behind (crash, force quit, SIGKILL).
    /// Retains the record if the preference API is temporarily unavailable or
    /// refuses the restore write.
    @discardableResult
    public func recoverOrphan() -> Bool {
        guard !ownsFilter, let orphan = store.load() else {
            return true
        }
        guard preferences.isAvailable else {
            return false
        }
        let current = preferences.read()
        if current.matches(orphan.applied) {
            preferences.write(orphan.previous)
            guard preferences.read().matches(orphan.previous) else {
                return false
            }
        }
        store.save(nil)
        return true
    }

    /// Explicitly clears any retained recovery record after the user resolves
    /// Color Filters manually in System Settings.
    public func discardRecoveryRecord() {
        previousState = nil
        appliedState = nil
        store.save(nil)
    }
}

// MARK: - App-wide grayscale

/// System-wide grayscale for black & white presets.
///
/// `CGDisplayForceToGray` is a no-op on modern macOS (flag flips, picture
/// does not). This uses Accessibility Color Filters (MediaAccessibility) when
/// available, with a fullscreen `CABackdropLayer` + `CAFilter` overlay only as
/// a fallback.
@MainActor
enum DisplayGrayscale {
    private static var backend: GrayscaleBackend?
    private static let owner = GrayscaleFilterOwner(
        preferences: SystemColorFilterPreferences(),
        store: AtomicColorFilterRecoveryStore()
    )

    static var activeBackend: GrayscaleBackend? {
        backend
    }

    static var isOwned: Bool {
        switch backend {
        case .systemFilter: owner.ownsFilter
        case .overlay: OverlayController.shared.isShowing
        case .unavailable, nil: false
        }
    }

    static var hasPendingRecoveryRecord: Bool {
        owner.hasPendingRecoveryRecord
    }

    static var isStillActive: Bool {
        switch backend {
        case .systemFilter:
            // If we didn't claim ownership (user already had matching grayscale on),
            // do not treat their independent setting as an override.
            owner.ownsFilter ? owner.isStillActive : true
        case .overlay:
            OverlayController.shared.isShowing
        case .unavailable, nil:
            false
        }
    }

    static func enable(intensity: Double = 1) -> GrayscaleBackend {
        let clamped = intensity.isFinite ? min(max(intensity, 0), 1) : 1
        guard clamped > 0 else {
            _ = disable()
            return .unavailable
        }

        if backend == .systemFilter {
            if owner.enable(intensity: clamped) {
                return .systemFilter
            }
            backend = nil
        } else if backend == .overlay {
            if OverlayController.shared.updateIntensity(clamped) {
                return .overlay
            }
            OverlayController.shared.hide()
            backend = nil
        }

        if owner.enable(intensity: clamped) {
            backend = .systemFilter
            return .systemFilter
        }
        if OverlayController.shared.show(intensity: clamped) {
            backend = .overlay
            return .overlay
        }
        return .unavailable
    }

    @discardableResult
    static func disable() -> Bool {
        let restored: Bool
        switch backend {
        case .systemFilter:
            restored = owner.restore()
        case .overlay:
            OverlayController.shared.hide()
            restored = true
        case .unavailable, nil:
            restored = true
        }
        if restored {
            backend = nil
        }
        return restored
    }

    /// Undo a grayscale filter left behind by a previous run that never got to
    /// clean up — a crash, a force quit, or a `SIGKILL`.
    @discardableResult
    static func recoverInterruptedGrayscale() -> Bool {
        guard backend == nil else { return true }
        return owner.recoverOrphan()
    }

    static func discardRecoveryRecord() {
        owner.discardRecoveryRecord()
        if backend == .systemFilter {
            backend = nil
        }
    }
}

// MARK: - Defaults domain

public enum ScreenGradeDefaults {
    public static let suiteName = "local.ravitejakarra.ScreenGrade"

    /// The packaged app and a `swift run` build must share one preference
    /// domain, or a crash-recovery record written by one is invisible to the
    /// other. An unbundled executable gets the app's domain explicitly.
    // UserDefaults is documented as thread-safe.
    nonisolated(unsafe) public static let shared: UserDefaults = {
        if Bundle.main.bundleIdentifier == nil, let suite = UserDefaults(suiteName: suiteName) {
            return suite
        }
        return .standard
    }()
}

/// Durable atomic-file write-ahead store for the Color Filter recovery record,
/// with automatic read-migration from the v1.1 `UserDefaults` snapshot key.
private final class AtomicColorFilterRecoveryStore: ColorFilterRecoveryStore {
    private let legacyDefaultsKey = "ScreenGrade.accessibilityColorFilterSnapshot"
    private let fileURL: URL?

    init() {
        let fm = FileManager.default
        if let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let dir = support.appendingPathComponent("ScreenGrade", isDirectory: true)
            if (try? fm.createDirectory(at: dir, withIntermediateDirectories: true)) != nil {
                fileURL = dir.appendingPathComponent("color-filter-recovery.json")
                return
            }
        }
        fileURL = nil
    }

    func load() -> GrayscaleRecoveryRecord? {
        if let fileURL, let data = try? Data(contentsOf: fileURL),
           let record = try? JSONDecoder().decode(GrayscaleRecoveryRecord.self, from: data) {
            return record
        }
        // Migrate any v1.1 UserDefaults recovery snapshot left behind before an upgrade.
        if let stored = ScreenGradeDefaults.shared.dictionary(forKey: legacyDefaultsKey),
           let enabled = stored["enabled"] as? Bool,
           let type = stored["type"] as? Int,
           let intensity = stored["grayscaleIntensity"] as? Double {
            let previous = ColorFilterState(enabled: enabled, type: type, grayscaleIntensity: intensity)
            return GrayscaleRecoveryRecord(previous: previous, applied: .screenGradeGrayscale, version: 2)
        }
        return nil
    }

    func save(_ record: GrayscaleRecoveryRecord?) {
        let defaults = ScreenGradeDefaults.shared
        guard let record else {
            if let fileURL {
                try? FileManager.default.removeItem(at: fileURL)
            }
            defaults.removeObject(forKey: legacyDefaultsKey)
            return
        }

        if let fileURL, let data = try? JSONEncoder().encode(record) {
            do {
                try data.write(to: fileURL, options: .atomic)
                defaults.removeObject(forKey: legacyDefaultsKey)
                return
            } catch {
                // Fall back to UserDefaults below if atomic file write fails.
            }
        }

        defaults.set(
            [
                "enabled": record.previous.enabled,
                "type": record.previous.type,
                "grayscaleIntensity": record.previous.grayscaleIntensity,
                "recordVersion": record.version
            ],
            forKey: legacyDefaultsKey
        )
    }
}

// MARK: - Accessibility Color Filters (MediaAccessibility, private)

private final class SystemColorFilterPreferences: ColorFilterPreferences {
    private let colorCategory: CFIndex = 1

    // MediaAccessibility follows CoreFoundation conventions: CF_ENUM(CFIndex, ...)
    // for categories/types and Boolean (UInt8: 0 = false, non-zero = true).
    private let getEnabled = MediaAccessibilitySymbols.load("MADisplayFilterPrefGetCategoryEnabled") {
        unsafeBitCast($0, to: (@convention(c) (CFIndex) -> UInt8).self)
    }
    private let setEnabled = MediaAccessibilitySymbols.load("MADisplayFilterPrefSetCategoryEnabled") {
        unsafeBitCast($0, to: (@convention(c) (CFIndex, UInt8) -> Void).self)
    }
    private let getType = MediaAccessibilitySymbols.load("MADisplayFilterPrefGetType") {
        unsafeBitCast($0, to: (@convention(c) (CFIndex) -> CFIndex).self)
    }
    private let setType = MediaAccessibilitySymbols.load("MADisplayFilterPrefSetType") {
        unsafeBitCast($0, to: (@convention(c) (CFIndex, CFIndex) -> Void).self)
    }
    private let getGray = MediaAccessibilitySymbols.load("MADisplayFilterPrefGetGrayscaleCorrectionIntensity") {
        unsafeBitCast($0, to: (@convention(c) (CFIndex) -> Double).self)
    }
    private let setGray = MediaAccessibilitySymbols.load("MADisplayFilterPrefSetGrayscaleCorrectionIntensity") {
        unsafeBitCast($0, to: (@convention(c) (CFIndex, Double) -> Void).self)
    }
    private let suspend = MediaAccessibilitySymbols.load("MADisplayFilterPrefSuspendNotifications") {
        unsafeBitCast($0, to: (@convention(c) (UInt8) -> Void).self)
    }

    var isAvailable: Bool {
        getEnabled != nil && setEnabled != nil && getType != nil
            && setType != nil && getGray != nil && setGray != nil
    }

    func read() -> ColorFilterState {
        let rawEnabled = getEnabled?(colorCategory) ?? 0
        let rawType = getType?(colorCategory) ?? 0
        let rawIntensity = getGray?(colorCategory) ?? 0
        return ColorFilterState(
            enabled: rawEnabled != 0,
            type: Int(rawType),
            grayscaleIntensity: rawIntensity.isFinite ? rawIntensity : 0
        )
    }

    func write(_ state: ColorFilterState) {
        guard let setEnabled, let setType, let setGray else { return }
        let intensity = state.grayscaleIntensity.isFinite ? min(max(state.grayscaleIntensity, 0), 1) : 1
        suspend?(1)
        setType(colorCategory, CFIndex(state.type))
        setGray(colorCategory, intensity)
        setEnabled(colorCategory, state.enabled ? 1 : 0)
        suspend?(0)
        postSettingsChanged()
    }

    private func postSettingsChanged() {
        let names = [
            "com.apple.mediaaccessibility.displayFilterSettingsChanged",
            "com.apple.accessibility.displayFilterSettingsChanged",
            "com.apple.universalaccess.displayFilterSettingsChanged"
        ]

        // Post once via Darwin notify and once via DistributedNotificationCenter
        // per notification name (avoiding duplicate CFNotificationCenter calls
        // that wrap the exact same mechanisms).
        let distributed = DistributedNotificationCenter.default()
        for name in names {
            _ = name.withCString { notify_post($0) }
            distributed.postNotificationName(
                Notification.Name(name),
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
        }

        CFPreferencesAppSynchronize("com.apple.mediaaccessibility" as CFString)
    }
}

/// Caches the `MediaAccessibility` dynamic library handle once per process so
/// symbol resolution never leaks repeated `dlopen` handles.
private enum MediaAccessibilitySymbols {
    nonisolated(unsafe) private static let frameworkHandle: UnsafeMutableRawPointer? = {
        let paths = [
            "/System/Library/Frameworks/MediaAccessibility.framework/MediaAccessibility",
            "/System/Library/Frameworks/MediaAccessibility.framework/Versions/A/MediaAccessibility"
        ]
        for path in paths {
            if let handle = dlopen(path, RTLD_NOW) {
                return handle
            }
        }
        return nil
    }()

    static func load<T>(_ name: String, cast: (UnsafeMutableRawPointer) -> T) -> T? {
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) {
            return cast(symbol)
        }
        if let handle = frameworkHandle, let symbol = dlsym(handle, name) {
            return cast(symbol)
        }
        return nil
    }
}

// MARK: - Backdrop overlay (CABackdropLayer + CAFilter)

@MainActor
private final class OverlayController {
    static let shared = OverlayController()

    private var windows: [NSWindow] = []
    private var filterViews: [BackdropFilterView] = []
    private var screenObserver: NSObjectProtocol?
    private var isActive = false
    private var currentIntensity: Double = 1

    /// True only when the overlay is active and at least one configured
    /// backdrop filter window is actually covering a screen.
    var isShowing: Bool {
        isActive && !filterViews.isEmpty && filterViews.allSatisfy(\.isConfigured)
    }

    /// Returns false, without showing anything, when the private classes or
    /// screens required by the overlay are unavailable or fail to configure.
    func show(intensity: Double = 1) -> Bool {
        let clamped = intensity.isFinite ? min(max(intensity, 0), 1) : 1
        guard
            NSClassFromString("CABackdropLayer") is CALayer.Type,
            CAFilterFactory.makeDesaturate(intensity: clamped) != nil
        else {
            return false
        }

        currentIntensity = clamped
        isActive = true

        if windows.isEmpty {
            guard buildWindows() else {
                isActive = false
                return false
            }
            startObservingScreens()
        } else {
            guard updateIntensity(clamped) else {
                hide()
                return false
            }
            for window in windows {
                window.orderFrontRegardless()
            }
        }
        return isShowing
    }

    func updateIntensity(_ intensity: Double) -> Bool {
        let clamped = intensity.isFinite ? min(max(intensity, 0), 1) : 1
        currentIntensity = clamped
        guard isActive, !filterViews.isEmpty else { return false }
        var allUpdated = true
        for view in filterViews {
            if !view.updateIntensity(clamped) {
                allUpdated = false
            }
        }
        return allUpdated && isShowing
    }

    func hide() {
        isActive = false
        stopObservingScreens()
        tearDownWindows()
    }

    private func tearDownWindows() {
        for window in windows {
            window.orderOut(nil)
            window.close()
        }
        windows.removeAll()
        filterViews.removeAll()
    }

    private func startObservingScreens() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.isActive else { return }
                _ = self.buildWindows()
            }
        }
    }

    private func stopObservingScreens() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
    }

    @discardableResult
    private func buildWindows() -> Bool {
        tearDownWindows()
        let screens = NSScreen.screens
        guard !screens.isEmpty else {
            return false
        }

        var builtWindows: [NSWindow] = []
        var builtViews: [BackdropFilterView] = []

        for screen in screens {
            let window = NSWindow(
                contentRect: screen.frame,
                styleMask: .borderless,
                backing: .buffered,
                defer: false,
                screen: screen
            )
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.assistiveTechHighWindow)))
            window.collectionBehavior = [
                .canJoinAllSpaces,
                .stationary,
                .ignoresCycle,
                .fullScreenAuxiliary
            ]
            window.setFrame(screen.frame, display: true)

            let view = BackdropFilterView(
                frame: CGRect(origin: .zero, size: screen.frame.size),
                samplingScale: screen.backingScaleFactor,
                intensity: currentIntensity
            )
            guard view.isConfigured else {
                window.orderOut(nil)
                window.close()
                for existing in builtWindows {
                    existing.orderOut(nil)
                    existing.close()
                }
                return false
            }
            view.autoresizingMask = [.width, .height]
            window.contentView = view
            window.orderFrontRegardless()
            builtWindows.append(window)
            builtViews.append(view)
        }

        windows = builtWindows
        filterViews = builtViews
        return !windows.isEmpty
    }
}

@MainActor
private final class BackdropFilterView: NSView {
    private var samplingScale: CGFloat
    private var intensity: Double
    private var backdropLayer: CALayer?
    private(set) var isConfigured = false

    init(frame frameRect: NSRect, samplingScale: CGFloat, intensity: Double) {
        self.samplingScale = samplingScale
        self.intensity = intensity
        super.init(frame: frameRect)
        wantsLayer = true
        setupBackdrop()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        backdropLayer?.frame = bounds
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        guard let newScale = window?.backingScaleFactor, newScale > 0, newScale != samplingScale else {
            return
        }
        samplingScale = newScale
        guard let backdrop = backdropLayer else { return }
        if backdrop.responds(to: NSSelectorFromString("setScale:")) {
            backdrop.setValue(samplingScale, forKey: "scale")
        }
        backdrop.contentsScale = samplingScale
    }

    func updateIntensity(_ newIntensity: Double) -> Bool {
        intensity = newIntensity
        guard let backdrop = backdropLayer,
              let filter = CAFilterFactory.makeDesaturate(intensity: newIntensity)
        else {
            isConfigured = false
            return false
        }
        backdrop.filters = [filter]
        isConfigured = true
        return true
    }

    private func setupBackdrop() {
        guard let backdropClass = NSClassFromString("CABackdropLayer") as? CALayer.Type,
              let desaturate = CAFilterFactory.makeDesaturate(intensity: intensity),
              let hostLayer = layer
        else {
            isConfigured = false
            return
        }

        let backdrop = backdropClass.init()
        backdrop.frame = bounds
        backdrop.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
        if backdrop.responds(to: NSSelectorFromString("setWindowServerAware:")) {
            backdrop.setValue(true, forKey: "windowServerAware")
        }
        // A reduced backdrop scale is visibly soft on text. The fallback must
        // sample at the screen's native scale to keep every pixel sharp.
        if backdrop.responds(to: NSSelectorFromString("setScale:")) {
            backdrop.setValue(samplingScale, forKey: "scale")
        }
        backdrop.contentsScale = samplingScale
        backdrop.filters = [desaturate]
        hostLayer.addSublayer(backdrop)
        backdropLayer = backdrop
        isConfigured = true
    }
}

/// Thin wrapper around private `CAFilter` with runtime safety checks before KVC.
private enum CAFilterFactory {
    static func makeDesaturate(intensity: Double = 1) -> NSObject? {
        guard
            let filterClass = NSClassFromString("CAFilter") as? NSObject.Type
        else {
            return nil
        }
        let selector = NSSelectorFromString("filterWithType:")
        guard
            filterClass.responds(to: selector),
            let filter = filterClass.perform(selector, with: "colorSaturate")?.takeUnretainedValue() as? NSObject
        else {
            return nil
        }

        // Guard against NSUnknownKeyException on future macOS changes by
        // confirming the filter exposes `inputAmount` before calling KVC.
        let supportsInputAmount: Bool = {
            if filter.responds(to: NSSelectorFromString("setInputAmount:")) {
                return true
            }
            if filter.responds(to: NSSelectorFromString("inputKeys")),
               let keys = filter.perform(NSSelectorFromString("inputKeys"))?.takeUnretainedValue() as? [String] {
                return keys.contains("inputAmount")
            }
            return false
        }()

        guard supportsInputAmount else {
            return nil
        }
        let clamped = intensity.isFinite ? min(max(intensity, 0), 1) : 1
        // colorSaturate inputAmount: 1.0 = original saturation, 0.0 = full grayscale.
        filter.setValue(1.0 - clamped, forKey: "inputAmount")
        return filter
    }
}

// notify(3)
@_silgen_name("notify_post")
private func notify_post(_ name: UnsafePointer<CChar>) -> Int32
