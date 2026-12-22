import Foundation

final class Preferences {
    static let shared = Preferences()
    static let didChangeNotification = Notification.Name("MDViewerPreferencesDidChange")

    static let minZoomPercent = 50
    static let maxZoomPercent = 300
    static let defaultZoomPercent = 100
    static let zoomStepPercent = 10

    private enum Keys {
        static let zoomPercent = "MDViewer.zoomPercent"
        static let fontFamily = "MDViewer.fontFamily"
        static let themeID = "MDViewer.themeID"
    }

    private let defaults = UserDefaults.standard

    var zoomPercent: Int {
        didSet {
            let clamped = Self.clampZoom(zoomPercent)
            if zoomPercent != clamped {
                zoomPercent = clamped
                return
            }
            guard zoomPercent != oldValue else { return }
            defaults.set(zoomPercent, forKey: Keys.zoomPercent)
            notifyChanged()
        }
    }

    var fontFamily: String {
        didSet {
            let resolved = MonospaceFontCatalog.shared.resolvedFamily(for: fontFamily)
            if fontFamily != resolved {
                fontFamily = resolved
                return
            }
            guard fontFamily != oldValue else { return }
            defaults.set(fontFamily, forKey: Keys.fontFamily)
            notifyChanged()
        }
    }

    var themeID: String {
        didSet {
            guard themeID != oldValue else { return }
            defaults.set(themeID, forKey: Keys.themeID)
            notifyChanged()
        }
    }

    var currentTheme: Theme {
        ThemeCatalog.shared.theme(forID: themeID)
    }

    var currentCSSFontStack: String {
        MonospaceFontCatalog.shared.cssFontStack(for: fontFamily)
    }

    private init() {
        let savedZoom = defaults.object(forKey: Keys.zoomPercent) as? Int
        self.zoomPercent = Self.clampZoom(savedZoom ?? Self.defaultZoomPercent)

        let savedFont = defaults.string(forKey: Keys.fontFamily)
        self.fontFamily = MonospaceFontCatalog.shared.resolvedFamily(
            for: savedFont ?? MonospaceFontCatalog.shared.defaultFontFamily
        )

        if let savedThemeID = defaults.string(forKey: Keys.themeID),
           ThemeCatalog.shared.allThemes.contains(where: { $0.id == savedThemeID }) {
            self.themeID = savedThemeID
        } else {
            self.themeID = ThemeCatalog.shared.defaultTheme().id
        }
    }

    func zoomIn() {
        zoomPercent = Self.clampZoom(zoomPercent + Self.zoomStepPercent)
    }

    func zoomOut() {
        zoomPercent = Self.clampZoom(zoomPercent - Self.zoomStepPercent)
    }

    func resetZoom() {
        zoomPercent = Self.defaultZoomPercent
    }

    private static func clampZoom(_ value: Int) -> Int {
        let snapped = Int((Double(value) / Double(zoomStepPercent)).rounded()) * zoomStepPercent
        return max(minZoomPercent, min(maxZoomPercent, snapped))
    }

    private func notifyChanged() {
        NotificationCenter.default.post(name: Self.didChangeNotification, object: self)
    }
}
