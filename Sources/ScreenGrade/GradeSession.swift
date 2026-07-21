import AppKit
import Observation
import ScreenGradeCore

@MainActor
@Observable
final class GradeSession {
    private(set) var activePreset: ColorPreset
    private(set) var errorMessage: String?

    private let displayController: DisplayColorController

    init(displayController: DisplayColorController) {
        self.displayController = displayController
        self.activePreset = displayController.activePreset
    }

    var isGrading: Bool {
        activePreset != .neutral
    }

    func apply(_ preset: ColorPreset) {
        do {
            try displayController.apply(preset)
            activePreset = displayController.activePreset
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func reset() {
        apply(.neutral)
    }

    func handleMainDisplayChange() {
        do {
            try displayController.handleMainDisplayChange()
            activePreset = displayController.activePreset
            errorMessage = nil
        } catch {
            activePreset = displayController.activePreset
            errorMessage = error.localizedDescription
        }
    }

    func shutdown() {
        displayController.shutdown()
        activePreset = .neutral
    }

    func quit() {
        shutdown()
        NSApp.terminate(nil)
    }

    func dismissError() {
        errorMessage = nil
    }
}
