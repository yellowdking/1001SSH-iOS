import CoreGraphics
import Foundation
import UIKit

enum CursorDir: String, CaseIterable, Equatable, Hashable, Sendable {
    case up
    case down
    case left
    case right

    static let UP: CursorDir = .up
    static let DOWN: CursorDir = .down
    static let LEFT: CursorDir = .left
    static let RIGHT: CursorDir = .right
}

func isEmojiSkinToneModifier(_ cp: UInt32) -> Bool {
    (0x1F3FB...0x1F3FF).contains(cp)
}

func codePointWidth(_ cp: Int) -> Int {
    guard cp > 0, cp <= 0x10FFFF else { return 0 }
    return codePointWidth(UInt32(cp))
}

func codePointWidth(_ cp: UInt32) -> Int {
    if cp == 0 || cp < 0x20 || (0x7F...0x9F).contains(cp) {
        return 0
    }
    if cp < 0x0300 {
        return 1
    }

    if (0x0300...0x036F).contains(cp) ||
        (0x1160...0x11FF).contains(cp) ||
        (0x200B...0x200F).contains(cp) ||
        (0x2028...0x202E).contains(cp) ||
        (0x2060...0x206F).contains(cp) ||
        (0xD7B0...0xD7FF).contains(cp) ||
        (0xFE00...0xFE0F).contains(cp) ||
        cp == 0xFEFF ||
        (0xE0100...0xE01EF).contains(cp) {
        return 0
    }

    if cp != 0x00AD, let scalar = UnicodeScalar(cp) {
        switch scalar.properties.generalCategory {
        case .nonspacingMark, .enclosingMark, .format:
            return 0
        default:
            break
        }
    }

    if cp < 0x1100 {
        return 1
    }

    switch cp {
    case 0x1100...0x115F,
         0x2329, 0x232A,
         0x2E80...0x303F,
         0x3040...0x33FF,
         0x3400...0x4DBF,
         0x4E00...0x9FFF,
         0xA000...0xA4CF,
         0xA960...0xA97F,
         0xAC00...0xD7A3,
         0xF900...0xFAFF,
         0xFE10...0xFE19,
         0xFE30...0xFE6F,
         0xFF01...0xFF60,
         0xFFE0...0xFFE6:
        return 2

    case 0x231A...0x231B,
         0x23E9...0x23EC, 0x23F0, 0x23F3,
         0x25FD...0x25FE,
         0x2614...0x2615, 0x2648...0x2653,
         0x267F, 0x2693, 0x26A1, 0x26AA...0x26AB,
         0x26BD...0x26BE, 0x26C4...0x26C5, 0x26CE, 0x26D4,
         0x26EA, 0x26F2...0x26F3, 0x26F5, 0x26FA, 0x26FD,
         0x2705, 0x270A...0x270B, 0x2728, 0x274C, 0x274E,
         0x2753...0x2755, 0x2757, 0x2795...0x2797, 0x27B0, 0x27BF,
         0x2B1B...0x2B1C, 0x2B50, 0x2B55:
        return 2

    case 0x16FE0...0x16FFF,
         0x17000...0x187F7, 0x18800...0x18CD5, 0x18D00...0x18D08,
         0x1AFF0...0x1B2FF,
         0x1F004, 0x1F0CF,
         0x1F18E, 0x1F191...0x1F19A, 0x1F1E6...0x1F1FF,
         0x1F200...0x1F2FF,
         0x1F300...0x1F64F,
         0x1F680...0x1F6FF,
         0x1F7E0...0x1F7EB, 0x1F7F0,
         0x1F900...0x1F9FF,
         0x1FA70...0x1FAFF,
         0x20000...0x2FFFD,
         0x30000...0x3FFFD:
        return 2

    default:
        return 1
    }
}

enum TerminalColors {
    static let sentinelDefaultFG: UInt32 = 0x00FF_FFF1
    static let sentinelDefaultBG: UInt32 = 0x00FF_FFF2

    static var defaultFG: UInt32 {
        defaultFG(for: AgPalette.currentSkin)
    }

    static var defaultBG: UInt32 {
        defaultBG(for: AgPalette.currentSkin)
    }

    static var cursorColor: UInt32 {
        cursorColor(for: AgPalette.currentSkin)
    }

    static var selectionTint: UInt32 {
        selectionTint(for: AgPalette.currentSkin)
    }

    static func defaultFG(for skin: AgSkin) -> UInt32 {
        skin.isLight ? 0xFF111827 : 0xFFE6EDF7
    }

    static func defaultBG(for skin: AgSkin) -> UInt32 {
        skin.isLight ? 0xFFFAFBFD : 0xFF0D1117
    }

    static func cursorColor(for skin: AgSkin) -> UInt32 {
        skin.isLight ? 0xFF3B63F6 : 0xFF60A5FA
    }

