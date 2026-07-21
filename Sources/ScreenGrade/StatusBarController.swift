import AppKit
import SwiftUI
import ScreenGradeCore

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate {
    private let session: GradeSession
    private let statusItem: NSStatusItem
    private let popover: NSPopover
    private var eventMonitor: Any?

    init(displayController: DisplayColorController) {
        self.session = GradeSession(displayController: displayController)
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.popover = NSPopover()
        super.init()

        configurePopover()
        configureStatusItem()
        observeDisplayChanges()
        refreshStatusItem()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        // Event monitor is removed when the popover closes; avoid touching
        // non-Sendable monitor state from a nonisolated deinit under Swift 6.
    }

    private func configurePopover() {
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        let rootView = GradePopoverView(session: session) { [weak self] in
            self?.closePopover()
        }
        let hostingController = NSHostingController(rootView: rootView)
        hostingController.sizingOptions = [.intrinsicContentSize]
        popover.contentViewController = hostingController
        popover.contentSize = NSSize(width: 340, height: 560)
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }

        button.imagePosition = .imageLeading
        button.action = #selector(togglePopover(_:))
        button.target = self
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = "ScreenGrade"
    }

    private func observeDisplayChanges() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    @objc
    private func togglePopover(_ sender: Any?) {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    private func showPopover() {
        guard let button = statusItem.button else { return }

        // Keep the accessory app responsive for hover/keyboard inside the popover.
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        button.highlight(true)
        startEventMonitor()
    }

    private func closePopover() {
        popover.performClose(nil)
        statusItem.button?.highlight(false)
        stopEventMonitor()
    }

    private func startEventMonitor() {
        stopEventMonitor()
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                self?.closePopover()
            }
        }
    }

    private func stopEventMonitor() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
    }

    @objc
    private func screenParametersDidChange() {
        session.handleMainDisplayChange()
        refreshStatusItem()
    }

    private func refreshStatusItem() {
        guard let button = statusItem.button else { return }

        let symbolName = session.isGrading ? "camera.filters" : "camera.filters"
        let image = NSImage(
            systemSymbolName: symbolName,
            accessibilityDescription: "ScreenGrade"
        )
        image?.isTemplate = true
        button.image = image

        if session.isGrading {
            let title = session.activePreset.compactName
            button.title = " \(title)"
            button.font = NSFont.systemFont(ofSize: 12, weight: .medium)
            button.toolTip = "ScreenGrade — \(session.activePreset.displayName)"
        } else {
            button.title = ""
            button.toolTip = "ScreenGrade — Neutral"
        }
    }

    // MARK: - NSPopoverDelegate

    func popoverDidShow(_ notification: Notification) {
        refreshStatusItem()
    }

    func popoverDidClose(_ notification: Notification) {
        statusItem.button?.highlight(false)
        stopEventMonitor()
        refreshStatusItem()
    }

    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        true
    }
}

// Observe session changes from the status item without coupling SwiftUI deeply.
extension StatusBarController {
    /// Call after constructing so the status item tracks live grade changes.
    func startObservingSession() {
        // @Observable has no classic publisher; poll via withObservationTracking loop.
        observeSessionChanges()
    }

    private func observeSessionChanges() {
        withObservationTracking {
            _ = session.activePreset
            _ = session.errorMessage
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.refreshStatusItem()
                self?.observeSessionChanges()
            }
        }
    }
}
