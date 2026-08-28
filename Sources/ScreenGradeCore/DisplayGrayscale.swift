import AppKit
import Foundation
import QuartzCore

public enum GrayscaleTint: Equatable, Sendable {
    case neutral
    case silver
    case warm
}

/// System-wide grayscale for mono presets.
///
/// `CGDisplayForceToGray` is a no-op on modern macOS (flag flips, picture
/// does not). This uses Accessibility Color Filters (MediaAccessibility) when
/// available, with a fullscreen `CABackdropLayer` + `CAFilter` overlay only as
/// a fallback.
@MainActor
enum DisplayGrayscale {
    private static var enabled = false
    private static var tint: GrayscaleTint = .neutral
    private static var accessibilitySnapshot: AccessibilityColorFilter.AccessibilitySnapshot?

    static var isEnabled: Bool { enabled }

    static func setEnabled(_ enabled: Bool, tint: GrayscaleTint = .neutral) {
        let wasEnabled = self.enabled
        self.enabled = enabled
        self.tint = tint

        if enabled {
            if !wasEnabled {
                accessibilitySnapshot = AccessibilityColorFilter.enableGrayscale()
            }

            if accessibilitySnapshot == nil {
                OverlayController.shared.show(tint: tint)
            } else {
                // The system filter preserves native display resolution. Do not
                // stack a sampled backdrop over it, which softens text and edges.
                OverlayController.shared.hide()
            }
        } else if wasEnabled {
            OverlayController.shared.hide()
            AccessibilityColorFilter.restore(accessibilitySnapshot)
            accessibilitySnapshot = nil
        }
    }

    /// Undo a grayscale filter left behind by a previous run that never got to
    /// clean up — a crash, a force quit, or a `SIGKILL`. The filter is a
    /// persistent system-wide preference, so without this the user's whole Mac
    /// stays gray with nothing pointing back at ScreenGrade.
    static func recoverInterruptedGrayscale() {
        guard !enabled else { return }
        AccessibilityColorFilter.restoreOrphanedSnapshot()
    }
}

// MARK: - Accessibility Color Filters (MediaAccessibility)

private enum AccessibilityColorFilter {
    private static let colorCategory = 1
    private static let grayscaleType = 1

    struct AccessibilitySnapshot: Sendable {
        let enabled: Bool
        let type: Int
        let grayscaleIntensity: Double
    }

    private static let getEnabled = loadSym("MADisplayFilterPrefGetCategoryEnabled") {
        unsafeBitCast($0, to: (@convention(c) (Int) -> Bool).self)
    }
    private static let setEnabled = loadSym("MADisplayFilterPrefSetCategoryEnabled") {
        unsafeBitCast($0, to: (@convention(c) (Int, Bool) -> Void).self)
    }
    private static let getType = loadSym("MADisplayFilterPrefGetType") {
        unsafeBitCast($0, to: (@convention(c) (Int) -> Int).self)
    }
    private static let setType = loadSym("MADisplayFilterPrefSetType") {
        unsafeBitCast($0, to: (@convention(c) (Int, Int) -> Void).self)
    }
    private static let getGray = loadSym("MADisplayFilterPrefGetGrayscaleCorrectionIntensity") {
        unsafeBitCast($0, to: (@convention(c) (Int) -> Double).self)
    }
    private static let setGray = loadSym("MADisplayFilterPrefSetGrayscaleCorrectionIntensity") {
        unsafeBitCast($0, to: (@convention(c) (Int, Double) -> Void).self)
    }
    private static let suspend = loadSym("MADisplayFilterPrefSuspendNotifications") {
        unsafeBitCast($0, to: (@convention(c) (Bool) -> Void).self)
    }

    static func enableGrayscale() -> AccessibilitySnapshot? {
        guard
            let getEnabled,
            let setEnabled,
            let getType,
            let setType,
            let getGray,
            let setGray
        else {
            return nil
        }

        let snapshot = AccessibilitySnapshot(
            enabled: getEnabled(colorCategory),
            type: getType(colorCategory),
            grayscaleIntensity: getGray(colorCategory)
        )

        // Persist before touching anything. If this process dies between here
        // and `restore`, the next launch is the only thing that can put the
        // user's settings back.
        persist(snapshot)

        suspend?(true)
        setType(colorCategory, grayscaleType)
        setGray(colorCategory, 1.0)
        setEnabled(colorCategory, true)
        suspend?(false)
        postSettingsChanged()
        return snapshot
    }

