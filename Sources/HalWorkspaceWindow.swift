import AppKit

/// Only Settings and Markdown participate in the macOS application switcher.
/// Losing focus or minimizing a window doesn't end its lifetime.
@MainActor
class HalWorkspaceWindow: NSWindow {
    private static var presented: Set<ObjectIdentifier> = []

    static var hasOpenWindows: Bool { !presented.isEmpty }

    func present() {
        HalWorkspaceWindow.presented.insert(ObjectIdentifier(self))
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        if isMiniaturized { deminiaturize(nil) }
        makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    override func close() {
        super.close()
        if HalWorkspaceWindow.presented.remove(ObjectIdentifier(self)) != nil,
           !HalWorkspaceWindow.hasOpenWindows {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
