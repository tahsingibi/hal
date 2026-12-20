import AppKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Pencere

@MainActor
final class MarkdownFile: ObservableObject {
    @Published var text: String
    @Published var url: URL?
    @Published var editing: Bool
    @Published private var savedText: String
    private var hasBOM = false
    var isLauncher: Bool { url == nil && text.isEmpty && !editing }
    weak var window: MarkdownWindow?
    @Published private(set) var zoom = 100
    static let zoomRange = 50...300

    func setZoom(_ percent: Int) {
        zoom = min(Self.zoomRange.upperBound, max(Self.zoomRange.lowerBound, percent))
    }

    var dirty: Bool { text != savedText }

    var title: String {
        "Hâl · " + (url?.lastPathComponent ?? L("Adsız", "Untitled"))
    }

    init() {
        text = ""
        savedText = ""
        editing = false
    }

    func refreshChrome() {
        window?.title = title
        window?.isDocumentEdited = dirty
        window?.representedURL = url
    }

    func load(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        guard let raw = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadInapplicableStringEncoding)
        }
        hasBOM = data.starts(with: [0xEF, 0xBB, 0xBF])
        text = raw
        savedText = raw
        self.url = url.standardizedFileURL
        editing = false
        refreshChrome()
    }

    var encodedText: String { hasBOM ? "\u{feff}" + text : text }

    var changedOnDisk: Bool {
        guard let url else { return false }
        let original = hasBOM ? "\u{feff}" + savedText : savedText
        return (try? Data(contentsOf: url, options: .mappedIfSafe)) != Data(original.utf8)
    }

    func markSaved(to url: URL) {
        self.url = url.standardizedFileURL
        savedText = text
        refreshChrome()
    }
}

@MainActor
final class MarkdownWindow: HalWorkspaceWindow {
    weak var file: MarkdownFile?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])
        guard event.type == .keyDown, let file, !file.isLauncher,
              flags == .command || flags == [.command, .shift] else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.characters {
        case "+", "=": file.setZoom(file.zoom + 10)
        case "-", "−": file.setZoom(file.zoom - 10)
        case "0": file.setZoom(100)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }
}

@MainActor
final class MarkdownWindows: NSObject, NSWindowDelegate {
    static let shared = MarkdownWindows()

    private var files: [ObjectIdentifier: MarkdownFile] = [:]
    private var byPath: [String: MarkdownWindow] = [:]

    func openNew() {
        if let file = files.values.first(where: { $0.isLauncher }),
           let window = file.window {
            window.present()
            return
        }
        present(MarkdownFile())
    }

    func newDocument() {
        let file = MarkdownFile()
        file.editing = true
        present(file)
    }

    func open(_ url: URL) {
        let url = url.standardizedFileURL
        guard MarkdownParser.isMarkdownFile(url), !url.hasDirectoryPath else { return }
        if let window = byPath[url.path] {
            window.present()
            return
        }
        let file = MarkdownFile()
        do {
            try file.load(url)
        } catch {
            showError(L("Dosya açılamadı", "Could not open the file"), url.lastPathComponent, error)
            return
        }
        present(file)
    }

