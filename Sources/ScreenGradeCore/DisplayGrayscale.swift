import AppKit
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
public struct ColorFilterState: Equatable, Sendable {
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
    /// What ScreenGrade writes when a black & white look is on.
    public static let screenGradeGrayscale = ColorFilterState(
        enabled: true,
        type: grayscaleType,
        grayscaleIntensity: 1
    )

    /// True when the preference still shows the grayscale ScreenGrade turned on.
    /// Intensity is deliberately ignored: nudging it is still "grayscale on".
    public var isGrayscaleOn: Bool {
        enabled && type == Self.grayscaleType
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
    func load() -> ColorFilterState?
    func save(_ state: ColorFilterState?)
}

/// Turns system grayscale on and off without trampling choices the person makes
/// in System Settings in the meantime.
///
/// - Before changing anything it records the previous state durably.
/// - It only puts that state back if the preference still shows *its* grayscale.
///   If the person has since picked another filter or turned filters off, that
///   newer choice wins and the record is simply dropped.
/// - A record left behind by a crash is resolved the same way on next launch.
public final class GrayscaleFilterOwner {
    private let preferences: ColorFilterPreferences
    private let store: ColorFilterRecoveryStore
    public private(set) var previousState: ColorFilterState?

    public init(preferences: ColorFilterPreferences, store: ColorFilterRecoveryStore) {
        self.preferences = preferences
        self.store = store
    }

    public var ownsFilter: Bool {
        previousState != nil
    }

    /// True while ScreenGrade owns the filter and it is still showing grayscale.
    public var isStillActive: Bool {
        ownsFilter && preferences.read().isGrayscaleOn
    }

    /// Turn grayscale on. Returns false if the preference is unavailable or the
    /// write did not take, in which case nothing is left changed.
    public func enable() -> Bool {
        guard preferences.isAvailable else {
            return false
        }
        if ownsFilter {
            if isStillActive {
                return true
            }
            // The person turned our grayscale off themselves. That was their
            // call; forget the old record and start over from what they chose.
            previousState = nil
            store.save(nil)
        }

        let before = preferences.read()
        // Record before touching anything: if this process dies between here and
        // `restore`, the next launch is the only thing that can put it back.
        store.save(before)
        preferences.write(.screenGradeGrayscale)

        guard preferences.read().isGrayscaleOn else {
            // The private setter did nothing. Leave the preference as we found it.
            preferences.write(before)
            store.save(nil)
            return false
        }
        previousState = before
        return true
    }

    /// Put back the state from before `enable`, unless the person changed it since.
    public func restore() {
        guard let previousState else {
            return
        }
        if preferences.isAvailable, preferences.read().isGrayscaleOn {
            preferences.write(previousState)
        }
        self.previousState = nil
        store.save(nil)
    }

    /// Resolve a record a previous run left behind (crash, force quit, SIGKILL).
    public func recoverOrphan() {
        guard !ownsFilter, let orphan = store.load() else {
            return
        }
        if preferences.isAvailable, preferences.read().isGrayscaleOn {
            preferences.write(orphan)
        }
        // Cleared even when the preference API has vanished, so a stale record
        // is not retried on every launch forever.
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
        store: DefaultsColorFilterRecoveryStore()
    )

    static var isOwned: Bool {
        backend != nil
    }

    static var isStillActive: Bool {
        switch backend {
        case .systemFilter: owner.isStillActive
        case .overlay: OverlayController.shared.isShowing
        case .unavailable, nil: false
        }
    }

    static func enable() -> GrayscaleBackend {
        if let backend, isStillActive {
            return backend
        }
        if backend == .overlay {
            OverlayController.shared.hide()
        }
        backend = nil

        if owner.enable() {
            backend = .systemFilter
            return .systemFilter
        }
        if OverlayController.shared.show() {
            backend = .overlay
            return .overlay
        }
        return .unavailable
    }

    static func disable() {
        switch backend {
        case .systemFilter: owner.restore()
        case .overlay: OverlayController.shared.hide()
        case .unavailable, nil: break
        }
        backend = nil
    }

