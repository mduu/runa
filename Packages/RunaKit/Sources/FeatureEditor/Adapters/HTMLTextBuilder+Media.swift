import AppKit

/// Images and tables.
extension HTMLTextBuilder {
    // MARK: Images

    mutating func addPicture(_ children: [HTMLNode], _ style: HTMLStyle) {
        var fallback: [String: String]?
        var match: String?
        for case .element(let name, let attributes, _) in children {
            if name == "img" { fallback = attributes }
            guard name == "source", match == nil, let set = attributes["srcset"] else { continue }
            let media = attributes["media"]?.lowercased() ?? ""
            if media.contains(isDark ? "dark" : "light") {
                match = set.split(separator: ",").first?.split(whereSeparator: \.isWhitespace).first.map(String.init)
            }
        }
        guard var image = fallback else { return }
        if let match { image["src"] = match }
        addImage(image, style)
    }

    mutating func addImage(_ attributes: [String: String], _ style: HTMLStyle) {
        addSpace()
        let source = attributes["src"] ?? ""
        // Links to files on GitHub often end in `?raw=true`.
        let path = String(source.prefix { $0 != "?" && $0 != "#" }).replacingOccurrences(of: " ", with: "%20")
        if !path.isEmpty, let file = LocalImageProvider.url(for: path, in: document) {
            files[file] = HTMLRenderer.date(of: file)
            if let image = LocalImageProvider(document: document).image(for: .init(name: path)) {
                addAttachment(PictureCell(image, size: size(of: image, attributes)), style)
                return
            }
        }
        let name = attributes["alt"].flatMap { $0.isEmpty ? nil : $0 } ?? (path as NSString).lastPathComponent
        let label = NSAttributedString(
            string: name.isEmpty ? String(localized: "Image") : name,
            attributes: [.font: HTMLFont.scaled(font, by: 0.85), .foregroundColor: NSColor.secondaryLabelColor])
        addAttachment(LabelCell(label, maxWidth: width), style)
    }

    private func size(of image: NSImage, _ attributes: [String: String]) -> NSSize {
        func length(_ name: String, of whole: CGFloat?) -> CGFloat? {
            guard let text = attributes[name] ?? HTMLStyle.value(name, in: attributes["style"]),
                let match = text.trimmingCharacters(in: .whitespaces).prefixMatch(of: /(\d+(?:\.\d+)?)\s*(%|px)?$/),
                let number = Double(match.1), number > 0
            else { return nil }
            if match.2 == "%" { return whole.map { $0 * number / 100 } }
            return number
        }
        let natural = image.size
        let ratio = natural.height / max(1, natural.width)
        var size = natural
        switch (length("width", of: width), length("height", of: nil)) {
        case (let wide?, let high?): size = NSSize(width: wide, height: high)
        case (let wide?, nil): size = NSSize(width: wide, height: wide * ratio)
        case (nil, let high?): size = NSSize(width: high / max(0.001, ratio), height: high)
        case (nil, nil): break
        }
        let scale = min(1, width / max(1, size.width))
        return NSSize(width: size.width * scale, height: size.height * scale)
    }

    mutating func addAttachment(_ cell: NSTextAttachmentCell, _ style: HTMLStyle) {
        let attachment = NSTextAttachment()
        attachment.attachmentCell = cell
        let text = NSMutableAttributedString(attachment: attachment)
        var attributes = style.attributes
        attributes[.underlineStyle] = nil
        text.addAttributes(attributes, range: NSRange(location: 0, length: text.length))
        result.append(text)
    }

    // MARK: Tables

    mutating func addTable(_ children: [HTMLNode], _ outer: HTMLStyle) {
        // A table in a table has no room. Its cells show as lines.
        guard outer.cell == nil else { return add(children, outer) }
        endLine(outer)
        let rows = Self.rows(in: children)
        let table = NSTextTable()
        table.numberOfColumns = max(1, rows.map(\.count).max() ?? 1)
        table.layoutAlgorithm = .automaticLayoutAlgorithm
        table.collapsesBorders = true
        for (row, cells) in rows.enumerated() {
            for (column, cell) in cells.enumerated() {
                let block = NSTextTableBlock(
                    table: table, startingRow: row, rowSpan: 1, startingColumn: column,
                    columnSpan: max(1, min(Int(cell.attributes["colspan"] ?? "") ?? 1, table.numberOfColumns - column)))
                block.setWidth(1, type: .absoluteValueType, for: .border)
                block.setWidth(7, type: .absoluteValueType, for: .padding)
                block.setBorderColor(.separatorColor)
                var style = outer
                style.cell = block
                style.apply(cell.name, cell.attributes, isDark: isDark)
                let start = result.length
                add(cell.children, style)
                if result.length == start || !isAtLineStart { endLine(style, always: true) }
            }
        }
    }

    private struct Cell {
        let name: String
        let attributes: [String: String]
        let children: [HTMLNode]
    }

    private static func rows(in nodes: [HTMLNode]) -> [[Cell]] {
        nodes.flatMap { node -> [[Cell]] in
            guard case .element(let name, _, let children) = node else { return [] }
            guard name == "tr" else { return rows(in: children) }
            return [
                children.compactMap {
                    guard case .element(let name, let attributes, let children) = $0, name == "td" || name == "th"
                    else { return nil }
                    return Cell(name: name, attributes: attributes, children: children)
                }
            ]
        }
    }
}