    func chooseFile(replacing file: MarkdownFile) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = Self.readableTypes
        panel.allowsOtherFileTypes = false
        panel.prompt = L("Aç", "Open")
        guard panel.runModal() == .OK else { return }
        var urls = panel.urls
        if file.isLauncher, let first = urls.first {
            replace(file, with: first)
            urls.removeFirst()
        }
        urls.forEach(open)
    }

    func acceptDrop(_ url: URL, into file: MarkdownFile) {
        let url = url.standardizedFileURL
        guard MarkdownParser.isMarkdownFile(url), !url.hasDirectoryPath else { return }
        if file.isLauncher {
            replace(file, with: url)
        } else {
            open(url)
        }
    }

    @discardableResult
    func save(_ file: MarkdownFile) -> Bool {
        if let url = file.url {
            guard file.dirty else { return true }
            if file.changedOnDisk {
                let alert = NSAlert()
                alert.messageText = L("Dosya Hâl dışında değişti.", "The file changed outside Hâl.")
                alert.informativeText = url.lastPathComponent
                alert.addButton(withTitle: L("Farklı kaydet…", "Save As…"))
                alert.addButton(withTitle: L("Üzerine yaz", "Overwrite"))
                alert.addButton(withTitle: L("Vazgeç", "Cancel"))
                switch alert.runModal() {
                case .alertFirstButtonReturn: return saveAs(file)
                case .alertSecondButtonReturn: break
                default: return false
                }
            }
            return write(file, to: url)
        }
        return saveAs(file)
    }

    @discardableResult
    func saveAs(_ file: MarkdownFile) -> Bool {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = file.url?.lastPathComponent ?? L("Adsız.md", "Untitled.md")
        panel.prompt = L("Kaydet", "Save")
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        return write(file, to: url)
    }

    func confirmQuit() -> Bool {
        for file in Array(files.values) where file.dirty {
            guard let window = file.window else { continue }
            window.present()
            if !windowShouldClose(window) { return false }
        }
        return true
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let file = files[ObjectIdentifier(sender)], file.dirty else { return true }
        let alert = NSAlert()
        alert.messageText = L("Değişiklikler kaydedilsin mi?", "Save changes?")
        alert.informativeText = file.url?.lastPathComponent ?? L("Adsız", "Untitled")
        alert.addButton(withTitle: L("Kaydet", "Save"))
        alert.addButton(withTitle: L("Kaydetme", "Do not save"))
        alert.addButton(withTitle: L("Vazgeç", "Cancel"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: return save(file)
        case .alertSecondButtonReturn: return true
        default: return false
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        let key = ObjectIdentifier(window)
        if let file = files[key], let path = file.url?.path, byPath[path] === window {
            byPath[path] = nil
        }
        files[key] = nil
    }

    private func present(_ file: MarkdownFile) {
        let controller = NSHostingController(rootView: MarkdownEditorView(file: file))
        let window = MarkdownWindow(contentViewController: controller)
        window.file = file
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.setContentSize(NSSize(width: 860, height: 640))
        window.minSize = NSSize(width: 560, height: 420)
        window.title = file.title
        window.backgroundColor = .textBackgroundColor
        window.isReleasedWhenClosed = false
        window.delegate = self
        if !window.setFrameAutosaveName("HalMarkdown") { window.center() }
        file.window = window
        file.refreshChrome()
        let id = ObjectIdentifier(window)
        files[id] = file
        if let path = file.url?.path { byPath[path] = window }
        window.present()
    }

    private func replace(_ file: MarkdownFile, with url: URL) {
        guard MarkdownParser.isMarkdownFile(url) else { return }
        if let existing = byPath[url.standardizedFileURL.path] {
            existing.present()
            return
        }
        let previous = file.url?.path
        do {
            try file.load(url)
        } catch {
            showError(L("Dosya açılamadı", "Could not open the file"), url.lastPathComponent, error)
            return
        }
        if let previous, byPath[previous] === file.window { byPath[previous] = nil }
        if let window = file.window { byPath[url.standardizedFileURL.path] = window }
    }

    private func write(_ file: MarkdownFile, to url: URL) -> Bool {
        do {
            if let existing = byPath[url.standardizedFileURL.path], existing !== file.window {
                existing.present()
                let alert = NSAlert()
                alert.messageText = L("Bu dosya başka bir Hâl penceresinde açık.", "This file is open in another Hâl window.")
                alert.runModal()
                return false
            }
            try Data(file.encodedText.utf8).write(to: url, options: .atomic)
        } catch {
            showError(L("Dosya kaydedilemedi", "Could not save the file"), url.lastPathComponent, error)
            return false
        }
        let previous = file.url?.path
        file.markSaved(to: url)
        if let previous, previous != file.url?.path, byPath[previous] === file.window {
            byPath[previous] = nil
        }
        if let path = file.url?.path, let window = file.window { byPath[path] = window }
        return true
    }

    private func showError(_ title: String, _ name: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = name + "\n" + error.localizedDescription
        alert.runModal()
    }

    private static var readableTypes: [UTType] {
        var types: [UTType] = []
        for ext in ["md", "markdown", "mdown", "mkd", "mkdn"] {
            if let type = UTType(filenameExtension: ext) { types.append(type) }
        }
        if let type = UTType("net.daringfireball.markdown") { types.append(type) }
        return types
    }
}

// Finder stores a default per content type. Never register Hâl for generic text.
private struct MarkdownDefaultButton: View {
    var showStatus = true
    @State private var isDefault = false
    @State private var pending = false
    @State private var failure: String?

    private var type: UTType {
        if let current = UTType(filenameExtension: "md"), !current.isDynamic,
           current.preferredFilenameExtension?.lowercased() == "md" { return current }
        return UTType(importedAs: "net.daringfireball.markdown", conformingTo: .plainText)
    }

    var body: some View {
        Group {
            if isDefault {
                if showStatus {
                    Label(L("Hâl varsayılan", "Hâl is the default"), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            } else {
                Button(L(".md için varsayılan yap", "Set as default for .md")) {
                    pending = true
                    Task { @MainActor in
                        defer { pending = false }
                        do {
                            try await NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen: type)
                            refresh()
                        } catch {
                            if (error as NSError).code != NSUserCancelledError {
                                failure = error.localizedDescription
                            }
                        }
                    }
                }
                .disabled(pending)
            }
        }
        .onAppear { refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
        .alert(L("Varsayılan uygulama değiştirilemedi", "Could not change the default app"),
               isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button(L("Tamam", "OK")) { failure = nil }
        } message: { Text(failure ?? "") }
    }

    private func refresh() {
        let app = NSWorkspace.shared.urlForApplication(toOpen: type)
        guard let app, let identifier = Bundle.main.bundleIdentifier else { isDefault = false; return }
        isDefault = Bundle(url: app)?.bundleIdentifier == identifier
    }
}

struct MarkdownSettingsPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SettingsCard {
                SettingsRow(symbol: "doc.richtext", title: "Markdown",
                            caption: L("Dosyalar okuma modunda açılır. Düzenle ile Markdown metnini değiştirebilirsin.",
                                       "Files open in reading mode. Choose Edit to change the Markdown source.")) {
                    Button(L("Aç", "Open")) { MarkdownWindows.shared.openNew() }
                }
                Divider()
                SettingsRow(symbol: "doc.badge.gearshape", title: L("Finder’da çift tıklama", "Double-click in Finder"),
                            caption: L("Tüm .md dosyalarını Hâl’de aç. macOS onay isteyebilir.",
                                       "Open all .md files in Hâl. macOS may ask for confirmation.")) {
                    MarkdownDefaultButton()
                }
            }
            SettingsCard(title: L("Kısayollar", "Shortcuts"), symbol: "keyboard") {
                Text(L("Araçlar › Markdown’ı aç veya Finder’da Birlikte Aç › Hâl’i seç.",
                       "Choose Tools › Markdown or use Open With › Hâl in Finder."))
                Text(L("⌘O Aç   ·   ⌘N Yeni   ·   ⌘E Görüntüle / Düzenle   ·   ⌘S Kaydet",
                       "⌘O Open   ·   ⌘N New   ·   ⌘E View / Edit   ·   ⌘S Save"))
                    .font(.callout).foregroundStyle(.secondary)
                Text(L("⌘+ Yakınlaştır   ·   ⌘− Uzaklaştır   ·   ⌘0 Gerçek boyut",
                       "⌘+ Zoom in   ·   ⌘− Zoom out   ·   ⌘0 Actual size"))
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Düzenleyici

private struct MarkdownScale: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

private extension EnvironmentValues {
    var markdownScale: CGFloat {
        get { self[MarkdownScale.self] }
        set { self[MarkdownScale.self] = newValue }
    }
}

private struct MarkdownEditorView: View {
    @ObservedObject var file: MarkdownFile
    @State private var blocks: [MarkdownBlock]?
    @State private var targeted = false
    @FocusState private var editorFocused: Bool
    @GestureState private var pinch: CGFloat = 1
    private var percent: Int {
        min(MarkdownFile.zoomRange.upperBound, max(MarkdownFile.zoomRange.lowerBound, Int((CGFloat(file.zoom) * pinch).rounded())))
    }
    private var scale: CGFloat { CGFloat(percent) / 100 }

    var body: some View {
        VStack(spacing: 0) {
            bar
            Divider()
            document
                .environment(\.markdownScale, scale)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .simultaneousGesture(MagnifyGesture()
                    .updating($pinch) { value, state, _ in state = value.magnification }
                    .onEnded { value in
                        if !file.isLauncher {
                            file.setZoom(Int((CGFloat(file.zoom) * value.magnification).rounded()))
                        }
                    })
        }
        .background(Color(nsColor: .textBackgroundColor))
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .padding(8)
                    .allowsHitTesting(false)
            }
        }
        .onChange(of: file.dirty) { _, dirty in file.window?.isDocumentEdited = dirty }
        .onChange(of: file.editing, initial: true) { _, editing in editorFocused = editing }
        .task(id: file.editing ? nil : file.text) {
            guard !file.editing, !file.text.isEmpty else { blocks = nil; return }
            blocks = nil
            let source = file.text
            let worker = Task.detached(priority: .userInitiated) { MarkdownParser.parse(source) }
            let result = await withTaskCancellationHandler {
                await worker.value
            } onCancel: { worker.cancel() }
            if !Task.isCancelled { blocks = result }
        }
        .onDrop(of: [.fileURL], isTargeted: $targeted) { providers in
            for provider in providers {
                provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                    guard let data, let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                    Task { @MainActor in MarkdownWindows.shared.acceptDrop(url, into: file) }
                }
            }
            return true
        }
        .background(keys)
    }

    private var document: some View {
        Group {
            if file.editing {
                TextEditor(text: $file.text)
                    .font(.system(size: 13 * scale, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .focused($editorFocused)
                    .padding(16)
            } else if file.isLauncher {
                empty
            } else if file.text.isEmpty || blocks?.isEmpty == true {
                VStack(spacing: 12) {
                    Text(L("Bu belge boş", "This document is empty")).font(.headline)
                    Button(L("Düzenle", "Edit")) { file.editing = true }
                }
            } else if let blocks {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(blocks.indices, id: \.self) { index in
                                MarkdownBlockView(block: blocks[index], base: file.url)
                            }
                        }
                        .textSelection(.enabled)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 28)
                        .frame(maxWidth: 760 * max(1, scale), alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                    .environment(\.openURL, OpenURLAction { url in
                        if url.scheme == "hal-heading" {
                            guard let fragment = url.fragment(percentEncoded: false),
                                  let index = MarkdownParser.headingIndex(fragment, in: blocks) else { return .discarded }
                            proxy.scrollTo(index, anchor: .top)
                            return .handled
                        }
                        guard url.isFileURL else { return .systemAction }
                        guard MarkdownParser.isMarkdownFile(url) else { return .discarded }
                        MarkdownWindows.shared.open(url)
                        return .handled
                    })
                }
            } else {
                ProgressView()
            }
        }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Image(systemName: "doc.richtext")
                .font(.system(size: 38)).foregroundStyle(Color.accentColor)
            Text("Markdown").font(.title.weight(.semibold))
            Text(L("Okumak için bir .md dosyasını buraya bırak.", "Drop a .md file here to read it."))
                .foregroundStyle(.secondary)
            HStack {
                Button(L("Dosya aç…", "Open file…")) { MarkdownWindows.shared.chooseFile(replacing: file) }
                    .buttonStyle(.borderedProminent)
                Button(L("Yeni belge", "New document")) { file.editing = true }
            }
            .controlSize(.large)
            .padding(.vertical, 6)
            MarkdownDefaultButton().buttonStyle(.link)
        }
    }

    private var bar: some View {
        HStack(spacing: 8) {
            Button { MarkdownWindows.shared.chooseFile(replacing: file) } label: {
                Image(systemName: "folder")
            }
            .keyboardShortcut("o")
            .accessibilityLabel(L("Aç", "Open"))
            .help(L("Aç", "Open") + " (⌘O)")
            Button { MarkdownWindows.shared.save(file) } label: {
                Image(systemName: "square.and.arrow.down")
            }
            .keyboardShortcut("s")
            .accessibilityLabel(L("Kaydet", "Save"))
            .disabled(!file.dirty && (file.url != nil || !file.editing))
            .help(L("Kaydet", "Save"))
            Button { MarkdownWindows.shared.saveAs(file) } label: {
                Image(systemName: "square.and.arrow.down.on.square")
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .accessibilityLabel(L("Farklı kaydet…", "Save As…"))
            .disabled(file.isLauncher)
            .help(L("Farklı kaydet…", "Save As…"))
            ViewThatFits(in: .horizontal) {
                Text(file.url?.path ?? (file.dirty ? L("Kaydedilmemiş", "Not saved") : ""))
                Text(file.url?.lastPathComponent ?? "")
                Color.clear.frame(width: 0, height: 1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .help(file.url?.path ?? "")
            Spacer(minLength: 8)
            if file.url != nil && !file.editing {
                MarkdownDefaultButton(showStatus: false)
                    .font(.callout)
                    .buttonStyle(.link)
                    .fixedSize()
            }
            if !file.isLauncher {
                HStack(spacing: 4) {
                    Button { file.setZoom(file.zoom - 10) } label: {
                        Image(systemName: "minus").frame(width: 20, height: 22)
                    }
                    .disabled(file.zoom == MarkdownFile.zoomRange.lowerBound)
                    .help(L("Uzaklaştır", "Zoom out") + " (⌘−)")
                    .accessibilityLabel(L("Uzaklaştır", "Zoom out"))
                    Button { file.setZoom(100) } label: {
                        Text("\(percent)%").monospacedDigit().frame(width: 46)
                    }
                    .help(L("Gerçek boyut", "Actual size") + " (⌘0)")
                    Button { file.setZoom(file.zoom + 10) } label: {
                        Image(systemName: "plus").frame(width: 20, height: 22)
                    }
                    .disabled(file.zoom == MarkdownFile.zoomRange.upperBound)
                    .help(L("Yakınlaştır", "Zoom in") + " (⌘+)")
                    .accessibilityLabel(L("Yakınlaştır", "Zoom in"))
                }
                .fixedSize()
            }
            Picker(L("Görünüm", "View"), selection: $file.editing) {
                Text(L("Görüntüle", "View")).tag(false)
                Text(L("Düzenle", "Edit")).tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 168)
            .labelsHidden()
            .help(L("Görüntüle / Düzenle", "View / Edit") + " (⌘E)")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var keys: some View {
        Group {
            Button("") { MarkdownWindows.shared.newDocument() }
                .keyboardShortcut("n")
            Button("") { file.editing.toggle() }
                .keyboardShortcut("e")
        }
        .labelsHidden()
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

}

// MARK: - Görüntü

private struct MarkdownBlocksView: View {
    let blocks: [MarkdownBlock]
    let base: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block, base: base)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct MarkdownBlockView: View {
    @Environment(\.markdownScale) private var scale
    let block: MarkdownBlock
    let base: URL?

    var body: some View {
        switch block {
        case .heading(let level, let inlines):
            VStack(alignment: .leading, spacing: 6) {
                MarkdownInlines(inlines: inlines, base: base, font: headingFont(level))
                    .accessibilityAddTraits(.isHeader)
                if level <= 2 {
                    Rectangle()
                        .fill(Color.primary.opacity(level == 1 ? 0.16 : 0.1))
                        .frame(height: 1)
                }
            }
            .padding(.top, level == 1 ? 2 : 10)
        case .paragraph(let inlines):
            MarkdownInlines(inlines: inlines, base: base, font: .system(size: 14 * scale))
        case .code(let language, let text):
            MarkdownCodeBlock(language: language, text: text)
        case .quote(let blocks):
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.accentColor.opacity(0.7))
                    .frame(width: 3)
                MarkdownBlocksView(blocks: blocks, base: base)
            }
            .padding(.leading, 2)
            .foregroundStyle(.secondary)
        case .list(let ordered, let start, let items):
            MarkdownListView(ordered: ordered, start: start, items: items, base: base)
        case .rule:
            Divider().padding(.vertical, 4)
        case .table(let table):
            MarkdownTableView(table: table, base: base)
        }
    }

    private func headingFont(_ level: Int) -> Font {
        switch level {
        case 1: return .system(size: 28 * scale, weight: .semibold)
        case 2: return .system(size: 22 * scale, weight: .semibold)
        case 3: return .system(size: 18 * scale, weight: .semibold)
        case 4: return .system(size: 16 * scale, weight: .semibold)
        case 5: return .system(size: 14 * scale, weight: .semibold)
        default: return .system(size: 13 * scale, weight: .medium)
        }
    }
}

private struct MarkdownListView: View {
    @Environment(\.markdownScale) private var scale
    let ordered: Bool
    let start: Int
    let items: [MarkdownItem]
    let base: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    marker(index, item)
                        .frame(minWidth: 22 * scale, alignment: .trailing)
                    MarkdownBlocksView(blocks: item.blocks, base: base)
                }
            }
        }
    }

    @ViewBuilder
    private func marker(_ index: Int, _ item: MarkdownItem) -> some View {
        if let checked = item.checked {
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .font(.system(size: 13 * scale))
                .foregroundStyle(checked ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
        } else if ordered {
            Text("\(start + index).")
                .font(.system(size: 14 * scale, weight: .medium))
                .foregroundStyle(.secondary)
                .monospacedDigit()
        } else {
            Text("•")
                .font(.system(size: 16 * scale, weight: .bold))
                .foregroundStyle(.secondary)
        }
    }
}

private struct MarkdownCodeBlock: View {
    @Environment(\.markdownScale) private var scale
    let language: String?
    let text: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if let language, !language.isEmpty {
                    Text(language)
                        .font(.system(size: 11 * scale, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copied = true
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11 * scale, weight: .medium))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .accessibilityLabel(L("Kopyala", "Copy"))
                .help(L("Kopyala", "Copy"))
                .task(id: copied) {
                    guard copied else { return }
                    try? await Task.sleep(for: .seconds(1.5))
                    copied = false
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)
            ScrollView(.horizontal) {
                Text(text)
                    .font(.system(size: 12.5 * scale, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                    .padding(.top, 4)
            }
        }
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
    }
}

private struct MarkdownTableView: View {
    @Environment(\.markdownScale) private var scale
    let table: MarkdownTable
    let base: URL?

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(Array(table.header.enumerated()), id: \.offset) { index, cell in
                        cellView(cell, index: index, header: true)
                    }
                }
                .background(Color.primary.opacity(0.05))
                ForEach(Array(table.rows.enumerated()), id: \.offset) { row, cells in
                    GridRow {
                        ForEach(Array(cells.enumerated()), id: \.offset) { index, cell in
                            cellView(cell, index: index, header: false)
                        }
                    }
                    .background(row.isMultiple(of: 2) ? Color.clear : Color.primary.opacity(0.03))
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.1)))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func cellView(_ cell: [MarkdownInline], index: Int, header: Bool) -> some View {
        let align = index < table.alignments.count ? table.alignments[index] : .left
        return MarkdownInlines(inlines: cell, base: base, font: .system(size: 13 * scale, weight: header ? .semibold : .regular))
            .frame(minWidth: 88 * scale, maxWidth: .infinity, alignment: align.guide)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .multilineTextAlignment(align.text)
    }
}