    static func restore(_ snapshot: AccessibilitySnapshot?) {
        guard
            let snapshot,
            let setEnabled,
            let setType,
            let setGray
        else {
            return
        }

        suspend?(true)
        setEnabled(colorCategory, snapshot.enabled)
        setType(colorCategory, snapshot.type)
        setGray(colorCategory, snapshot.grayscaleIntensity)
        suspend?(false)
        postSettingsChanged()
        persist(nil)
    }

    /// Restore a snapshot that a previous run persisted but never consumed.
    static func restoreOrphanedSnapshot() {
        guard let orphaned = loadPersisted() else { return }
        restore(orphaned)
    }

    // MARK: - Snapshot persistence

    private static let snapshotKey = "ScreenGrade.accessibilityColorFilterSnapshot"

    private static func persist(_ snapshot: AccessibilitySnapshot?) {
        let defaults = UserDefaults.standard
        guard let snapshot else {
            defaults.removeObject(forKey: snapshotKey)
            return
        }
        defaults.set(
            [
                "enabled": snapshot.enabled,
                "type": snapshot.type,
                "grayscaleIntensity": snapshot.grayscaleIntensity
            ],
            forKey: snapshotKey
        )
    }

    private static func loadPersisted() -> AccessibilitySnapshot? {
        guard
            let stored = UserDefaults.standard.dictionary(forKey: snapshotKey),
            let enabled = stored["enabled"] as? Bool,
            let type = stored["type"] as? Int,
            let intensity = stored["grayscaleIntensity"] as? Double
        else {
            return nil
        }
        return AccessibilitySnapshot(
            enabled: enabled,
            type: type,
            grayscaleIntensity: intensity
        )
    }

    private static func postSettingsChanged() {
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

    private static func loadSym<T>(_ name: String, cast: (UnsafeMutableRawPointer) -> T) -> T? {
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
}

// MARK: - Backdrop overlay (CABackdropLayer + CAFilter)

@MainActor
private final class OverlayController {
    static let shared = OverlayController()

    private var windows: [NSWindow] = []
    private var screenObserver: NSObjectProtocol?
    private var currentTint: GrayscaleTint = .neutral

    func show(tint: GrayscaleTint) {
        currentTint = tint
        if windows.isEmpty {
            buildWindows()
            startObservingScreens()
        } else {
            applyTint(tint)
            for window in windows {
                window.orderFrontRegardless()
            }
        }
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
        applyTint(currentTint)
    }

    private func applyTint(_ tint: GrayscaleTint) {
        for window in windows {
            (window.contentView as? BackdropFilterView)?.apply(tint: tint)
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
        apply(tint: .neutral)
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
        wantsLayer = true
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
        layer?.addSublayer(backdrop)
        backdropLayer = backdrop
    }

    func apply(tint: GrayscaleTint) {
        guard let backdropLayer else { return }
        backdropLayer.filters = CAFilterFactory.filters(for: tint)
    }
}

/// Thin wrapper around private `CAFilter`.
private enum CAFilterFactory {
    static func filters(for tint: GrayscaleTint) -> [Any]? {
        switch tint {
        case .neutral, .silver, .warm:
            // Desaturate the backdrop completely. Warm/silver character still
            // comes from the per-channel gamma curve applied underneath.
            if let saturate = makeFilter(type: "colorSaturate") {
                saturate.setValue(0.0, forKey: "inputAmount")
                return [saturate]
            }
            return nil
        }
    }

    private static func makeFilter(type: String) -> NSObject? {
        guard
            let filterClass = NSClassFromString("CAFilter") as? NSObject.Type
        else {
            return nil
        }
        let selector = NSSelectorFromString("filterWithType:")
        guard filterClass.responds(to: selector) else {
            return nil
        }
        return filterClass.perform(selector, with: type)?.takeUnretainedValue() as? NSObject
    }
}

// notify(3)
@_silgen_name("notify_post")
private func notify_post(_ name: UnsafePointer<CChar>) -> Int32
