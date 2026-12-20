import SwiftUI
import AppKit

@main
struct HalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Settings {
            SettingsView()
                .environmentObject(delegate.store)
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button(L("Ayarlar…", "Settings…")) { delegate.statusBar?.showSettings() }
                    .keyboardShortcut(",")
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = AppStore()
    var statusBar: StatusBarController?
    private var terminationSignal: DispatchSourceSignal?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NotificationService.shared.install()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        signal(SIGTERM, SIG_IGN)
        let terminationSignal = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        terminationSignal.setEventHandler { NSApp.terminate(nil) }
        terminationSignal.resume()
        self.terminationSignal = terminationSignal
        if !HalWorkspaceWindow.hasOpenWindows { NSApp.setActivationPolicy(.accessory) }
        store.applyPersistedModes()
        statusBar = StatusBarController(store: store)
        statusBar?.showWelcomeIfNeeded()
        UpdateController.start()
        SystemUpdateService.shared.startBackgroundChecks()
    }

    /// Opening the .app again should offer a window even though Hâl has no Dock icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if HalWorkspaceWindow.hasOpenWindows { return true }
        statusBar?.showSettings()
        return false
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { MarkdownWindows.shared.open(url) }
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        let url = URL(fileURLWithPath: filename)
        guard MarkdownParser.isMarkdownFile(url) else { return false }
        MarkdownWindows.shared.open(url)
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MarkdownWindows.shared.confirmQuit() ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        WindowSwitcher.shared.shutdown()
        DisplayController.shared.shutdown()
        VolumeMixer.shared.shutdown()
        WakeController.shared.stop()
        DeviceModes.shared.shutdown()
        FocusTracker.shared.stop()
        // Bekleyen günlük kaydı diske yaz; son dakikaların odak süresi kaybolmasın.
        DailyLog.shared.flush()
    }
}