private extension MarkdownAlign {
    var guide: Alignment {
        switch self {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }

    var text: TextAlignment {
        switch self {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }
}

private struct MarkdownImageView: View {
    @Environment(\.markdownScale) private var scale
    let alt: String
    let destination: String
    let base: URL?
    @State private var requested: URL?

    var body: some View {
        let url = MarkdownParser.resolve(destination, base: base)
        VStack(alignment: .leading, spacing: 4) {
            if let url, url.isFileURL, let image = NSImage(contentsOf: url) {
                Image(nsImage: image)
                    .resizable()
                    .accessibilityLabel(alt)
                    .scaledToFit()
                    .frame(maxWidth: 680 * scale, maxHeight: 420 * scale)
            } else if let url, url.scheme == "http" || url.scheme == "https" {
                if requested != url {
                    Button { requested = url } label: {
                        Label(L("Görseli yükle", "Load image") + " · " + (url.host ?? alt), systemImage: "photo")
                    }
                    .help(alt)
                } else {
                    AsyncImage(url: url) { phase in
                        switch phase {
                        case .success(let image):
                            image.resizable().scaledToFit().frame(maxWidth: 680 * scale, maxHeight: 420 * scale)
                        case .failure:
                            placeholder
                        default:
                            ProgressView()
                        }
                    }
                }
            } else {
                placeholder
            }
        }
    }

    private var placeholder: some View {
        Text(alt.isEmpty ? destination : alt)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6))
    }
}

