import AppKit
import CoreGraphics
import ScreenGradeCore
import SwiftUI

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate, NSMenuDelegate {
    let session: GradeSession
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var distributedObservers: [NSObjectProtocol] = []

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

    // MARK: - Setup

    private func configurePopover() {
        // `.transient` already closes the panel on any outside click, so no
        // global event monitor is needed.
        popover.behavior = .transient
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        popover.delegate = self

        let rootView = GradePopoverView(session: session) { [weak self] in
            self?.closePopover()
        }
        let hostingController = NSHostingController(rootView: rootView)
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
            MainActor.assumeIsolated { self?.session.systemDisplayEventOccurred() }
        })

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ] {
            workspaceObservers.append(workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.session.systemDisplayEventOccurred() }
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
            MainActor.assumeIsolated { self?.session.systemDisplayEventOccurred() }
        })

        // Display reconfiguration (connect, disconnect, mode change) as seen by
        // Quartz, which fires for paths the AppKit notification can miss.
        CGDisplayRegisterReconfigurationCallback({ _, flags, context in
            guard !flags.contains(.beginConfigurationFlag), let context else { return }
            let controller = Unmanaged<StatusBarController>.fromOpaque(context).takeUnretainedValue()
            DispatchQueue.main.async {
                MainActor.assumeIsolated { controller.session.systemDisplayEventOccurred() }
            }
        }, Unmanaged.passUnretained(self).toOpaque())
    }

    // MARK: - Clicks

    @objc
    private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    func showPopover() {
        guard let button = statusItem.button, !popover.isShown else { return }
        session.preparePanel(for: button.window?.screen)
        // Activate cooperatively so keyboard focus is available in the panel,
        // without yanking focus from whatever the person was typing in.
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        button.highlight(true)
    }

    private func closePopover() {
        popover.performClose(nil)
        statusItem.button?.highlight(false)
    }

    // MARK: - Right-click menu

    private func showMenu() {
        if popover.isShown {
            closePopover()
        }
        guard let button = statusItem.button else { return }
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

        if session.needsAttention, session.isGrading {
            menu.addItem(item("Re-apply \(session.selection.displayName)", #selector(menuRetry)))
        }
        if session.isGrading {
            menu.addItem(item(session.isPaused ? "Resume" : "Pause", #selector(menuTogglePause)))
            if !session.isPaused {
                menu.addItem(item("Pause for 1 Hour", #selector(menuPauseHour)))
            }
            menu.addItem(item("Turn Off", #selector(menuTurnOff)))
        } else {
            for preset in session.favorites.prefix(5) {
                menu.addItem(item(preset.displayName, #selector(menuSelectFavorite(_:)), represented: preset.rawValue))
            }
        }

        menu.addItem(.separator())
        menu.addItem(item("Open ScreenGrade…", #selector(menuOpenPanel)))
        let login = item("Launch at Login", #selector(menuToggleLogin))
        login.state = session.launchesAtLogin ? .on : .off
        menu.addItem(login)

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
    @objc private func menuToggleLogin() { session.toggleLaunchAtLogin() }
    @objc private func menuQuit() { session.quit() }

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
        if session.needsAttention, session.isGrading {
            symbol = "exclamationmark.triangle"
        } else if session.isPaused || session.isComparing {
            symbol = "pause.circle"
        } else {
            symbol = "camera.filters"
            badged = session.status == .applied
        }

        let description = "ScreenGrade — \(session.statusLine)"
        button.image = Self.icon(symbol: symbol, badged: badged, description: description)
        button.toolTip = description
        button.setAccessibilityLabel(description)
    }

    private static func icon(symbol: String, badged: Bool, description: String) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        guard let base = NSImage(systemSymbolName: symbol, accessibilityDescription: description)?
            .withSymbolConfiguration(configuration)
        else {
            return nil
        }
        guard badged else {
            base.isTemplate = true
            return base
        }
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
        image.accessibilityDescription = description
        return image
    }

    private func observeSessionChanges() {
        withObservationTracking {
            _ = session.status
            _ = session.selection
            _ = session.isPaused
            _ = session.isComparing
            _ = session.errorMessage
            _ = session.strength
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.refreshStatusItem()
                self?.observeSessionChanges()
            }
        }
    }

    // MARK: - NSPopoverDelegate

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
        session.endCompare()
        session.hoveredPreset = nil
    }
}
