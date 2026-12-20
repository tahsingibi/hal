import Foundation

/// Produce Sparkle feeds for clients that know Hâl's language choice (build 9+).
/// Reuse enclosures and compatibility metadata, and translate from the in-app changelog.
@main
struct LocalizeAppcast {
    static func main() throws {
        let source = try String(contentsOfFile: "appcast.xml", encoding: .utf8)
        let check = CommandLine.arguments.contains("--check")
        let sparkle = "http://www.andymatuschak.org/xml-namespaces/sparkle"
        for language in [AppLanguage.tr, .en] {
            let english = language == .en
            let document = try XMLDocument(xmlString: source)
            let channel = try document.nodes(forXPath: "/rss/channel").first as! XMLElement
            channel.elements(forName: "language").first?.stringValue = language.rawValue
            if english { channel.elements(forName: "description").first?.stringValue = "Hâl updates" }
            for root in channel.elements(forName: "item") {
                guard let version = root.elements(forName: "title").first?.stringValue,
                      let buildText = root.elements(forLocalName: "version", uri: sparkle).first?.stringValue,
                      let build = Int(buildText) else { fatalError("Missing version") }
                guard build >= 9 else { root.detach(); continue }
                guard let release = Changelog.releases.first(where: { $0.version == version }),
                      let description = root.elements(forName: "description").first else { fatalError("Missing notes: " + version) }
                let notes = english ? release.notesEN : release.notesTR
                precondition(!notes.isEmpty)
                let list = notes.map { note in
                    let text = note.replacingOccurrences(of: "&", with: "&amp;")
                        .replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
                    return "          <li>\(text)</li>"
                }.joined(separator: "\n")
                description.stringValue = "<ul>\n\(list)\n        </ul>"
            }
            let output = document.xmlString(options: [.nodePrettyPrint, .nodeCompactEmptyElement]) + "\n"
            let path = "appcast-\(language.rawValue).xml"
            precondition(output.contains("<title>\(Changelog.releases[0].version)</title>"))
            if check {
                let existing = try String(contentsOfFile: path, encoding: .utf8)
                guard existing == output else { fatalError("Regenerate " + path) }
            } else {
                try output.write(toFile: path, atomically: true, encoding: .utf8)
            }
            print(path + " OK")
        }
    }
}
