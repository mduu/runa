import AppKit
import SwiftUI

/// Colour tokens (specs/ux.md §3.1): fjord and ember. Feature code never uses hard-coded colours.
public enum RunaColor {
    /// Key actions, active states, links in documents.
    public static let brandPrimary = Color(nsColor: RunaNSColor.brandPrimary)
    /// Hover backgrounds, empty states, banners.
    public static let brandTint = Color(nsColor: RunaNSColor.brandTint)
    /// The one thing that needs attention.
    public static let accentEmber = Color(nsColor: RunaNSColor.accentEmber)

    // MARK: Surfaces

    /// The document and the window.
    public static let surfacePrimary = Color(nsColor: RunaNSColor.surfacePrimary)
    /// Sidebar and inspector.
    public static let surfaceSidebar = dynamic(light: 0xF0F6F7, dark: 0x081B21)
    /// Cards, fields and panels on a surface.
    public static let surfaceElevated = dynamic(light: 0xFFFFFF, dark: 0x13323A)
    /// The frame of a card.
    public static let hairline = dynamic(light: 0xD5E3E5, dark: 0x234B54)

    public static let gitModified = dynamic(light: 0x8A5A00, dark: 0xE0B35A)
    public static let gitAdded = dynamic(light: 0x2F7A4B, dark: 0x7CC796)
    public static let gitDeleted = dynamic(light: 0xA8403A, dark: 0xE58B85)

    /// Icons of the outline. Not violet: that is the colour of AI content.
    public static let outlineDiagram = dynamic(light: 0x2F6FB0, dark: 0x7FB8F0)
    public static let outlineTable = dynamic(light: 0xA2456E, dark: 0xE58BB5)

    public static let diffAdded = dynamic(light: 0xE3F3E7, dark: 0x17301F)
    public static let diffRemoved = dynamic(light: 0xF9E6E4, dark: 0x3A1D1B)

    public static let userAccentStart = dynamic(light: 0x2BB673, dark: 0x5ED89A)
    public static let userAccentEnd = dynamic(light: 0x17A2B8, dark: 0x4CC9D9)

    /// The selected row of a list that is not a system list, as in ⌘K. The same in light and dark.
    public static let selectionFill = Color(nsColor: NSColor(hex: SelectionPalette.fill))
    public static let selectionText = Color(nsColor: NSColor(hex: SelectionPalette.text))
    public static let selectionDetail = Color(nsColor: NSColor(hex: SelectionPalette.detail))

    public static let terminalBackground = dynamic(
        light: TerminalPalette.backgrounds[0], dark: TerminalPalette.backgrounds[1])
    public static let terminalForeground = dynamic(light: 0xE2F1F2, dark: 0xD5E6E8)
    public static let terminalSelection = dynamic(light: 0x1B4F57, dark: 0x1B4F57)

    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(nsColor: RunaNSColor.dynamic(light: light, dark: dark))
    }
}

/// The same tokens for AppKit text.
public enum RunaNSColor {
    public static let brandPrimary = dynamic(light: 0x1E6E78, dark: 0x7CCAD1)
    public static let brandTint = dynamic(light: 0xE2F1F2, dark: 0x12343A)
    public static let accentEmber = dynamic(light: 0xA8500E, dark: 0xF2B36B)
    public static let surfacePrimary = dynamic(light: 0xFBFDFD, dark: 0x0A222A)
    public static let codeBackground = dynamic(light: 0xEDF4F5, dark: 0x13323A)
    public static let codeBackgroundLight = NSColor(hex: 0xEDF4F5)
    public static let codeBackgroundDark = NSColor(hex: 0x13323A)
    public static let findMatch = dynamic(light: 0xBFE3E6, dark: 0x1B4F57)
    public static let findCurrentMatch = dynamic(light: 0xF2B36B, dark: 0xA8500E)

    static func dynamic(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { appearance in
            NSColor(hex: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light)
        }
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// The colours of a selected row, as values, so that a test can check their contrast.
public enum SelectionPalette {
    public static let fill: UInt32 = 0x1E_6E78
    public static let text: UInt32 = 0xFF_FFFF
    public static let detail: UInt32 = 0xDD_EEF0
}

/// The 16 ANSI colours of the terminal, readable on its dark background.
public enum TerminalPalette {
    public struct Components: Equatable, Sendable {
        public let red: UInt16
        public let green: UInt16
        public let blue: UInt16
    }

    public static let ansi: [UInt32] = [
        0x1F_3A40, 0xF2_8B82, 0x7F_D6A0, 0xF2_C97A, 0x7F_B8F0, 0xC9_A6F2, 0x7C_CAD1, 0xD5_E6E8,
        0x7D_9AA0, 0xFF_A8A0, 0xA3_E9BD, 0xFF_DDA0, 0xA8_D0FF, 0xDD_C4FF, 0xA5_E6EC, 0xFF_FFFF,
    ]

    /// The backgrounds for the contrast test: `RunaColor.terminalBackground` in light and dark.
    static let backgrounds: [UInt32] = [0x0C_2327, 0x07_171A]

    /// The channels of a colour in 0…255.
    public static func components(_ color: UInt32) -> Components {
        Components(red: UInt16((color >> 16) & 0xFF), green: UInt16((color >> 8) & 0xFF), blue: UInt16(color & 0xFF))
    }
}
