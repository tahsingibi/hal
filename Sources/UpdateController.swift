import AppKit
import Sparkle

/// Sparkle chooses xml:lang using the system bundle. Select a single-language
/// feed at check time so a language change takes effect without relaunching.
@MainActor
final class UpdateFeed: NSObject, SPUUpdaterDelegate {
    func feedURLString(for updater: SPUUpdater) -> String? {
        guard let source = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String,
              let url = URL(string: source) else { return nil }
        return Self.url(relativeTo: url, language: Language.resolved).absoluteString
    }

    static func url(relativeTo source: URL, language: AppLanguage) -> URL {
        source.deletingLastPathComponent().appendingPathComponent("appcast-\(language.rawValue).xml")
    }
}

@MainActor
enum UpdateController {
    private static let feed = UpdateFeed()
    private static var controller: SPUStandardUpdaterController?

    static func start() {
        guard controller == nil else { return }
        controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: feed,
            userDriverDelegate: nil
        )
    }

    static func check() {
        start()
        NSApp.activate(ignoringOtherApps: true)
        controller?.checkForUpdates(nil)
    }
}
