import AppKit
import Foundation

enum ThemeSource: Equatable {
    case terminal(isDefault: Bool)
    case curatedLight
    case curatedDark
}

struct Theme: Identifiable, Equatable {
    let id: String
    let name: String
    let source: ThemeSource
    let isDark: Bool

    let background: String
    let surface: String
    let surfaceAlt: String
    let border: String
    let text: String
    let textMuted: String
    let heading: String
    let bold: String
    let link: String
    let selectionBackground: String
    let selectionText: String

    let syntaxKeyword: String
    let syntaxString: String
    let syntaxNumber: String
    let syntaxComment: String
    let syntaxType: String
    let syntaxFunction: String
    let syntaxOperator: String

    var displayTitle: String {
        if case .terminal(let isDefault) = source, isDefault {
            return "\(name) (Terminal Default)"
        }
        return name
    }

    var backgroundNSColor: NSColor {
        NSColor(hex: background) ?? (isDark ? .black : .white)
    }

    func cssVariablesMap() -> [String: String] {
        [
            "--bg": background,
            "--surface": surface,
            "--surface-alt": surfaceAlt,
            "--border": border,
            "--fg": text,
            "--fg-muted": textMuted,
            "--heading": heading,
            "--bold": bold,
            "--link": link,
            "--selection-bg": selectionBackground,
            "--selection-fg": selectionText,
            "--syntax-keyword": syntaxKeyword,
            "--syntax-string": syntaxString,
            "--syntax-number": syntaxNumber,
            "--syntax-comment": syntaxComment,
            "--syntax-type": syntaxType,
            "--syntax-function": syntaxFunction,
            "--syntax-operator": syntaxOperator
        ]
    }
}

final class ThemeCatalog {
    static let shared = ThemeCatalog()

    private(set) var terminalThemes: [Theme] = []
    let curatedLightThemes: [Theme] = CuratedThemes.light
    let curatedDarkThemes: [Theme] = CuratedThemes.dark

    var allThemes: [Theme] {
        terminalThemes + curatedLightThemes + curatedDarkThemes
    }

    private init() {
        reloadTerminalThemes()
    }

    func reloadTerminalThemes() {
        terminalThemes = TerminalThemeLoader.loadThemes()
    }

    func theme(forID id: String) -> Theme {
        if let match = allThemes.first(where: { $0.id == id }) {
            return match
        }
        return defaultTheme()
    }

    func defaultTheme() -> Theme {
        if let terminalDefault = terminalThemes.first(where: {
            if case .terminal(let isDefault) = $0.source { return isDefault }
            return false
        }) {
            return terminalDefault
        }
        let isSystemDark = NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if isSystemDark {
            return curatedDarkThemes.first ?? CuratedThemes.dark[0]
        }
        return curatedLightThemes.first ?? CuratedThemes.light[0]
    }
}

extension NSColor {
    convenience init?(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard cleaned.count == 6 || cleaned.count == 8,
              let value = UInt64(cleaned, radix: 16) else {
            return nil
        }
        if cleaned.count == 6 {
            let r = CGFloat((value >> 16) & 0xFF) / 255.0
            let g = CGFloat((value >> 8) & 0xFF) / 255.0
            let b = CGFloat(value & 0xFF) / 255.0
            self.init(srgbRed: r, green: g, blue: b, alpha: 1.0)
        } else {
            let r = CGFloat((value >> 24) & 0xFF) / 255.0
            let g = CGFloat((value >> 16) & 0xFF) / 255.0
            let b = CGFloat((value >> 8) & 0xFF) / 255.0
            let a = CGFloat(value & 0xFF) / 255.0
            self.init(srgbRed: r, green: g, blue: b, alpha: a)
        }
    }

    func toSRGB() -> NSColor {
        usingColorSpace(.sRGB) ?? NSColor(srgbRed: 0.5, green: 0.5, blue: 0.5, alpha: 1.0)
    }

    var relativeLuminance: CGFloat {
        let c = toSRGB()
        func linear(_ component: CGFloat) -> CGFloat {
            component <= 0.03928 ? (component / 12.92) : pow((component + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722 * linear(c.blueComponent)
    }

    func blended(with other: NSColor, fraction: CGFloat) -> NSColor {
        let a = toSRGB()
        let b = other.toSRGB()
        let t = max(0, min(1, fraction))
        return NSColor(
            srgbRed: a.redComponent + (b.redComponent - a.redComponent) * t,
            green: a.greenComponent + (b.greenComponent - a.greenComponent) * t,
            blue: a.blueComponent + (b.blueComponent - a.blueComponent) * t,
            alpha: 1.0
        )
    }

    func opaque(over backdrop: NSColor) -> NSColor {
        let fg = toSRGB()
        if fg.alphaComponent >= 0.999 {
            return NSColor(srgbRed: fg.redComponent, green: fg.greenComponent, blue: fg.blueComponent, alpha: 1.0)
        }
        let bg = backdrop.toSRGB()
        let alpha = max(0, min(1, fg.alphaComponent))
        return NSColor(
            srgbRed: fg.redComponent * alpha + bg.redComponent * (1 - alpha),
            green: fg.greenComponent * alpha + bg.greenComponent * (1 - alpha),
            blue: fg.blueComponent * alpha + bg.blueComponent * (1 - alpha),
            alpha: 1.0
        )
    }

    var hexString: String {
        let c = toSRGB()
        let r = Int(round(max(0, min(1, c.redComponent)) * 255))
        let g = Int(round(max(0, min(1, c.greenComponent)) * 255))
        let b = Int(round(max(0, min(1, c.blueComponent)) * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}
