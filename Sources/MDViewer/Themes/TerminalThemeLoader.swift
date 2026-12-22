import AppKit
import Foundation

enum TerminalThemeLoader {
    private static let plistPath: String = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/Library/Preferences/com.apple.Terminal.plist"
    }()

    static func loadThemes() -> [Theme] {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: plistPath)),
              let root = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let windowSettings = root["Window Settings"] as? [String: [String: Any]] else {
            return []
        }

        let defaultProfileName = (root["Default Window Settings"] as? String)
            ?? (root["Startup Window Settings"] as? String)

        var themes: [Theme] = []
        for (name, profile) in windowSettings {
            let isDefault = (name == defaultProfileName)
            let theme = buildTheme(name: name, profile: profile, isDefault: isDefault)
            themes.append(theme)
        }

        themes.sort { lhs, rhs in
            let lDefault: Bool = {
                if case .terminal(let d) = lhs.source { return d }
                return false
            }()
            let rDefault: Bool = {
                if case .terminal(let d) = rhs.source { return d }
                return false
            }()
            if lDefault != rDefault { return lDefault }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }

        return themes
    }

    private static func buildTheme(name: String, profile: [String: Any], isDefault: Bool) -> Theme {
        // Terminal.app defaults to white background and black text when omitted.
        let rawBackground = decodeColor(from: profile["BackgroundColor"]) ?? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        let rawText = decodeColor(from: profile["TextColor"])

        // Resolve translucent Terminal backgrounds against dark/light backdrop based on text or raw luminance.
        let rawBgLuminance = rawBackground.relativeLuminance
        let estimatedDark: Bool = {
            if let textColor = rawText {
                return textColor.relativeLuminance > rawBgLuminance
            }
            return rawBgLuminance < 0.45
        }()

        let backdrop = estimatedDark
            ? NSColor(srgbRed: 0.08, green: 0.08, blue: 0.09, alpha: 1.0)
            : NSColor(srgbRed: 0.96, green: 0.96, blue: 0.97, alpha: 1.0)
        let bg = rawBackground.opaque(over: backdrop)
        let isDark = bg.relativeLuminance < 0.35

        let text: NSColor = {
            if let t = rawText {
                return t.opaque(over: bg)
            }
            return isDark
                ? NSColor(srgbRed: 0.90, green: 0.90, blue: 0.90, alpha: 1.0)
                : NSColor(srgbRed: 0.10, green: 0.10, blue: 0.10, alpha: 1.0)
        }()

        let bold = decodeColor(from: profile["TextBoldColor"])?.opaque(over: bg) ?? text
        let selection = decodeColor(from: profile["SelectionColor"])?.opaque(over: bg)
            ?? bg.blended(with: text, fraction: isDark ? 0.28 : 0.18)

        let surface = bg.blended(with: text, fraction: isDark ? 0.07 : 0.05)
        let surfaceAlt = bg.blended(with: text, fraction: isDark ? 0.12 : 0.09)
        let border = bg.blended(with: text, fraction: isDark ? 0.22 : 0.18)
        let textMuted = text.blended(with: bg, fraction: 0.38)

        // Optional ANSI colors if configured in the profile, with legible defaults otherwise.
        let ansiRed = decodeColor(from: profile["ANSIRedColor"])?.opaque(over: bg)
            ?? NSColor(hex: isDark ? "#FF6B6B" : "#C92A2A")!
        let ansiGreen = decodeColor(from: profile["ANSIGreenColor"])?.opaque(over: bg)
            ?? NSColor(hex: isDark ? "#74C69D" : "#2B8A3E")!
        let ansiYellow = decodeColor(from: profile["ANSIYellowColor"])?.opaque(over: bg)
            ?? NSColor(hex: isDark ? "#F4C95D" : "#B07219")!
        let ansiBlue = decodeColor(from: profile["ANSIBlueColor"])?.opaque(over: bg)
            ?? NSColor(hex: isDark ? "#66B2FF" : "#1D5FB8")!
        let ansiMagenta = decodeColor(from: profile["ANSIMagentaColor"])?.opaque(over: bg)
            ?? NSColor(hex: isDark ? "#D08CE0" : "#8E3B9E")!
        let ansiCyan = decodeColor(from: profile["ANSICyanColor"])?.opaque(over: bg)
            ?? NSColor(hex: isDark ? "#56CFE1" : "#0B7285")!

        let link = ensureReadableAccent(ansiBlue, against: bg, isDark: isDark)
        let selectionText = selection.relativeLuminance < 0.35 ? "#FFFFFF" : "#111111"

        return Theme(
            id: "terminal:\(name)",
            name: name,
            source: .terminal(isDefault: isDefault),
            isDark: isDark,
            background: bg.hexString,
            surface: surface.hexString,
            surfaceAlt: surfaceAlt.hexString,
            border: border.hexString,
            text: text.hexString,
            textMuted: textMuted.hexString,
            heading: bold.hexString,
            bold: bold.hexString,
            link: link.hexString,
            selectionBackground: selection.hexString,
            selectionText: selectionText,
            syntaxKeyword: ensureReadableAccent(ansiMagenta, against: surface, isDark: isDark).hexString,
            syntaxString: ensureReadableAccent(ansiGreen, against: surface, isDark: isDark).hexString,
            syntaxNumber: ensureReadableAccent(ansiRed, against: surface, isDark: isDark).hexString,
            syntaxComment: textMuted.hexString,
            syntaxType: ensureReadableAccent(ansiYellow, against: surface, isDark: isDark).hexString,
            syntaxFunction: ensureReadableAccent(ansiBlue, against: surface, isDark: isDark).hexString,
            syntaxOperator: ensureReadableAccent(ansiCyan, against: surface, isDark: isDark).hexString
        )
    }

    private static func ensureReadableAccent(_ color: NSColor, against bg: NSColor, isDark: Bool) -> NSColor {
        let l1 = max(color.relativeLuminance, bg.relativeLuminance)
        let l2 = min(color.relativeLuminance, bg.relativeLuminance)
        let ratio = (l1 + 0.05) / (l2 + 0.05)
        if ratio >= 3.2 {
            return color
        }
        let target = isDark ? NSColor.white : NSColor.black
        return color.blended(with: target, fraction: 0.45)
    }

    private static func decodeColor(from value: Any?) -> NSColor? {
        guard let data = value as? Data else { return nil }
        if let color = try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSColor.self, from: data) {
            return color
        }
        if let unarchiver = try? NSKeyedUnarchiver(forReadingFrom: data) {
            unarchiver.requiresSecureCoding = false
            let color = unarchiver.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? NSColor
            unarchiver.finishDecoding()
            if let color { return color }
        }
        return nil
    }
}
