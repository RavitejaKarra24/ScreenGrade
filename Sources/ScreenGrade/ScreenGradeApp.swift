import AppKit
import Darwin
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
    private var session: GradeSession?
    private var statusBarController: StatusBarController?
    private var signalSources: [DispatchSourceSignal] = []
    private var showPanelObserver: NSObjectProtocol?

    static let showPanelNotification = Notification.Name("local.ravitejakarra.ScreenGrade.showPanel")

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Two copies would each treat the other's look as "the screen's own
        // colours" and stack grades. The second copy asks the first to show its
        // panel instead, then leaves without touching the display.
        guard InstanceLock.acquire() else {
            DistributedNotificationCenter.default().postNotificationName(
                Self.showPanelNotification,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            NSApp.terminate(nil)
            return
        }

        // Never throws: recovering a stuck black & white filter happens first,
        // and a display that can't be read is shown as a status, not a crash.
        let controller = DisplayColorController()
        let session = GradeSession(controller: controller)
        self.session = session
        let statusBarController = StatusBarController(session: session)
        self.statusBarController = statusBarController

        let firstLaunch = session.isFirstLaunch
        session.restoreRememberedLook()
        installTerminationSignalHandlers()

        showPanelObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.showPanelNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.statusBarController?.showPopover() }
        }

        if firstLaunch {
            // The app has no window or Dock icon; show people where it lives.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.statusBarController?.showPopover()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        session?.shutdown()
    }

    /// Opening the app again from Finder, Spotlight, or Launchpad shows the panel,
    /// so the controls stay reachable even when the menu-bar icon is hidden
    /// behind the notch or a menu-bar manager.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController?.showPopover()
        return false
    }

    /// `pkill`, `kill`, logout scripts, and installers send SIGTERM, which AppKit
    /// does not turn into `applicationWillTerminate`. Without this, black & white
    /// would stay on system-wide after an update.
    private func installTerminationSignalHandlers() {
        for signalNumber in [SIGTERM, SIGINT, SIGHUP] {
            signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler { [weak self] in
                MainActor.assumeIsolated {
                    self?.session?.shutdown()
                }
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }
}

/// An advisory lock held for the life of the process. The kernel releases it
/// when the process exits for any reason, so a crash never leaves it stuck.
private enum InstanceLock {
    nonisolated(unsafe) private static var descriptor: Int32 = -1

    static func acquire() -> Bool {
        let fileManager = FileManager.default
        guard let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return true
        }
        let directory = support.appendingPathComponent("ScreenGrade", isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appendingPathComponent("instance.lock").path

        let fd = open(path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else {
            return true // Can't lock: better to run than to refuse to start.
        }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            return false
        }
        descriptor = fd
        return true
    }
}