    /// Undo a grayscale filter left behind by a previous run that never got to
    /// clean up — a crash, a force quit, or a `SIGKILL`. The filter is a
    /// persistent system-wide preference, so without this the person's whole Mac
    /// stays gray with nothing pointing back at ScreenGrade.
    static func recoverInterruptedGrayscale() {
        guard backend == nil else { return }
        owner.recoverOrphan()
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

private final class DefaultsColorFilterRecoveryStore: ColorFilterRecoveryStore {
    private let key = "ScreenGrade.accessibilityColorFilterSnapshot"

    func load() -> ColorFilterState? {
        guard
            let stored = ScreenGradeDefaults.shared.dictionary(forKey: key),
            let enabled = stored["enabled"] as? Bool,
            let type = stored["type"] as? Int,
            let intensity = stored["grayscaleIntensity"] as? Double
        else {
            return nil
        }
        return ColorFilterState(enabled: enabled, type: type, grayscaleIntensity: intensity)
    }

    func save(_ state: ColorFilterState?) {
        let defaults = ScreenGradeDefaults.shared
        guard let state else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(
            [
                "enabled": state.enabled,
                "type": state.type,
                "grayscaleIntensity": state.grayscaleIntensity,
                "recordVersion": 2
            ],
            forKey: key
        )
    }
}

// MARK: - Accessibility Color Filters (MediaAccessibility, private)

private final class SystemColorFilterPreferences: ColorFilterPreferences {
    private let colorCategory = 1

    private let getEnabled = loadSym("MADisplayFilterPrefGetCategoryEnabled") {
        unsafeBitCast($0, to: (@convention(c) (Int) -> Bool).self)
    }
    private let setEnabled = loadSym("MADisplayFilterPrefSetCategoryEnabled") {
        unsafeBitCast($0, to: (@convention(c) (Int, Bool) -> Void).self)
    }
    private let getType = loadSym("MADisplayFilterPrefGetType") {
        unsafeBitCast($0, to: (@convention(c) (Int) -> Int).self)
    }
    private let setType = loadSym("MADisplayFilterPrefSetType") {
        unsafeBitCast($0, to: (@convention(c) (Int, Int) -> Void).self)
    }
    private let getGray = loadSym("MADisplayFilterPrefGetGrayscaleCorrectionIntensity") {
        unsafeBitCast($0, to: (@convention(c) (Int) -> Double).self)
    }
    private let setGray = loadSym("MADisplayFilterPrefSetGrayscaleCorrectionIntensity") {
        unsafeBitCast($0, to: (@convention(c) (Int, Double) -> Void).self)
    }
    private let suspend = loadSym("MADisplayFilterPrefSuspendNotifications") {
        unsafeBitCast($0, to: (@convention(c) (Bool) -> Void).self)
    }

    var isAvailable: Bool {
        getEnabled != nil && setEnabled != nil && getType != nil
            && setType != nil && getGray != nil && setGray != nil
    }

    func read() -> ColorFilterState {
        ColorFilterState(
            enabled: getEnabled?(colorCategory) ?? false,
            type: getType?(colorCategory) ?? 0,
            grayscaleIntensity: getGray?(colorCategory) ?? 0
        )
    }

    func write(_ state: ColorFilterState) {
        guard let setEnabled, let setType, let setGray else { return }
        suspend?(true)
        setType(colorCategory, state.type)
        setGray(colorCategory, state.grayscaleIntensity)
        setEnabled(colorCategory, state.enabled)
        suspend?(false)
        postSettingsChanged()
    }

    private func postSettingsChanged() {
        let names = [
            "com.apple.mediaaccessibility.displayFilterSettingsChanged",
            "com.apple.accessibility.displayFilterSettingsChanged",
            "com.apple.universalaccess.displayFilterSettingsChanged"
        ]

        for name in names {
            let cfName = CFNotificationName(name as CFString)
            CFNotificationCenterPostNotification(
                CFNotificationCenterGetDarwinNotifyCenter(),
                cfName,
                nil,
                nil,
                true
            )
            CFNotificationCenterPostNotification(
                CFNotificationCenterGetDistributedCenter(),
                cfName,
                nil,
                nil,
                true
            )
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name(name),
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            _ = name.withCString { notify_post($0) }
        }

        CFPreferencesAppSynchronize("com.apple.mediaaccessibility" as CFString)
    }
}

private func loadSym<T>(_ name: String, cast: (UnsafeMutableRawPointer) -> T) -> T? {
    if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) {
        return cast(symbol)
    }
    let paths = [
        "/System/Library/Frameworks/MediaAccessibility.framework/MediaAccessibility",
        "/System/Library/Frameworks/MediaAccessibility.framework/Versions/A/MediaAccessibility"
    ]
    for path in paths {
        if let handle = dlopen(path, RTLD_NOW), let symbol = dlsym(handle, name) {
            return cast(symbol)
        }
    }
    return nil
}

// MARK: - Backdrop overlay (CABackdropLayer + CAFilter)

@MainActor
private final class OverlayController {
    static let shared = OverlayController()

    private var windows: [NSWindow] = []
    private var screenObserver: NSObjectProtocol?

    var isShowing: Bool {
        !windows.isEmpty
    }

    /// Returns false, without showing anything, when the private classes the
    /// overlay depends on are missing. A blank overlay that silently fails to
    /// desaturate would be worse than an honest "unavailable".
    func show() -> Bool {
        guard
            NSClassFromString("CABackdropLayer") is CALayer.Type,
            CAFilterFactory.makeDesaturate() != nil
        else {
            return false
        }
        if windows.isEmpty {
            buildWindows()
            startObservingScreens()
        } else {
            for window in windows {
                window.orderFrontRegardless()
            }
        }
        return true
    }

    func hide() {
        stopObservingScreens()
        for window in windows {
            window.orderOut(nil)
        }
        windows.removeAll()
    }

    private func startObservingScreens() {
        guard screenObserver == nil else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.windows.isEmpty else { return }
                self.buildWindows()
            }
        }
    }

    private func stopObservingScreens() {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
            self.screenObserver = nil
        }
    }

    private func buildWindows() {
        for window in windows {
            window.orderOut(nil)
        }
        windows = NSScreen.screens.map { screen in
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
                samplingScale: screen.backingScaleFactor
            )
            view.autoresizingMask = [.width, .height]
            window.contentView = view
            window.orderFrontRegardless()
            return window
        }
    }
}

@MainActor
private final class BackdropFilterView: NSView {
    private let samplingScale: CGFloat
    private var backdropLayer: CALayer?

    init(frame frameRect: NSRect, samplingScale: CGFloat) {
        self.samplingScale = samplingScale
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

    private func setupBackdrop() {
        guard let backdropClass = NSClassFromString("CABackdropLayer") as? CALayer.Type else {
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
        if let desaturate = CAFilterFactory.makeDesaturate() {
            backdrop.filters = [desaturate]
        }
        layer?.addSublayer(backdrop)
        backdropLayer = backdrop
    }
}

/// Thin wrapper around private `CAFilter`.
private enum CAFilterFactory {
    static func makeDesaturate() -> NSObject? {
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
        filter.setValue(0.0, forKey: "inputAmount")
        return filter
    }
}

// notify(3)
@_silgen_name("notify_post")
private func notify_post(_ name: UnsafePointer<CChar>) -> Int32
