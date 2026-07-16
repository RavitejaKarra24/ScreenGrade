import AppKit
import ScreenGradeCore

@main
enum ScreenGradeApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()

        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        application.run()
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate {
    private var displayController: DisplayColorController?
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let displayController = try DisplayColorController()
            self.displayController = displayController
            statusBarController = StatusBarController(displayController: displayController)
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "ScreenGrade Couldn’t Start"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        displayController?.shutdown()
    }
}
