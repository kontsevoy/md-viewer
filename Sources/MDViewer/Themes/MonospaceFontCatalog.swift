import AppKit
import Foundation

final class MonospaceFontCatalog {
    static let shared = MonospaceFontCatalog()

    static let sfMonoName = "SF Mono"
    private(set) var fontFamilies: [String] = []

    private init() {
        reload()
    }

    func reload() {
        let manager = NSFontManager.shared
        var discovered = Set<String>()

        // Always include macOS's built-in system monospace font (SF Mono / ui-monospace)
        discovered.insert(Self.sfMonoName)

        for family in manager.availableFontFamilies {
            // Skip hidden/system internal dot-prefixed families
            if family.hasPrefix(".") { continue }

            let members = manager.availableMembers(ofFontFamily: family) ?? []
            var isMonospace = false
            for member in members {
                if let psName = member.first as? String, let font = NSFont(name: psName, size: 13) {
                    let symbolicTraits = font.fontDescriptor.symbolicTraits
                    let managerTraits = manager.traits(of: font)
                    if symbolicTraits.contains(.monoSpace) || managerTraits.contains(.fixedPitchFontMask) {
                        isMonospace = true
                        break
                    }
                }
            }
            if isMonospace {
                discovered.insert(family)
            }
        }

        fontFamilies = discovered.sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    func previewFont(for family: String, size: CGFloat = 12) -> NSFont? {
        if family == Self.sfMonoName {
            return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        }
        return NSFontManager.shared.font(withFamily: family, traits: [], weight: 5, size: size)
            ?? NSFont(name: family, size: size)
    }

    var defaultFontFamily: String {
        if fontFamilies.contains(Self.sfMonoName) { return Self.sfMonoName }
        if fontFamilies.contains("Menlo") { return "Menlo" }
        return fontFamilies.first ?? "Menlo"
    }

    func resolvedFamily(for savedName: String) -> String {
        if fontFamilies.contains(savedName) {
            return savedName
        }
        return defaultFontFamily
    }

    func cssFontStack(for family: String) -> String {
        let resolved = resolvedFamily(for: family)
        let escaped = resolved
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        if resolved == Self.sfMonoName {
            return "ui-monospace, \"SF Mono\", Menlo, monospace"
        }
        return "\"\(escaped)\", ui-monospace, Menlo, monospace"
    }
}