private enum InlinePart {
    case text([MarkdownInline])
    case image(String, String)
}

private struct MarkdownInlines: View {
    @Environment(\.markdownScale) private var scale
    let inlines: [MarkdownInline]
    let base: URL?
    var font: Font

    var body: some View {
        let parts = Self.parts(inlines)
        if parts.isEmpty {
            EmptyView()
        } else if parts.count == 1, case .text(let items) = parts[0] {
            Text(MarkdownText(scale: scale).attributed(items, base: base))
                .font(font)
                .lineSpacing(3 * scale)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                    switch part {
                    case .text(let items) where !items.isEmpty:
                        Text(MarkdownText(scale: scale).attributed(items, base: base))
                            .font(font)
                            .lineSpacing(3 * scale)
                            .fixedSize(horizontal: false, vertical: true)
                    case .image(let alt, let destination):
                        MarkdownImageView(alt: alt, destination: destination, base: base)
                    default:
                        EmptyView()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private static func parts(_ inlines: [MarkdownInline]) -> [InlinePart] {
        var result: [InlinePart] = []
        var buffer: [MarkdownInline] = []
        func flush() {
            if !buffer.isEmpty {
                result.append(.text(buffer))
                buffer = []
            }
        }
        for inline in inlines {
            if case .image(let alt, let destination) = inline {
                flush()
                result.append(.image(alt, destination))
            } else {
                buffer.append(inline)
            }
        }
        flush()
        return result
    }
}

private struct MarkdownText {
    let scale: CGFloat
    func attributed(_ inlines: [MarkdownInline], base: URL?) -> AttributedString {
        var result = AttributedString()
        for inline in inlines {
            result += piece(inline, base: base)
        }
        return result
    }

    private func piece(_ inline: MarkdownInline, base: URL?) -> AttributedString {
        switch inline {
        case .text(let text):
            return AttributedString(text)
        case .code(let text):
            var value = AttributedString(text)
            value.font = .system(size: 12 * scale, design: .monospaced)
            value.inlinePresentationIntent = .code
            return value
        case .strong(let inner):
            var value = attributed(inner, base: base)
            merge(&value, .stronglyEmphasized)
            return value
        case .emphasis(let inner):
            var value = attributed(inner, base: base)
            merge(&value, .emphasized)
            return value
        case .strike(let inner):
            var value = attributed(inner, base: base)
            merge(&value, .strikethrough)
            return value
        case .link(let label, let destination):
            var value = attributed(label, base: base)
            if let url = MarkdownParser.resolve(destination, base: base) {
                value.link = url
            }
            return value
        case .hardBreak:
            return AttributedString("\n")
        case .image(let alt, _):
            return AttributedString(alt)
        }
    }

    private func merge(_ value: inout AttributedString, _ intent: InlinePresentationIntent) {
        for run in value.runs {
            var current = run.inlinePresentationIntent ?? []
            current.formUnion(intent)
            value[run.range].inlinePresentationIntent = current
        }
    }
}
