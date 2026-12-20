import Foundation

indirect enum MarkdownBlock: Equatable {
    case heading(level: Int, inlines: [MarkdownInline])
    case paragraph([MarkdownInline])
    case code(language: String?, text: String)
    case quote([MarkdownBlock])
    case list(ordered: Bool, start: Int, items: [MarkdownItem])
    case rule
    case table(MarkdownTable)
}

struct MarkdownItem: Equatable {
    var checked: Bool?
    var blocks: [MarkdownBlock]
}

struct MarkdownTable: Equatable {
    var alignments: [MarkdownAlign]
    var header: [[MarkdownInline]]
    var rows: [[[MarkdownInline]]]
}

enum MarkdownAlign: Equatable {
    case left, center, right
}

enum MarkdownInline: Equatable {
    case text(String)
    case code(String)
    case strong([MarkdownInline])
    case emphasis([MarkdownInline])
    case strike([MarkdownInline])
    case link(label: [MarkdownInline], destination: String)
    case image(alt: String, destination: String)
    case hardBreak
}

enum MarkdownParser {
    static func parse(_ source: String) -> [MarkdownBlock] {
        // Foundation handles Markdown syntax, escaping and reference definitions.
        // Group runs by their enclosing presentation intents, outermost first.
        let root = Node()
        guard let parsed = try? AttributedString(markdown: source) else {
            return [.paragraph([.text(source)])]
        }
        for run in parsed.runs {
            if Task.isCancelled { return [] }
            var node = root
            if let intent = run.presentationIntent {
                for component in intent.components.reversed() {
                    node = node.child(component)
                }
            } else {
                node = Node()
                root.children.append(node)
            }
            let raw = String(parsed.characters[run.range])
            let flags = run.inlinePresentationIntent ?? []
            var item: MarkdownInline
            if let image = run.imageURL {
                item = .image(alt: raw, destination: image.relativeString)
            } else if flags.contains(.lineBreak) {
                item = .hardBreak
            } else if flags.contains(.softBreak) {
                item = .text(" ")
            } else if flags.contains(.code) {
                item = .code(raw)
            } else {
                item = .text(raw)
            }
            if flags.contains(.emphasized) { item = .emphasis([item]) }
            if flags.contains(.stronglyEmphasized) { item = .strong([item]) }
            if flags.contains(.strikethrough) { item = .strike([item]) }
            if let link = run.link { item = .link(label: [item], destination: link.relativeString) }
            node.inlines.append(item)
        }
        return root.children.map { $0.block() }
    }

    static func resolve(_ raw: String, base: URL?) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("#") { return URL(string: "hal-heading:" + trimmed) }
        if let url = URL(string: trimmed), let scheme = url.scheme, !scheme.isEmpty,
           trimmed.lowercased().hasPrefix(scheme.lowercased() + ":") {
            return ["http", "https", "mailto", "file"].contains(scheme.lowercased()) ? url : nil
        }
        if trimmed.hasPrefix("/") { return URL(fileURLWithPath: trimmed) }
        guard let base else { return nil }
        let decoded = trimmed.removingPercentEncoding ?? trimmed
        return URL(fileURLWithPath: decoded, relativeTo: base.deletingLastPathComponent()).standardizedFileURL
    }

    static func headingIndex(_ fragment: String, in blocks: [MarkdownBlock]) -> Int? {
        var seen: [String: Int] = [:]
        for (index, block) in blocks.enumerated() {
            guard case .heading(_, let title) = block else { continue }
            let slug = title.map(\.plain).joined().lowercased()
                .filter { $0.isLetter || $0.isNumber || "-_ ".contains($0) }
                .replacingOccurrences(of: " ", with: "-")
            let count = seen[slug, default: 0]
            seen[slug] = count + 1
            if fragment.lowercased() == (count == 0 ? slug : slug + "-\(count)") { return index }
        }
        return nil
    }

    static func isMarkdownFile(_ url: URL) -> Bool {
        url.isFileURL && ["md", "markdown", "mdown", "mkd", "mkdn"].contains(url.pathExtension.lowercased())
    }
}

private final class Node {
    let component: PresentationIntent.IntentType?
    var children: [Node] = []
    var inlines: [MarkdownInline] = []

    init(_ component: PresentationIntent.IntentType? = nil) {
        self.component = component
    }

    func child(_ intent: PresentationIntent.IntentType) -> Node {
        if let last = children.last, last.component?.identity == intent.identity { return last }
        let next = Node(intent)
        children.append(next)
        return next
    }

    func block() -> MarkdownBlock {
        switch component?.kind {
        case .header(let level): return .heading(level: level, inlines: inlines)
        case .thematicBreak: return .rule
        case .blockQuote: return .quote(children.map { $0.block() })
        case .codeBlock(let language):
            var code = inlines.map(\.plain).joined()
            if code.last == "\n" { code.removeLast() }
            return .code(language: language, text: code)
        case .orderedList, .unorderedList:
            var start = 1
            if case .listItem(let number) = children.first?.component?.kind { start = number }
            return .list(ordered: component?.kind == .orderedList, start: start, items: children.map { $0.item() })
        case .table(let columns):
            let alignments: [MarkdownAlign] = columns.map {
                switch $0.alignment {
                case .center: return .center
                case .right: return .right
                default: return .left
                }
            }
            // Empty cells have no run. Use the column index to preserve gaps.
            var table = MarkdownTable(alignments: alignments, header: [], rows: [])
            for row in children {
                var cells = Array(repeating: [MarkdownInline](), count: columns.count)
                for cell in row.children {
                    if case .tableCell(let index) = cell.component?.kind, cells.indices.contains(index) {
                        cells[index] = cell.inlines
                    }
                }
                if case .tableHeaderRow = row.component?.kind { table.header = cells }
                else { table.rows.append(cells) }
            }
            return .table(table)
        default: return .paragraph(inlines)
        }
    }

    private func item() -> MarkdownItem {
        var checked: Bool?
        if let first = children.first, case .paragraph = first.component?.kind,
           case .text(let text) = first.inlines.first,
           ["[ ]", "[x]", "[X]"].contains(String(text.prefix(3))),
           text.count == 3 || text.dropFirst(3).first?.isWhitespace == true {
            checked = !text.hasPrefix("[ ]")
            first.inlines[0] = .text(String(text.dropFirst(4)))
        }
        return MarkdownItem(checked: checked, blocks: children.map { $0.block() })
    }
}

extension MarkdownInline {
    var plain: String {
        switch self {
        case .text(let value), .code(let value), .image(let value, _): return value
        case .strong(let items), .emphasis(let items), .strike(let items), .link(let items, _):
            return items.map(\.plain).joined()
        case .hardBreak: return "\n"
        }
    }
}
