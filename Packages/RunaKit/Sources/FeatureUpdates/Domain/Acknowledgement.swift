import Foundation

/// Open-source software that Runa contains, with the notice that its licence asks for.
public struct Acknowledgement: Identifiable, Sendable {
    public let name: String
    public let purpose: String
    public let url: URL?
    public let license: String
    /// The licence text with whole paragraphs.
    public let notice: String

    public var id: String { name }

    public init(name: String, purpose: String, url: URL?, license: String, notice: String) {
        self.name = name
        self.purpose = purpose
        self.url = url
        self.license = license
        self.notice = Self.reflowed(notice)
    }

    /// Joins the lines of a paragraph, so that the text follows the window. Copyright lines and list items stay.
    static func reflowed(_ text: String) -> String {
        var result: [String] = []
        for raw in text.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let startsNew = line.hasPrefix("Copyright") || line.hasPrefix("* ") || line.hasPrefix("- ")
            if line.isEmpty {
                if result.last?.isEmpty == false { result.append("") }
            } else if let last = result.last, !last.isEmpty, !startsNew {
                result[result.count - 1] = last + " " + line
            } else {
                result.append(line)
            }
        }
        return result.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
