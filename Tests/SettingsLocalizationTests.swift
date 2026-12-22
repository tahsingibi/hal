import Foundation
import AppKit
import Sparkle

/// Run using scripts/verify-settings.sh; never opens AppStore or touches user preferences.
@main
struct SettingsLocalizationTests {
    @MainActor private static func verifyMarkdown() throws {
        for level in 1...6 {
            let source = String(repeating: "#", count: level) + " Başlık"
            precondition(MarkdownParser.parse(source) == [.heading(level: level, inlines: [.text("Başlık")])])
        }
        precondition(MarkdownParser.parse("Başlık\r\n---") == [.heading(level: 2, inlines: [.text("Başlık")])])
        precondition(MarkdownParser.parse("~~~swift\n[x]: abc\n~~~") == [.code(language: "swift", text: "[x]: abc")])
        precondition(MarkdownParser.parse("> **A**") == [.quote([.paragraph([.strong([.text("A")])])])])
        precondition(MarkdownParser.parse("~~x~~") == [.paragraph([.strike([.text("x")])])])
        precondition(MarkdownParser.parse("[A][ref]\n\n[ref]: b.md") == [.paragraph([.link(label: [.text("A")], destination: "b.md")])])
        guard case .table(let table) = MarkdownParser.parse("A|B|C\n:---|:---:|---:\na||c").first,
              table.alignments == [.left, .center, .right],
              table.rows == [[[.text("a")], [], [.text("c")]]],
              case .list(_, _, let tasks) = MarkdownParser.parse("- [x] done\n- [ ] todo\n  - nested").first,
              tasks.map(\.checked) == [true, false], tasks.last?.blocks.count == 2
        else { preconditionFailure("Markdown table or tasks") }

        let headings = MarkdownParser.parse("## Başlık 1\n## Başlık 1")
        precondition(MarkdownParser.headingIndex("başlık-1-1", in: headings) == 1)
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        let url = temp.appendingPathComponent("agent.MD")
        let other = temp.appendingPathComponent("claude.md")
        precondition(MarkdownParser.isMarkdownFile(url) && MarkdownParser.isMarkdownFile(other))
        precondition(!MarkdownParser.isMarkdownFile(temp.appendingPathComponent("notes.txt")))
        precondition(MarkdownParser.resolve("claude.md", base: url)?.path == other.path)
        let file = MarkdownFile()
        file.setZoom(5)
        precondition(file.zoom == 50 && !file.dirty)
        file.setZoom(400)
        precondition(file.zoom == 300 && MarkdownFile().zoom == 100)
        file.setZoom(100)
        let original = "\u{feff}## Başlık\r\n"
        try Data(original.utf8).write(to: url)
        try file.load(url)
        precondition(!file.editing && !file.dirty && !file.changedOnDisk && file.encodedText == original)
        file.editing = true
        file.text += "Test"
        precondition(file.dirty && MarkdownWindows.shared.save(file))
        let result = try Data(contentsOf: url)
        precondition(!file.dirty && result == Data((original + "Test").utf8))
        try Data("external".utf8).write(to: url)
        precondition(file.changedOnDisk)
        print("PASS: Markdown syntax, paths, viewer, UTF-8 save and external changes")
    }

