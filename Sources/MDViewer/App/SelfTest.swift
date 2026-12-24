import AppKit
import Foundation

enum SelfTest {
    static func run() -> Bool {
        var failures: [String] = []

        func check(_ condition: Bool, _ message: String) {
            if !condition {
                failures.append(message)
            }
        }

        // 1. Monospace-only fonts
        let fonts = MonospaceFontCatalog.shared.fontFamilies
        check(!fonts.isEmpty, "Monospace font catalog should not be empty")
        check(!fonts.contains("Helvetica"), "Proportional font Helvetica must be excluded")
        check(!fonts.contains("Arial"), "Proportional font Arial must be excluded")
        check(!fonts.contains("Times New Roman"), "Proportional font Times New Roman must be excluded")
        check(fonts.contains("Menlo") || fonts.contains("SF Mono") || fonts.contains("Courier"), "Expected standard macOS monospace font")
        print("Monospace fonts discovered (\(fonts.count)): \(fonts.joined(separator: ", "))")

        // 2. Curated themes
        let allCurated = CuratedThemes.light + CuratedThemes.dark
        check(CuratedThemes.light.count == 10, "Expected 10 curated light themes")
        check(CuratedThemes.dark.count == 15, "Expected 15 curated dark themes")
        check(Set(allCurated.map(\.id)).count == allCurated.count, "Curated theme IDs must be unique")
        for theme in allCurated {
            check(NSColor(hex: theme.background) != nil, "Invalid background hex for \(theme.name)")
            check(NSColor(hex: theme.text) != nil, "Invalid text hex for \(theme.name)")
        }

        // 3. Terminal.app theme loading
        let terminalThemes = TerminalThemeLoader.loadThemes()
        print("Terminal.app themes loaded (\(terminalThemes.count)):")
        for theme in terminalThemes {
            print("  - \(theme.displayTitle): bg=\(theme.background) fg=\(theme.text) dark=\(theme.isDark)")
            check(theme.id.hasPrefix("terminal:"), "Terminal theme ID prefix")
            check(NSColor(hex: theme.background) != nil, "Terminal theme \(theme.name) background hex")
            check(NSColor(hex: theme.text) != nil, "Terminal theme \(theme.name) text hex")
        }

        // 4. Markdown GFM rendering + syntax highlighting + anchors + relative images
        let sampleMD = """
        # Hello World

        - [x] Done task
        - [ ] Pending task

        ~~deleted~~ and https://example.com

        | Col A | Col B |
        | ----- | ----- |
        | 1     | 2     |

        ![Diagram](./images/arch.png)

        ```swift
        // Greet
        func hello() -> String {
            return "hi"
        }
        ```
        """
        let html = MarkdownRenderer.renderDocument(
            markdown: sampleMD,
            theme: CuratedThemes.dark[0],
            fontStack: MonospaceFontCatalog.shared.cssFontStack(for: "SF Mono")
        )
        check(html.contains("<h1 id=\"hello-world\">Hello World</h1>"), "Heading slug anchor missing")
        check(html.contains("<table>"), "GFM table missing")
        check(html.contains("type=\"checkbox\""), "GFM tasklist checkbox missing")
        check(html.contains("<del>deleted</del>"), "GFM strikethrough missing")
        check(html.contains("href=\"https://example.com\""), "GFM autolink missing")
        check(html.contains("src=\"mdlocal://doc/./images/arch.png\""), "Relative image rewrite missing")
        check(html.contains("class=\"tok-keyword\">func</span>"), "Syntax keyword highlight missing")
        check(html.contains("class=\"tok-comment\">// Greet</span>"), "Syntax comment highlight missing")
        check(html.contains("class=\"tok-string\">&quot;hi&quot;</span>"), "Syntax string highlight missing")

        // 5. Zoom ±10%, reset, clamping, and UserDefaults persistence
        let prefs = Preferences.shared
        let savedZoom = prefs.zoomPercent
        let savedFont = prefs.fontFamily
        let savedTheme = prefs.themeID
        defer {
            prefs.zoomPercent = savedZoom
            prefs.fontFamily = savedFont
            prefs.themeID = savedTheme
        }

        prefs.resetZoom()
        check(prefs.zoomPercent == 100, "Reset zoom should be 100")
        prefs.zoomIn()
        check(prefs.zoomPercent == 110, "Zoom in should be 110")
        prefs.zoomOut()
        prefs.zoomOut()
        check(prefs.zoomPercent == 90, "Zoom out twice should be 90")
        prefs.resetZoom()
        check(prefs.zoomPercent == 100, "Reset zoom again should be 100")
        prefs.zoomPercent = 999
        check(prefs.zoomPercent == Preferences.maxZoomPercent, "Zoom max clamp failed")
        prefs.zoomPercent = 1
        check(prefs.zoomPercent == Preferences.minZoomPercent, "Zoom min clamp failed")
        prefs.zoomPercent = 130
        check(UserDefaults.standard.integer(forKey: "MDViewer.zoomPercent") == 130, "Zoom persistence failed")
        prefs.themeID = "builtin:dracula"
        check(UserDefaults.standard.string(forKey: "MDViewer.themeID") == "builtin:dracula", "Theme persistence failed")

        // 6. Document window controller retention check
        _ = NSApplication.shared
        let testDoc = MarkdownDocument()
        testDoc.makeWindowControllers()
        check(testDoc.windowControllers.count == 1, "MarkdownDocument must retain its DocumentWindowController")
        check(testDoc.windowControllers.first?.window != nil, "DocumentWindowController must have an NSWindow")
        testDoc.close()

        // 7. Tab switching (⌘1..⌘9)
        let tabWin1 = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        let tabWin2 = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        let tabWin3 = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        tabWin1.tabbingMode = .preferred
        tabWin2.tabbingMode = .preferred
        tabWin3.tabbingMode = .preferred
        tabWin1.addTabbedWindow(tabWin2, ordered: .above)
        tabWin2.addTabbedWindow(tabWin3, ordered: .above)
        if let tabGroup = tabWin1.tabGroup {
            check(tabGroup.windows.count == 3, "Expected 3 windows in tab group")
            check(AppDelegate.selectTab(at: 0, in: tabGroup), "Should select tab 1")
            check(tabGroup.selectedWindow === tabWin1, "Selected tab should be tab 1")
            check(AppDelegate.selectTab(at: 2, in: tabGroup), "Should select tab 3")
            check(tabGroup.selectedWindow === tabWin3, "Selected tab should be tab 3")
            check(AppDelegate.selectTab(at: 1, in: tabGroup), "Should select tab 2")
            check(tabGroup.selectedWindow === tabWin2, "Selected tab should be tab 2")
            check(!AppDelegate.selectTab(at: 8, in: tabGroup), "Out-of-range tab index 8 should return false")
            check(tabGroup.selectedWindow === tabWin2, "Out-of-range tab switch must leave current tab unchanged")
        } else {
            check(false, "Tabbed windows should have a non-nil tabGroup")
        }
        tabWin1.close()
        tabWin2.close()
        tabWin3.close()

        if failures.isEmpty {
            print("All MDViewer self-tests passed!")
            return true
        } else {
            for failure in failures {
                fputs("FAIL: \(failure)\n", stderr)
            }
            return false
        }
    }
}
