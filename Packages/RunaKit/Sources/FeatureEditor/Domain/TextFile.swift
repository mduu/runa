import Foundation

/// The text of a file and what is needed to write it back byte for byte.
public struct TextFile: Equatable, Sendable {
    enum LineEnding: Equatable, Sendable {
        case lf
        /// Every line ends with CRLF: the editor works with LF, saving restores CRLF.
        case crlf
        /// Different endings in one file: the editor gets the text as it is.
        case mixed
    }

    static let byteOrderMark: [UInt8] = [0xEF, 0xBB, 0xBF]

    /// The text as the editor shows it.
    public let text: String
    let hasByteOrderMark: Bool
    let lineEnding: LineEnding

    /// `nil` when the data is not valid UTF-8.
    public init?(_ data: Data) {
        hasByteOrderMark = data.starts(with: Self.byteOrderMark)
        let content = hasByteOrderMark ? data.dropFirst(3) : data
        guard let decoded = String(validating: content, as: UTF8.self) else { return nil }
        var (returns, newlines, pairs) = (0, 0, 0)
        var previous: UInt8 = 0
        for byte in content {
            if byte == 0x0D { returns += 1 }
            if byte == 0x0A {
                newlines += 1
                if previous == 0x0D { pairs += 1 }
            }
            previous = byte
        }
        if returns == 0 {
            lineEnding = .lf
            text = decoded
        } else if pairs == returns, pairs == newlines {
            lineEnding = .crlf
            text = decoded.replacingOccurrences(of: "\r\n", with: "\n")
        } else {
            lineEnding = .mixed
            text = decoded
        }
    }

    /// The bytes for an edited text.
    public func data(for text: String) -> Data {
        var data = Data(hasByteOrderMark ? Self.byteOrderMark : [])
        switch lineEnding {
        case .lf, .mixed: data.append(contentsOf: text.utf8)
        case .crlf:
            // Pasted text can bring a CRLF of its own.
            let plain = text.replacingOccurrences(of: "\r\n", with: "\n")
            data.append(contentsOf: plain.replacingOccurrences(of: "\n", with: "\r\n").utf8)
        }
        return data
    }
}
