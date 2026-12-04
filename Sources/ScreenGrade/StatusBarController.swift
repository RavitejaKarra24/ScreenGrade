import AppKit
import CoreGraphics
import os
import ScreenGradeCore
import SwiftUI

private final class DisplayReconfigurationToken: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock<StatusBarController?>(initialState: nil)

    init(controller: StatusBarController) {
        lock.withLock { $0 = controller }
    }

    func controller() -> StatusBarController? {
        lock.withLock { $0 }
    }

    func clear() {
        lock.withLock { $0 = nil }
    }
}

private let displayReconfigurationCallback: CGDisplayReconfigurationCallBack = { _, flags, context in
    guard !flags.contains(.beginConfigurationFlag), let context else { return }
    let token = Unmanaged<DisplayReconfigurationToken>.fromOpaque(context).takeUnretainedValue()
    DispatchQueue.main.async {
        MainActor.assumeIsolated {
            token.controller()?.session.systemDisplayEventOccurred(reason: .wakeOrReconfiguration)
        }
    }
}

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate, NSWindowDelegate {
    let session: GradeSession
    let hoverState = PopoverHoverState()

    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var fallbackPanel: NSPanel?
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []
    private var reconfigurationToken: Unmanaged<DisplayReconfigurationToken>?
    private var isInvalidated = false

    private struct IconKey: Hashable {
        let symbol: String
        let badged: Bool
    }

    private var lastIconKey: IconKey?
    private static var iconCache: [IconKey: NSImage] = [:]

    init(session: GradeSession) {
        self.session = session
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        self.popover = NSPopover()
        super.init()

        configurePopover()
        configureStatusItem()
        observeSystemEvents()
        refreshStatusItem()
        observeSessionChanges()
    }

    deinit {
        // Explicit cleanup should happen via `invalidate()` on MainActor before
        // teardown; if deallocated directly, still remove any registered C callback.
        if let token = reconfigurationToken {
            token.takeUnretainedValue().clear()
            CGDisplayRemoveReconfigurationCallback(displayReconfigurationCallback, token.toOpaque())
            token.release()
            reconfigurationToken = nil
        }
    }

    func invalidate() {
        guard !isInvalidated else { return }
        isInvalidated = true

        if popover.isShown {
            popover.performClose(nil)
        }
        fallbackPanel?.close()
        fallbackPanel = nil

        let center = NotificationCenter.default
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()

        let workspace = NSWorkspace.shared.notificationCenter
        for observer in workspaceObservers {
            workspace.removeObserver(observer)
        }
        workspaceObservers.removeAll()

        let distributed = DistributedNotificationCenter.default()
        for observer in distributedObservers {
            distributed.removeObserver(observer)
        }
        distributedObservers.removeAll()

        if let token = reconfigurationToken {
            token.takeUnretainedValue().clear()
            CGDisplayRemoveReconfigurationCallback(displayReconfigurationCallback, token.toOpaque())
            token.release()
            reconfigurationToken = nil
        }
    }

    // MARK: - Setup

    private func makeRootView() -> GradePopoverView {
        GradePopoverView(session: session, hoverState: hoverState) { [weak self] in
            self?.closePanel()
        }
    }

    private func configurePopover() {
        // `.transient` already closes the panel on any outside click, so no
        // global event monitor is needed.
        popover.behavior = .transient
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.delegate = self

        let hostingController = NSHostingController(rootView: makeRootView())
        hostingController.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hostingController
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }

        button.imagePosition = .imageOnly
        button.action = #selector(statusItemClicked(_:))
        button.target = self
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    private func observeSystemEvents() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.session.systemDisplayEventOccurred(reason: .wakeOrReconfiguration)
            }
        })

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ] {
            workspaceObservers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.session.systemDisplayEventOccurred(reason: .wakeOrReconfiguration)
                }
            })
        }
        workspaceObservers.append(workspace.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.session.accessibilityOptionsChanged()
                self?.popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            }
        })

        // A new ColorSync profile does not reliably post a screen-parameters
        // change, but ColorSync announces it. The name is the value of
        // kColorSyncDisplayDeviceProfilesNotification (ColorSyncDevice.h); the C
        // global itself is not usable under Swift 6 strict concurrency.
        distributedObservers.append(DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.ColorSync.DisplayProfileNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.session.systemDisplayEventOccurred(reason: .colorSyncProfileChanged)
            }
        })

        // Display reconfiguration (connect, disconnect, mode change) as seen by
        // Quartz, which fires for paths the AppKit notification can miss.
        let token = Unmanaged.passRetained(DisplayReconfigurationToken(controller: self))
        let result = CGDisplayRegisterReconfigurationCallback(displayReconfigurationCallback, token.toOpaque())
        if result == .success {
            reconfigurationToken = token
        } else {
            token.takeUnretainedValue().clear()
            token.release()
            fputs("ScreenGrade: CGDisplayRegisterReconfigurationCallback failed (\(result.rawValue)).\n", stderr)
        }
    }

    // MARK: - Clicks

    @objc
    private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if popover.isShown || fallbackPanel?.isVisible == true {
            closePanel()
        } else {
            showPopover()
        }
    }

    /// Shows the control panel anchored to the status item if it is visible on
    /// screen; otherwise opens a standalone floating panel so reopening from
    /// Finder or Spotlight always reaches controls even behind a notch or
    /// menu-bar manager.
    func showPopover() {
        if let button = statusItem.button, isStatusItemVisible(button) {
            fallbackPanel?.close()
            guard !popover.isShown else { return }
            session.preparePanel(for: button.window?.screen)
            // Activate cooperatively so keyboard focus is available in the panel,
            // without yanking focus from whatever the person was typing in.
            NSApp.activate()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            button.highlight(true)
            return
        }

        showFallbackPanel()
    }

    private func isStatusItemVisible(_ button: NSStatusBarButton) -> Bool {
        guard let window = button.window, window.isVisible else { return false }
        let frame = window.frame
        guard frame.width > 1, frame.height > 1 else { return false }
        return NSScreen.screens.contains { $0.frame.intersects(frame) }
    }

    private func showFallbackPanel() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        session.preparePanel(for: screen)

        if let existing = fallbackPanel {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate()
            return
        }

        let hostingController = NSHostingController(rootView: makeRootView())
        hostingController.sizingOptions = [.preferredContentSize]

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: session.panelHeight),
            styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.title = "ScreenGrade"
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.contentViewController = hostingController
        panel.delegate = self

        if let visibleFrame = screen?.visibleFrame {
            let x = visibleFrame.maxX - 340 - 16
            let y = visibleFrame.maxY - session.panelHeight - 16
            panel.setFrameOrigin(NSPoint(x: max(visibleFrame.minX + 16, x), y: max(visibleFrame.minY + 16, y)))
        } else {
            panel.center()
        }

        fallbackPanel = panel
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    private func closePanel() {
        if popover.isShown {
            popover.performClose(nil)
            statusItem.button?.highlight(false)
        }
        if let fallbackPanel, fallbackPanel.isVisible {
            fallbackPanel.close()
        }
    }

    // MARK: - Right-click menu

    private func showMenu() {
        closePanel()
        guard let button = statusItem.button else { return }
        session.refreshLaunchAtLogin()
        let menu = buildMenu()
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        let header = NSMenuItem(title: session.statusLine, action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        if session.canRetry {
            let title = session.retryTargetName.map { "Re-apply \($0)" } ?? "Try Again"
            menu.addItem(item(title, #selector(menuRetry)))
        }
        if session.isGrading {
            menu.addItem(item(session.isPaused ? "Resume" : "Pause", #selector(menuTogglePause)))
            if !session.isPaused {
                menu.addItem(item("Pause for 1 Hour", #selector(menuPauseHour)))
            }
            menu.addItem(item("Turn Off", #selector(menuTurnOff)))
        }

        if !session.favorites.isEmpty {
            if session.isGrading || session.canRetry {
                menu.addItem(.separator())
            }
            let favHeader = NSMenuItem(title: "Favourites", action: nil, keyEquivalent: "")
            favHeader.isEnabled = false
            menu.addItem(favHeader)
            let visibleLimit = 8
            for preset in session.favorites.prefix(visibleLimit) {
                let favItem = item(preset.displayName, #selector(menuSelectFavorite(_:)), represented: preset.rawValue)
                if session.selection == preset {
                    favItem.state = .on
                }
                menu.addItem(favItem)
            }
            if session.favorites.count > visibleLimit {
                let more = NSMenuItem(
                    title: "Showing \(visibleLimit) of \(session.favorites.count) favourites…",
                    action: #selector(menuOpenPanel),
                    keyEquivalent: ""
                )
                more.target = self
                menu.addItem(more)
            }
        }

        menu.addItem(.separator())
        menu.addItem(item("Open ScreenGrade…", #selector(menuOpenPanel)))

        switch session.launchAtLoginState {
        case .enabled:
            let login = item("Launch at Login", #selector(menuToggleLogin))
            login.state = .on
            menu.addItem(login)
        case .requiresApproval:
            menu.addItem(item("Launch at Login (Approve in Settings…)", #selector(menuOpenLoginSettings)))
            menu.addItem(item("Turn Off Launch at Login", #selector(menuDisableLogin)))
        case .disabled, .unavailable:
            let login = item("Launch at Login", #selector(menuToggleLogin))
            login.state = .off
            menu.addItem(login)
        }

        menu.addItem(.separator())
        let about = NSMenuItem(title: Self.versionLine, action: nil, keyEquivalent: "")
        about.isEnabled = false
        menu.addItem(about)
        let quit = item("Quit ScreenGrade", #selector(menuQuit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
        return menu
    }

    private func item(_ title: String, _ action: Selector, represented: Any? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = represented
        return item
    }

    static var versionLine: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "dev"
        let build = info["CFBundleVersion"] as? String
        let revision = info["ScreenGradeSourceRevision"] as? String
        var line = "ScreenGrade \(version)"
        let details = [build, revision].compactMap { $0 }
        if !details.isEmpty {
            line += " (\(details.joined(separator: ", ")))"
        }
        return line
    }

    @objc private func menuRetry() { session.retry() }
    @objc private func menuTogglePause() { session.togglePause() }
    @objc private func menuPauseHour() { session.pause(for: 3_600) }
    @objc private func menuTurnOff() { session.turnOff() }
    @objc private func menuOpenPanel() { showPopover() }
    @objc private func menuOpenLoginSettings() { session.openLoginItemsSettings() }
    @objc private func menuQuit() { session.quit() }

    @objc private func menuToggleLogin() {
        if !session.toggleLaunchAtLogin() {
            showPopover()
        }
    }

    @objc private func menuDisableLogin() {
        if !session.unregisterLaunchAtLogin() {
            showPopover()
        }
    }

    @objc
    private func menuSelectFavorite(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let preset = ColorPreset(rawValue: raw) else { return }
        session.select(preset)
        if session.pendingMonoPreset != nil {
            showPopover() // the one-time black & white explanation lives in the panel
        }
    }

    // MARK: - Icon

    /// The icon is always a template image, so macOS draws it in the right
    /// colour for light, dark, and tinted menu bars. State is shown by shape:
    /// plain when off, a dot when a look is on, a pause glyph when paused, and
    /// a warning triangle when something needs attention.
    private func refreshStatusItem() {
        guard let button = statusItem.button else { return }

        let symbol: String
        var badged = false
        if session.needsAttention {
            symbol = "exclamationmark.triangle"
        } else if session.isPaused || session.isComparing {
            symbol = "pause.circle"
        } else {
            symbol = "camera.filters"
            badged = session.status == .applied && session.strength > 0
        }

        let description = "ScreenGrade — \(session.statusLine)"
        let key = IconKey(symbol: symbol, badged: badged)
        if key != lastIconKey {
            lastIconKey = key
            if let image = Self.cachedIcon(for: key, description: description) {
                button.image = image
                button.title = ""
                button.imagePosition = .imageOnly
            } else {
                // Fallback if a system symbol is unavailable so the menu bar item never vanishes.
                button.image = nil
                button.title = session.needsAttention ? "SG!" : "SG"
                button.imagePosition = .noImage
            }
        }
        button.image?.accessibilityDescription = description
        button.toolTip = description
        button.setAccessibilityLabel(description)
    }

    private static func cachedIcon(for key: IconKey, description: String) -> NSImage? {
        if let cached = iconCache[key] {
            return cached
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        guard let base = NSImage(systemSymbolName: key.symbol, accessibilityDescription: description)?
            .withSymbolConfiguration(configuration)
        else {
            return nil
        }
        let result: NSImage
        if !key.badged {
            base.isTemplate = true
            result = base
        } else {
            let size = NSSize(width: max(base.size.width, 18), height: max(base.size.height, 16))
            let image = NSImage(size: size, flipped: false) { bounds in
                let origin = NSPoint(
                    x: (bounds.width - base.size.width) / 2,
                    y: (bounds.height - base.size.height) / 2
                )
                base.draw(at: origin, from: .zero, operation: .sourceOver, fraction: 1)
                let dot = NSRect(x: bounds.maxX - 5.5, y: bounds.minY, width: 5.5, height: 5.5)
                NSBezierPath(ovalIn: dot).fill()
                return true
            }
            image.isTemplate = true
            result = image
        }
        iconCache[key] = result
        return result
    }

    private func observeSessionChanges() {
        guard !isInvalidated else { return }
        withObservationTracking {
            _ = session.status
            _ = session.selection
            _ = session.pauseMode
            _ = session.isComparing
            _ = session.errorMessage
            _ = session.loginItemError
            _ = session.handoffWarning
            _ = session.hasPendingGrayscaleRecovery
            // Observe strength only for tooltip updates; cachedIcon skips redraws.
            _ = session.strength
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self, !self.isInvalidated else { return }
                self.refreshStatusItem()
                self.observeSessionChanges()
            }
        }
    }

    // MARK: - NSPopoverDelegate & NSWindowDelegate

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
        session.popoverDidClose()
        hoverState.clearAll()
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSPanel, window === fallbackPanel {
            session.popoverDidClose()
            hoverState.clearAll()
        }
    }
}
