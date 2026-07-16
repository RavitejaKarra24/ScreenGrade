import AppKit
import ScreenGradeCore

@MainActor
final class StatusBarController: NSObject {
    private let displayController: DisplayColorController
    private let statusItem: NSStatusItem
    private var presetItems: [ColorPreset: NSMenuItem] = [:]

    init(displayController: DisplayColorController) {
        self.displayController = displayController
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        configureStatusItem()
        observeDisplayChanges()
        updateCheckmarks()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    private func configureStatusItem() {
        if let image = NSImage(
            systemSymbolName: "camera.filters",
            accessibilityDescription: "ScreenGrade"
        ) {
            image.isTemplate = true
            statusItem.button?.image = image
        } else {
            statusItem.button?.title = "SG"
        }
        statusItem.button?.toolTip = "ScreenGrade"

        let menu = NSMenu()
        for (categoryIndex, category) in PresetCategory.allCases.enumerated() {
            if categoryIndex > 0 {
                menu.addItem(.separator())
            }

            let header = NSMenuItem(title: category.displayName, action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)

            for preset in ColorPreset.allCases where preset.category == category {
                let item = NSMenuItem(
                    title: preset.displayName,
                    action: #selector(selectPreset(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = preset.rawValue
                item.indentationLevel = 1
                item.toolTip = preset.summary
                presetItems[preset] = item
                menu.addItem(item)
            }
        }

        menu.addItem(.separator())

        let resetItem = NSMenuItem(
            title: "Reset to Neutral",
            action: #selector(resetToNeutral),
            keyEquivalent: ""
        )
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit ScreenGrade",
            action: #selector(quit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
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
    private func selectPreset(_ sender: NSMenuItem) {
        guard
            let rawValue = sender.representedObject as? String,
            let preset = ColorPreset(rawValue: rawValue)
        else {
            return
        }

        apply(preset)
    }

    @objc
    private func resetToNeutral() {
        apply(.neutral)
    }

    @objc
    private func quit() {
        displayController.shutdown()
        NSApp.terminate(nil)
    }

    @objc
    private func screenParametersDidChange() {
        do {
            try displayController.handleMainDisplayChange()
        } catch {
            showError(error)
        }
        updateCheckmarks()
    }

    private func apply(_ preset: ColorPreset) {
        do {
            try displayController.apply(preset)
        } catch {
            showError(error)
        }
        updateCheckmarks()
    }

    private func updateCheckmarks() {
        for (preset, item) in presetItems {
            item.state = preset == displayController.activePreset ? .on : .off
        }
    }

    private func showError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Couldn’t Apply Color Preset"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