    private static func verifyAntigravity() throws {
        func windows(_ groups: String) throws -> [QuotaWindow] {
            let text = #"{"status":"SUCCESS","command":{"name":"usage","data":{"groups":\#(groups)}}}"# + "\n"
            return UsageService.antigravityWindows(try AntigravityCLI.parse(status: 0, text: text).get().usage)
        }
        // agy reports what is left; Hâl shows what is used.
        let weekly = try windows(#"[{"name":"Gemini Models","buckets":[{"id":"gemini-weekly","name":"Weekly Limit Remaining","window":"weekly","remaining_fraction":0.73,"reset_time":"2026-12-26T22:17:02Z"}]}]"#)
        precondition(weekly.count == 1 && weekly[0].percentText == "27%" && weekly[0].windowMinutes == 10_080)
        precondition(weekly[0].title == L("Haftalık", "Weekly") && weekly[0].detail == nil)
        precondition(weekly[0].resetsAt == ISO8601DateFormatter().date(from: "2026-12-26T22:17:02Z"))
        let full = try windows(#"[{"name":"Gemini Models","buckets":[{"id":"w","window":"weekly","remaining_fraction":0}]}]"#)
        precondition(full[0].percentText == "100%" && full[0].detail != nil && full[0].resetsAt == nil)
        // A missing fraction is unknown, never an exhausted or unused quota.
        let partial = try windows(#"[{"name":"A Models","buckets":[{"id":"w","window":"weekly"},{"id":"c","name":"Credits Remaining","remaining_amount":12}]},{"name":"B Models","buckets":[{"id":"w","window":"weekly","remaining_fraction":0.5}]},{"name":"Info","buckets":[]}]"#)
        precondition(partial.count == 2 && !partial[0].hasLimit && partial[0].title == "A · Credits")
        precondition(partial[1].percentText == "50%" && partial[1].title == "B · " + L("Haftalık", "Weekly"))
        let empty = AntigravityCLI.Reading(usage: ["groups": [Any]()], observedAt: Date())
        precondition(UsageService.antigravityGroup(empty).status != .ready)

        func failure(_ status: Int32, _ text: String) -> AntigravityCLI.Failure? {
            if case .failure(let failure) = AntigravityCLI.parse(status: status, text: text) { return failure }
            return nil
        }
        precondition(failure(1, "Error: Please sign in to view account usage.") == .needsSignIn)
        precondition(failure(1, "Error: retrieving quota summary: connection refused") == .unreachable)
        precondition(failure(2, "flags provided but not defined: -json") == .outdated)
        precondition(failure(0, "plain text") == .outdated)

        let old = try JSONDecoder().decode(AppSettings.self, from: Data(#"{"grokEnabled":true}"#.utf8))
        precondition(old.grokEnabled && !old.antigravityEnabled)
        var enabled = old
        enabled.antigravityEnabled = true
        let saved = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(enabled))
        precondition(saved.antigravityEnabled)
        print("PASS: Antigravity usage report, failures and setting")
    }

    @MainActor static func main() throws {
        try verifyMarkdown()
        try verifyAntigravity()
        let decoder = JSONDecoder()
        let defaults = try decoder.decode(AppSettings.self, from: Data("{}".utf8))
        precondition(defaults.moduleOrder.isEmpty && !defaults.compactPanel)
        precondition(defaults.enabledModules == ModuleKind.dashboardCases)
        precondition(defaults.language == .system)
        precondition(!defaults.switcher.enabled && !defaults.displayControlsEnabled)
        precondition(defaults.switcher.appShortcut == .apps)
        precondition(defaults.menuBarCollapsed)
        let explicitOff = try decoder.decode(AppSettings.self, from: Data(#"{"menuBarCollapsed":false}"#.utf8))
        precondition(!explicitOff.menuBarCollapsed)
        precondition(QuotaRotation.next(in: ["claude", "codex", "grok"], after: "claude") == "codex")
        precondition(QuotaRotation.next(in: ["claude", "codex", "grok"], after: "grok") == "claude")
        precondition(QuotaRotation.next(in: ["claude"], after: "removed") == "claude")
        precondition(QuotaRotation.next(in: [], after: "claude") == nil)
        let migrated = try decoder.decode(SwitcherPreferences.self, from: Data(#"{"enabled":true,"shortcut":"controlShiftSpace","showMinimized":false,"includeAppsWithoutWindows":true}"#.utf8))
        precondition(migrated.appShortcut == SwitcherShortcut.controlShiftSpace.key && migrated.minimized == .hidden && migrated.windowless == .all)
        let invalidKey = try decoder.decode(SwitcherPreferences.self, from: Data(#"{"appShortcut":{"code":48,"modifiers":0},"appearanceDelay":-10,"maxColumns":500}"#.utf8))
        precondition(invalidKey.appShortcut == .apps && invalidKey.appearanceDelay == 0 && invalidKey.maxColumns == 12)
        precondition(SwitcherKey.apps.matches(code: 48, flags: SwitcherKey.apps.modifiers | CGEventFlags.maskShift.rawValue))
        precondition(!SwitcherKey.apps.matches(code: 48, flags: CGEventFlags.maskCommand.rawValue))
        precondition(!SwitcherKey(code: 48, modifiers: CGEventFlags.maskShift.rawValue).isValid)
        precondition(SwitcherInput.shouldCommit(flags: 0, required: SwitcherKey.apps.holdMask, pinned: false))
        precondition(!SwitcherInput.shouldCommit(flags: SwitcherKey.apps.modifiers | CGEventFlags.maskShift.rawValue, required: SwitcherKey.apps.holdMask, pinned: false))
        precondition(!SwitcherInput.shouldCommit(flags: 0, required: SwitcherKey.apps.holdMask, pinned: true))
        precondition(!SwitcherInput.shouldCommit(flags: 0, required: 0, pinned: false))
        // Granting permission later must reconnect without reopening Settings;
        // healthy taps, recording and secure input must not trigger restarts.
        precondition(SwitcherInput.shouldReconnect(permissionGranted: true, wasGranted: false, live: false, recording: false, secureInput: false))
        precondition(SwitcherInput.shouldReconnect(permissionGranted: false, wasGranted: true, live: true, recording: false, secureInput: false))
        precondition(SwitcherInput.shouldReconnect(permissionGranted: true, wasGranted: true, live: false, recording: false, secureInput: false))
        precondition(!SwitcherInput.shouldReconnect(permissionGranted: false, wasGranted: false, live: false, recording: false, secureInput: false))
        precondition(!SwitcherInput.shouldReconnect(permissionGranted: true, wasGranted: true, live: true, recording: false, secureInput: false))
        precondition(!SwitcherInput.shouldReconnect(permissionGranted: true, wasGranted: true, live: false, recording: true, secureInput: false))
        precondition(!SwitcherInput.shouldReconnect(permissionGranted: true, wasGranted: true, live: false, recording: false, secureInput: true))
        precondition(WindowSwitcher.wrappedIndex(-1, count: 3) == 2)
        precondition(WindowSwitcher.wrappedIndex(3, count: 3) == 0)
        precondition(WindowSwitcher.wrappedIndex(3, count: 0) == 0)
        func window(_ id: String, pid: pid_t, title: String, minimized: Bool = false) -> SwitcherWindow {
            SwitcherWindow(id: id, pid: pid, bundleID: "test", appName: "App \(pid)", title: title, icon: NSImage(size: NSSize(width: 1, height: 1)), element: nil, windowID: nil, minimized: minimized, fullscreen: false, frame: nil, order: 0)
        }
        let rows = [window("a", pid: 1, title: "First"), window("b", pid: 1, title: "Second"), window("c", pid: 2, title: "Third", minimized: true)]
        var filters = SwitcherPreferences()
        precondition(WindowSwitcher.displayRows(rows, scope: .currentApp, scopePID: 1, preferences: filters, query: "").map(\.id) == ["a", "b"])
        filters.layout = .icons
        precondition(WindowSwitcher.displayRows(rows, scope: .apps, scopePID: nil, preferences: filters, query: "").map(\.id) == ["a", "c"])
        precondition(WindowSwitcher.displayRows(rows, scope: .allWindows, scopePID: nil, preferences: filters, query: "").count == 3)
        precondition(WindowSwitcher.displayRows(rows, scope: .apps, scopePID: nil, preferences: filters, query: "Second").first?.id == "b")
        filters.minimized = .last
        precondition(WindowSwitcher.displayRows(Array(rows.reversed()), scope: .allWindows, scopePID: nil, preferences: filters, query: "").last?.id == "c")

        // Preserve earlier settings, reject stale module IDs and deduplicate order.
        let legacy = Data(#"{"disabledModules":["focus","today"],"displayName":"Ada","language":"tr"}"#.utf8)
        var settings = try decoder.decode(AppSettings.self, from: legacy)
        precondition(settings.displayName == "Ada" && settings.isModuleEnabled(.today))
        precondition(!settings.enabledModules.contains(.focus))
        settings.moduleOrder = ["money", "obsolete", "money", "today", "usage"]
        settings.compactPanel = true
        precondition(settings.orderedModules.prefix(3) == [.money, .today, .usage])
        precondition(Set(settings.orderedModules).count == ModuleKind.dashboardCases.count)
        settings.switcher.enabled = true
        settings.switcher.layout = .previews
        settings.switcher.shortcut = .optionTab
        settings.switcher.showMinimized = false
        settings.displayControlsEnabled = true
        let restored = try decoder.decode(AppSettings.self, from: JSONEncoder().encode(settings))
        precondition(restored == settings && restored.compactPanel)
        precondition(restored.enabledModules.first == .money)
        precondition(restored.switcher.enabled && restored.switcher.layout == .previews && restored.switcher.shortcut == .optionTab)
        precondition(!restored.switcher.showMinimized && restored.displayControlsEnabled)
        precondition(Set(SwitcherShortcut.allCases.map(\.id)).count == SwitcherShortcut.allCases.count)

        // Invalid/extreme values cannot black out a display or overflow the panel.
        precondition(DisplayController.clampedLevel(-10, hardware: true) == 0.05)
        precondition(DisplayController.clampedLevel(-10, hardware: false) == 0.2)
        precondition(DisplayController.clampedLevel(10, hardware: true) == 1)
        precondition(DisplayController.clampedLevel(.nan, hardware: false) == 1)

        // Homebrew dependencies and upgrades are identified from metadata, not
        // guessed from package names or the presence of an Upgrade button.
        let metadata: [[String: Any]] = [
            ["name": "library", "installed": [["installed_on_request": false]], "outdated": true, "dependencies": ["dep"], "desc": "Library"],
            ["name": "tool", "installed": [["installed_on_request": true]], "outdated": false]
        ]
        let packages = HomebrewService.detailedPackages(metadata, cask: false, fallback: [BrewPackage(name: "library", version: "1.2", cask: false)])
        precondition(packages.count == 2 && packages[0].isDependency && packages[0].outdated)
        precondition(packages[0].version == "1.2" && packages[0].dependencies == ["dep"])
        precondition(!packages[1].isDependency && !packages[1].outdated)
        var options = UpdateOptions()
        options.includeBrew = false; options.intervalDays = 7
        let restoredOptions = try decoder.decode(UpdateOptions.self, from: JSONEncoder().encode(options))
        precondition(restoredOptions == options)

        // Check the same appcast with opposite language preferences without touching user settings.
        let domain = "dev.sungur.hal.tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName: domain)!
        defer { prefs.removePersistentDomain(forName: domain) }
        prefs.set(["de"], forKey: "AppleLanguages")
        let delegate = UpdateFeed()
        let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: delegate, userDriverDelegate: nil)
        for choice in [LanguageChoice.en, .tr, .en] {
            Language.syncBundleLanguage(choice, defaults: prefs, domain: domain)
            precondition(prefs.stringArray(forKey: "AppleLanguages") == [choice.rawValue])
            Language.apply(choice)
            let feed = controller.updater.feedURL
            precondition(feed?.absoluteString == "https://raw.githubusercontent.com/tahsingibi/hal/main/appcast-\(choice.rawValue).xml")
        }
        Language.syncBundleLanguage(.system, defaults: prefs, domain: domain)
        precondition(prefs.stringArray(forKey: "AppleLanguages") == ["de"])
        print("PASS: per-language update feeds and native language restoration")

        // Both languages must come from packaged native catalogs, including
        // English keys with distinct Turkish meanings in different contexts.
        for language in [LanguageChoice.tr, .en] {
            Language.apply(language)
            let path = Bundle.main.path(forResource: language.rawValue, ofType: "lproj")!
            let bundle = Bundle(path: path)!
            precondition(bundle.localizedString(forKey: "Features", value: nil, table: nil) == (language == .tr ? "Katalog testi" : "Features"))
            precondition(L("İbadet", "Prayer") == (language == .tr ? "İbadet" : "Prayer"))
            precondition(L("Namaz", "Prayer") == (language == .tr ? "Namaz" : "Prayer"))
            precondition(LInDays(3) == (language == .tr ? "3 gün sonra" : "in 3 days"))
            precondition(Language.locale.identifier == (language == .tr ? "tr_TR" : "en_US"))
            let native = bundle.localizedString(forKey: "NSAudioCaptureUsageDescription", value: nil, table: "InfoPlist")
            precondition(native != "NSAudioCaptureUsageDescription")
        }
        // A deliberately distinct translation in the test bundle proves L reads
        // the resource rather than simply returning the inline Turkish fallback.
        Language.apply(.tr)
        precondition(L("Özellikler", "Features") == "Katalog testi")
        Language.apply(.en)
        precondition(L("Özellikler", "Features") == "Features")
        Language.apply(.tr)
        precondition(L("Özellikler", "Features") == "Katalog testi")
        precondition(L("Katalogda yok", "Uncatalogued text") == "Katalogda yok")
        print("PASS: quota cycling, shortcut migration/matching/release, switcher scopes/grouping/search/order, settings persistence, brightness bounds and localization")
    }
}