    static func selectionTint(for skin: AgSkin) -> UInt32 {
        skin.isLight ? 0xFF3B63F6 : 0xFF5B7CFA
    }

    static func uiColor(_ argb: UInt32, alphaScale: CGFloat = 1.0) -> UIColor {
        let c = components(argb)
        return UIColor(red: c.r, green: c.g, blue: c.b, alpha: min(1.0, max(0.0, c.a * alphaScale)))
    }

    private static let obsidianAnsi16: [UInt32] = [
        0xFF1F2937, // 0 black
        0xFFFB7185, // 1 red
        0xFF34D399, // 2 green
        0xFFFBBF24, // 3 yellow
        0xFF60A5FA, // 4 blue
        0xFFC084FC, // 5 magenta
        0xFF22D3EE, // 6 cyan
        0xFFCBD5E1, // 7 white
        0xFF64748B, // 8 bright black
        0xFFFDA4AF, // 9 bright red
        0xFF6EE7B7, // 10 bright green
        0xFFFDE047, // 11 bright yellow
        0xFF93C5FD, // 12 bright blue
        0xFFD8B4FE, // 13 bright magenta
        0xFF67E8F9, // 14 bright cyan
        0xFFF8FAFC  // 15 bright white
    ]

    private static let daylightAnsi16: [UInt32] = [
        0xFF111827, // 0 black
        0xFFB91C1C, // 1 red
        0xFF047857, // 2 green
        0xFFA16207, // 3 yellow
        0xFF1D4ED8, // 4 blue
        0xFF7E22CE, // 5 magenta
        0xFF0E7490, // 6 cyan
        0xFF475569, // 7 white
        0xFF64748B, // 8 bright black
        0xFF991B1B, // 9 bright red
        0xFF065F46, // 10 bright green
        0xFF854D0E, // 11 bright yellow
        0xFF1E40AF, // 12 bright blue
        0xFF6B21A8, // 13 bright magenta
        0xFF155E75, // 14 bright cyan
        0xFF0F172A  // 15 bright white
    ]

    static func ansi16Palette(for skin: AgSkin = AgPalette.currentSkin) -> [UInt32] {
        skin.isLight ? daylightAnsi16 : obsidianAnsi16
    }

    static func ansi256(_ index: Int, skin: AgSkin = AgPalette.currentSkin) -> UInt32 {
        let idx = max(0, min(255, index))
        let pal = ansi16Palette(for: skin)
        if idx < 16 {
            return pal[idx]
        }
        if skin.isLight {
            switch idx {
            case 203: return pal[1]
            case 221: return pal[3]
            case 114: return pal[2]
            case 117: return pal[6]
            default: break
            }
        }
        let rawColor: UInt32
        if idx < 232 {
            let c = idx - 16
            let r = cubeValue(c / 36)
            let g = cubeValue((c / 6) % 6)
            let b = cubeValue(c % 6)
            rawColor = rgb(r, g, b)
        } else {
            let gray = 8 + (idx - 232) * 10
            rawColor = rgb(gray, gray, gray)
        }
        return skin.isLight ? adaptAnsi256ForDaylight(rawColor) : rawColor
    }

    private static func adaptAnsi256ForDaylight(_ argb: UInt32) -> UInt32 {
        let r = Double((argb >> 16) & 0xFF) / 255.0
        let g = Double((argb >> 8) & 0xFF) / 255.0
        let b = Double(argb & 0xFF) / 255.0
        let luma = 0.2126 * r + 0.7152 * g + 0.0722 * b
        guard luma > 0.44 else { return argb }
        let targetLuma = max(0.16, 0.42 - (luma - 0.44) * 0.56)
        let scale = targetLuma / max(0.001, luma)
        let nr = Int((r * scale * 255.0).rounded())
        let ng = Int((g * scale * 255.0).rounded())
        let nb = Int((b * scale * 255.0).rounded())
        return rgb(nr, ng, nb)
    }

    static func resolveFG(_ raw: UInt32, skin: AgSkin = AgPalette.currentSkin) -> UInt32 {
        if raw == sentinelDefaultFG {
            return defaultFG(for: skin)
        }
        if raw == sentinelDefaultBG {
            return defaultBG(for: skin)
        }
        return raw
    }

    static func resolveBG(_ raw: UInt32, skin: AgSkin = AgPalette.currentSkin) -> UInt32 {
        if raw == sentinelDefaultBG {
            return defaultBG(for: skin)
        }
        if raw == sentinelDefaultFG {
            return defaultFG(for: skin)
        }
        return raw
    }

    static func rgb(_ r: Int, _ g: Int, _ b: Int) -> UInt32 {
        let rr = UInt32(max(0, min(255, r)))
        let gg = UInt32(max(0, min(255, g)))
        let bb = UInt32(max(0, min(255, b)))
        return 0xFF00_0000 | (rr << 16) | (gg << 8) | bb
    }

