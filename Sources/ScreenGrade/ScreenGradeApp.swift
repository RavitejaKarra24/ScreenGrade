import AppKit
import Darwin
import Foundation
import ScreenGradeCore

@main
enum ScreenGradeApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = AppDelegate()

        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        // NSApplication.delegate is weak; extend lifetime explicitly across run().
        withExtendedLifetime(delegate) {
            application.run()
        }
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
        // colours" and stack grades. Distinguish "already running" from an
        // infrastructure lock failure so we never silently run unlocked or
        // silently exit on an unrelated filesystem error.
        switch InstanceLock.acquire() {
        case .acquired:
            break
        case .alreadyRunning:
            DistributedNotificationCenter.default().postNotificationName(
                Self.showPanelNotification,
                object: nil,
                userInfo: nil,
                deliverImmediately: true
            )
            NSApp.terminate(nil)
            return
        case let .failed(reason):
            fputs("ScreenGrade: could not acquire single-instance lock (\(reason)); exiting safely.\n", stderr)
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "ScreenGrade couldn’t start safely"
            alert.informativeText = "ScreenGrade couldn’t create its single-instance lock file (\(reason)), so it exited without changing your display."
            alert.addButton(withTitle: "Quit")
            NSApp.activate()
            alert.runModal()
            NSApp.terminate(nil)
            return
        }

        // Install signal handlers and reopen observer BEFORE touching the
        // display or restoring a remembered look, so a signal or rapid second
        // launch during startup is never missed.
        installTerminationSignalHandlers()
        showPanelObserver = DistributedNotificationCenter.default().addObserver(
            forName: Self.showPanelNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.statusBarController?.showPopover() }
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

        if firstLaunch {
            // The app has no window or Dock icon; show people where it lives.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
                self?.statusBarController?.showPopover()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        cleanupAndShutdown()
    }

    /// Opening the app again from Finder, Spotlight, or Launchpad shows the panel,
    /// so the controls stay reachable even when the menu-bar icon is hidden
    /// behind the notch or a menu-bar manager.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        statusBarController?.showPopover()
        return false
    }

    private func cleanupAndShutdown() {
        if let showPanelObserver {
            DistributedNotificationCenter.default().removeObserver(showPanelObserver)
            self.showPanelObserver = nil
        }
        for source in signalSources {
            source.cancel()
        }
        signalSources.removeAll()
        statusBarController?.invalidate()
        session?.shutdown()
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
                    self?.cleanupAndShutdown()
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
    enum Result {
        case acquired
        case alreadyRunning
        case failed(String)
    }

    nonisolated(unsafe) private static var descriptor: Int32 = -1

    static func acquire() -> Result {
        let candidates = lockFileCandidates()
        var lastError = "no writable lock directory"

        for url in candidates {
            let directory = url.deletingLastPathComponent()
            do {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            } catch {
                lastError = error.localizedDescription
                continue
            }

            let fd = open(url.path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
            if fd < 0 {
                lastError = String(cString: strerror(errno))
                continue
            }

            if flock(fd, LOCK_EX | LOCK_NB) == 0 {
                descriptor = fd
                return .acquired
            }

            let lockErrno = errno
            close(fd)
            if lockErrno == EWOULDBLOCK || lockErrno == EAGAIN {
                return .alreadyRunning
            }
            lastError = String(cString: strerror(lockErrno))
        }

        return .failed(lastError)
    }

    private static func lockFileCandidates() -> [URL] {
        var urls: [URL] = []
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            urls.append(
                support
                    .appendingPathComponent("ScreenGrade", isDirectory: true)
                    .appendingPathComponent("instance.lock")
            )
        }
        let tempDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        urls.append(tempDir.appendingPathComponent("local.ravitejakarra.ScreenGrade.\(getuid()).lock"))
        return urls
    }
}