    static func components(_ argb: UInt32) -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        let a = CGFloat((argb >> 24) & 0xFF) / 255.0
        let r = CGFloat((argb >> 16) & 0xFF) / 255.0
        let g = CGFloat((argb >> 8) & 0xFF) / 255.0
        let b = CGFloat(argb & 0xFF) / 255.0
        return (r, g, b, a)
    }

    private static func cubeValue(_ n: Int) -> Int {
        n == 0 ? 0 : (55 + n * 40)
    }
}

struct TerminalStyle: Equatable, Hashable, Sendable {
    var fg: UInt32 = TerminalColors.sentinelDefaultFG
    var bg: UInt32 = TerminalColors.sentinelDefaultBG
    var bold: Bool = false
    var dim: Bool = false
    var underline: Bool = false
    var inverse: Bool = false
}

struct TerminalCell: Equatable, Hashable, Sendable {
    var codePoint: UInt32
    var fg: UInt32
    var bg: UInt32
    var bold: Bool
    var dim: Bool
    var underline: Bool
    var inverse: Bool
    var isWide: Bool
    var isContinuation: Bool
    var combining: String?

    init(
        codePoint: UInt32 = 0x20,
        fg: UInt32 = TerminalColors.sentinelDefaultFG,
        bg: UInt32 = TerminalColors.sentinelDefaultBG,
        bold: Bool = false,
        dim: Bool = false,
        underline: Bool = false,
        inverse: Bool = false,
        isWide: Bool = false,
        isContinuation: Bool = false,
        combining: String? = nil
    ) {
        self.codePoint = codePoint
        self.fg = fg
        self.bg = bg
        self.bold = bold
        self.dim = dim
        self.underline = underline
        self.inverse = inverse
        self.isWide = isWide
        self.isContinuation = isContinuation
        self.combining = combining
    }

    var isBlank: Bool {
        !isContinuation && (codePoint == 0x20 || codePoint == 0) && (combining?.isEmpty ?? true)
    }

    var effectiveFG: UInt32 {
        let skin = AgPalette.currentSkin
        let resolvedFG = TerminalColors.resolveFG(fg, skin: skin)
        let resolvedBG = TerminalColors.resolveBG(bg, skin: skin)
        return inverse ? resolvedBG : resolvedFG
    }

    var effectiveBG: UInt32 {
        let skin = AgPalette.currentSkin
        let resolvedFG = TerminalColors.resolveFG(fg, skin: skin)
        let resolvedBG = TerminalColors.resolveBG(bg, skin: skin)
        return inverse ? resolvedFG : resolvedBG
    }

    func appendTo(_ out: inout String) {
        if isContinuation { return }
        if codePoint == 0 {
            out.append(" ")
        } else if let scalar = UnicodeScalar(codePoint) {
            out.unicodeScalars.append(scalar)
        } else {
            out.append("\u{FFFD}")
        }
        if let combining, !combining.isEmpty {
            out.append(combining)
        }
    }

    func displayString() -> String {
        if isContinuation { return "" }
        if codePoint == 0 { return " " }
        var out = ""
        if let scalar = UnicodeScalar(codePoint) {
            out.unicodeScalars.append(scalar)
        } else {
            out.append("\u{FFFD}")
        }
        if let combining, !combining.isEmpty {
            out.append(combining)
        }
        return out
    }

    func toDisplayString() -> String {
        displayString()
    }

    static let empty = TerminalCell()

    static func blank(_ style: TerminalStyle = TerminalStyle()) -> TerminalCell {
        if style.fg == TerminalColors.sentinelDefaultFG && style.bg == TerminalColors.sentinelDefaultBG && !style.inverse {
            return empty
        }
        return TerminalCell(
            codePoint: 0x20,
            fg: style.fg,
            bg: style.bg,
            bold: false,
            dim: false,
            underline: false,
            inverse: style.inverse
        )
    }

    static func continuation(_ style: TerminalStyle) -> TerminalCell {
        TerminalCell(
            codePoint: 0,
            fg: style.fg,
            bg: style.bg,
            bold: style.bold,
            dim: style.dim,
            underline: style.underline,
            inverse: style.inverse,
            isWide: false,
            isContinuation: true
        )
    }
}

struct RenderSnapshot: Equatable, Sendable {
    let cols: Int
    let rows: Int
    let cursorCol: Int
    let cursorRow: Int
    let cursorVisible: Bool
    let lines: [[TerminalCell]]
    let scrollbackSize: Int
    let scrollOffset: Int
    let altScreen: Bool
    let bracketedPaste: Bool
    let version: UInt64
}

typealias TerminalSnapshot = RenderSnapshot
