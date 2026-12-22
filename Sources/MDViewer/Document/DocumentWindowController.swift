import AppKit
import Foundation
import WebKit

private extension NSToolbarItem.Identifier {
    static let fontPicker = NSToolbarItem.Identifier("MDViewer.Toolbar.FontPicker")
    static let themePicker = NSToolbarItem.Identifier("MDViewer.Toolbar.ThemePicker")
    static let zoomControls = NSToolbarItem.Identifier("MDViewer.Toolbar.ZoomControls")
}

private final class DropAwareWebView: WKWebView {
    var onFileURLsDropped: (([URL]) -> Void)?

    override init(frame: CGRect, configuration: WKWebViewConfiguration) {
        super.init(frame: frame, configuration: configuration)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        registerForDraggedTypes([.fileURL])
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        return extractMarkdownURLs(from: sender).isEmpty ? [] : .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        return extractMarkdownURLs(from: sender).isEmpty ? [] : .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = extractMarkdownURLs(from: sender)
        guard !urls.isEmpty else { return false }
        onFileURLsDropped?(urls)
        return true
    }

    private func extractMarkdownURLs(from info: NSDraggingInfo) -> [URL] {
        guard let objects = info.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] else {
            return []
        }
        let allowed = Set(["md", "markdown", "mdown", "mkd", "mkdn", "mdwn", "mdtxt", "mdtext", "txt"])
        return objects.filter { url in
            allowed.contains(url.pathExtension.lowercased())
        }
    }
}

final class DocumentWindowController: NSWindowController, NSToolbarDelegate, WKNavigationDelegate, NSSearchFieldDelegate {
    private let schemeHandler = LocalResourceSchemeHandler()
    private var webView: DropAwareWebView!

    private var fontPopup: NSPopUpButton!
    private var themePopup: NSPopUpButton!
    private var zoomSegmentedControl: NSSegmentedControl!

    // Inline find bar
    private var findBarContainer: NSView!
    private var findField: NSSearchField!
    private var findBarHeightConstraint: NSLayoutConstraint!
    private var isFindBarVisible = false

    private var pendingScrollY: Double?
    private var hasLoadedInitialHTML = false

    private var markdownDocument: MarkdownDocument? {
        document as? MarkdownDocument
    }

    init() {
        let initialRect = NSRect(x: 0, y: 0, width: 920, height: 740)
        let window = NSWindow(
            contentRect: initialRect,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.minSize = NSSize(width: 480, height: 320)
        window.titleVisibility = .visible
        window.toolbarStyle = .unifiedCompact
        window.tabbingMode = .preferred
        window.setFrameAutosaveName("MDViewerMainWindowFrame")
        if window.frame.origin == .zero {
            window.center()
        }

        super.init(window: window)

        setupToolbar()
        setupContentView()
        syncToolbarFromPreferences()
        applyWindowAppearance(for: Preferences.shared.currentTheme)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(preferencesDidChange),
            name: Preferences.didChangeNotification,
            object: nil
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    override func windowTitle(forDocumentDisplayName displayName: String) -> String {
        if let doc = markdownDocument, doc.isEmptyPlaceholder {
            return "MDViewer"
        }
        return displayName
    }

    // MARK: - Toolbar Setup

    private func setupToolbar() {
        let toolbar = NSToolbar(identifier: "MDViewer.MainToolbar")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.allowsUserCustomization = false
        toolbar.autosavesConfiguration = false
        toolbar.isVisible = true
        window?.toolbar = toolbar
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            .flexibleSpace,
            .fontPicker,
            .themePicker,
            .zoomControls
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar,
        itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch itemIdentifier {
        case .fontPicker:
            let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 158, height: 26), pullsDown: false)
            popup.controlSize = .small
            popup.bezelStyle = .texturedRounded
            popup.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
            popup.toolTip = "Monospace Font"
            popup.target = self
            popup.action = #selector(fontSelectionChanged(_:))
            populateFontMenu(popup)
            self.fontPopup = popup

            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "Font"
            item.view = popup
            return item

        case .themePicker:
            let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 178, height: 26), pullsDown: false)
            popup.controlSize = .small
            popup.bezelStyle = .texturedRounded
            popup.font = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
            popup.toolTip = "Color Theme"
            popup.target = self
            popup.action = #selector(themeSelectionChanged(_:))
            populateThemeMenu(popup)
            self.themePopup = popup

            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "Theme"
            item.view = popup
            return item

        case .zoomControls:
            let control = NSSegmentedControl(
                labels: ["−", "100%", "+"],
                trackingMode: .momentary,
                target: self,
                action: #selector(zoomSegmentClicked(_:))
            )
            control.controlSize = .small
            control.segmentStyle = .texturedRounded
            control.setWidth(28, forSegment: 0)
            control.setWidth(52, forSegment: 1)
            control.setWidth(28, forSegment: 2)
            control.setToolTip("Zoom Out (−10%)  ⌘-", forSegment: 0)
            control.setToolTip("Reset Zoom (100%)  ⌘0", forSegment: 1)
            control.setToolTip("Zoom In (+10%)  ⌘+", forSegment: 2)
            self.zoomSegmentedControl = control

            let item = NSToolbarItem(itemIdentifier: itemIdentifier)
            item.label = "Zoom"
            item.view = control
            return item

        default:
            return nil
        }
    }

    private func populateFontMenu(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        let menu = NSMenu()
        menu.autoenablesItems = false
        for family in MonospaceFontCatalog.shared.fontFamilies {
            let item = NSMenuItem(title: family, action: nil, keyEquivalent: "")
            item.representedObject = family
            if let previewFont = MonospaceFontCatalog.shared.previewFont(for: family, size: 12) {
                item.attributedTitle = NSAttributedString(
                    string: family,
                    attributes: [.font: previewFont]
                )
            }
            menu.addItem(item)
        }
        popup.menu = menu
    }

    private func populateThemeMenu(_ popup: NSPopUpButton) {
        popup.removeAllItems()
        let menu = NSMenu()
        menu.autoenablesItems = false

        let catalog = ThemeCatalog.shared

        if !catalog.terminalThemes.isEmpty {
            let header = NSMenuItem(title: "Terminal.app", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)
            for theme in catalog.terminalThemes {
                menu.addItem(makeThemeMenuItem(theme))
            }
            menu.addItem(.separator())
        }

        let lightHeader = NSMenuItem(title: "Curated Light", action: nil, keyEquivalent: "")
        lightHeader.isEnabled = false
        menu.addItem(lightHeader)
        for theme in catalog.curatedLightThemes {
            menu.addItem(makeThemeMenuItem(theme))
        }

        menu.addItem(.separator())

        let darkHeader = NSMenuItem(title: "Curated Dark", action: nil, keyEquivalent: "")
        darkHeader.isEnabled = false
        menu.addItem(darkHeader)
        for theme in catalog.curatedDarkThemes {
            menu.addItem(makeThemeMenuItem(theme))
        }

        popup.menu = menu
    }

    private func makeThemeMenuItem(_ theme: Theme) -> NSMenuItem {
        let item = NSMenuItem(title: theme.displayTitle, action: nil, keyEquivalent: "")
        item.representedObject = theme.id
        item.image = makeColorSwatchImage(bgHex: theme.background, fgHex: theme.text, borderHex: theme.border)
        return item
    }

    private func makeColorSwatchImage(bgHex: String, fgHex: String, borderHex: String) -> NSImage {
        let size = NSSize(width: 14, height: 14)
        let image = NSImage(size: size)
        image.lockFocus()

        let rect = NSRect(origin: .zero, size: size).insetBy(dx: 0.75, dy: 0.75)
        let path = NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3)

        (NSColor(hex: bgHex) ?? .windowBackgroundColor).setFill()
        path.fill()

        // Small accent dot representing foreground text color
        let dotRect = NSRect(x: 4.5, y: 4.5, width: 5, height: 5)
        let dotPath = NSBezierPath(ovalIn: dotRect)
        (NSColor(hex: fgHex) ?? .textColor).setFill()
        dotPath.fill()

        (NSColor(hex: borderHex) ?? .separatorColor).setStroke()
        path.lineWidth = 1.0
        path.stroke()

        image.unlockFocus()
        return image
    }

    // MARK: - Content View & Find Bar

    private func setupContentView() {
        guard let contentView = window?.contentView else { return }

        let config = WKWebViewConfiguration()
        config.setURLSchemeHandler(schemeHandler, forURLScheme: LocalResourceSchemeHandler.scheme)
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = DropAwareWebView(frame: .zero, configuration: config)
        webView.translatesAutoresizingMaskIntoConstraints = false
        webView.navigationDelegate = self
        webView.setValue(false, forKey: "drawsBackground")
        webView.onFileURLsDropped = { [weak self] urls in
            self?.openDroppedFiles(urls)
        }
        self.webView = webView

        // Compact Find bar (hidden until Cmd+F)
        let findBar = NSView()
        findBar.translatesAutoresizingMaskIntoConstraints = false
        findBar.wantsLayer = true
        self.findBarContainer = findBar

        let separator = NSBox()
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.boxType = .separator

        let searchField = NSSearchField()
        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.controlSize = .small
        searchField.placeholderString = "Find in document…"
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(findNext(_:))
        self.findField = searchField

        let prevButton = NSButton(title: "‹", target: self, action: #selector(findPrevious(_:)))
        prevButton.translatesAutoresizingMaskIntoConstraints = false
        prevButton.bezelStyle = .rounded
        prevButton.controlSize = .small

        let nextButton = NSButton(title: "›", target: self, action: #selector(findNext(_:)))
        nextButton.translatesAutoresizingMaskIntoConstraints = false
        nextButton.bezelStyle = .rounded
        nextButton.controlSize = .small

        let closeButton = NSButton(title: "Done", target: self, action: #selector(hideFindBar(_:)))
        closeButton.translatesAutoresizingMaskIntoConstraints = false
        closeButton.bezelStyle = .rounded
        closeButton.controlSize = .small

        findBar.addSubview(separator)
        findBar.addSubview(searchField)
        findBar.addSubview(prevButton)
        findBar.addSubview(nextButton)
        findBar.addSubview(closeButton)

        contentView.addSubview(webView)
        contentView.addSubview(findBar)

        let heightConstraint = findBar.heightAnchor.constraint(equalToConstant: 0)
        self.findBarHeightConstraint = heightConstraint
        findBar.isHidden = true

        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: contentView.topAnchor),
            webView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: findBar.topAnchor),

            findBar.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            findBar.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            findBar.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            heightConstraint,

            separator.topAnchor.constraint(equalTo: findBar.topAnchor),
            separator.leadingAnchor.constraint(equalTo: findBar.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: findBar.trailingAnchor),

            searchField.leadingAnchor.constraint(equalTo: findBar.leadingAnchor, constant: 12),
            searchField.centerYAnchor.constraint(equalTo: findBar.centerYAnchor),
            searchField.widthAnchor.constraint(greaterThanOrEqualToConstant: 220),

            prevButton.leadingAnchor.constraint(equalTo: searchField.trailingAnchor, constant: 6),
            prevButton.centerYAnchor.constraint(equalTo: findBar.centerYAnchor),

            nextButton.leadingAnchor.constraint(equalTo: prevButton.trailingAnchor, constant: 4),
            nextButton.centerYAnchor.constraint(equalTo: findBar.centerYAnchor),

            closeButton.leadingAnchor.constraint(greaterThanOrEqualTo: nextButton.trailingAnchor, constant: 8),
            closeButton.trailingAnchor.constraint(equalTo: findBar.trailingAnchor, constant: -12),
            closeButton.centerYAnchor.constraint(equalTo: findBar.centerYAnchor)
        ])
    }

    // MARK: - Rendering & Live Appearance Sync

    func reloadContent(preserveScroll: Bool) {
        schemeHandler.baseDirectoryURL = markdownDocument?.fileURL?.deletingLastPathComponent()

        let renderNow: (Double?) -> Void = { [weak self] savedScrollY in
            guard let self else { return }
            self.pendingScrollY = savedScrollY
            let prefs = Preferences.shared
            let theme = prefs.currentTheme
            let fontStack = prefs.currentCSSFontStack

            let html: String
            if let markdown = self.markdownDocument?.markdownText {
                html = MarkdownRenderer.renderDocument(markdown: markdown, theme: theme, fontStack: fontStack)
            } else {
                html = MarkdownRenderer.renderEmptyState(theme: theme, fontStack: fontStack)
            }

            self.webView.pageZoom = CGFloat(prefs.zoomPercent) / 100.0
            self.webView.loadHTMLString(html, baseURL: URL(string: "\(LocalResourceSchemeHandler.scheme)://doc/"))
        }

        if preserveScroll && hasLoadedInitialHTML {
            webView.evaluateJavaScript("window.scrollY || 0") { value, _ in
                let y = (value as? NSNumber)?.doubleValue
                renderNow(y)
            }
        } else {
            renderNow(nil)
        }
    }

    private func applyAppearanceInPlace() {
        let prefs = Preferences.shared
        let theme = prefs.currentTheme
        applyWindowAppearance(for: theme)
        webView.pageZoom = CGFloat(prefs.zoomPercent) / 100.0

        guard hasLoadedInitialHTML else { return }
        guard let jsonData = try? JSONSerialization.data(withJSONObject: theme.cssVariablesMap()),
              let varsJSON = String(data: jsonData, encoding: .utf8) else {
            return
        }

        let fontJSON: String = {
            guard let data = try? JSONSerialization.data(withJSONObject: [prefs.currentCSSFontStack]),
                  let arr = String(data: data, encoding: .utf8) else {
                return "\"monospace\""
            }
            return String(arr.dropFirst().dropLast())
        }()

        let js = "window.__mdViewerApplyAppearance && window.__mdViewerApplyAppearance(\(varsJSON), \(fontJSON), \(theme.isDark ? "true" : "false"));"
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    private func applyWindowAppearance(for theme: Theme) {
        window?.appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
        window?.backgroundColor = theme.backgroundNSColor
    }

    private func syncToolbarFromPreferences() {
        let prefs = Preferences.shared

        if let fontPopup {
            if let item = fontPopup.menu?.items.first(where: { ($0.representedObject as? String) == prefs.fontFamily }) {
                fontPopup.select(item)
            }
        }

        if let themePopup {
            if let item = themePopup.menu?.items.first(where: { ($0.representedObject as? String) == prefs.themeID }) {
                themePopup.select(item)
            }
        }

        if let zoomSegmentedControl {
            zoomSegmentedControl.setLabel("\(prefs.zoomPercent)%", forSegment: 1)
            zoomSegmentedControl.setEnabled(prefs.zoomPercent > Preferences.minZoomPercent, forSegment: 0)
            zoomSegmentedControl.setEnabled(prefs.zoomPercent < Preferences.maxZoomPercent, forSegment: 2)
        }
    }

    @objc private func preferencesDidChange() {
        syncToolbarFromPreferences()
        applyAppearanceInPlace()
    }

    // MARK: - Toolbar Actions

    @objc private func fontSelectionChanged(_ sender: NSPopUpButton) {
        guard let family = sender.selectedItem?.representedObject as? String else { return }
        Preferences.shared.fontFamily = family
    }

    @objc private func themeSelectionChanged(_ sender: NSPopUpButton) {
        guard let themeID = sender.selectedItem?.representedObject as? String else { return }
        Preferences.shared.themeID = themeID
    }

    @objc private func zoomSegmentClicked(_ sender: NSSegmentedControl) {
        switch sender.selectedSegment {
        case 0:
            Preferences.shared.zoomOut()
        case 1:
            Preferences.shared.resetZoom()
        case 2:
            Preferences.shared.zoomIn()
        default:
            break
        }
    }

    // MARK: - Menu Actions

    @objc func zoomIn(_ sender: Any?) {
        Preferences.shared.zoomIn()
    }

    @objc func zoomOut(_ sender: Any?) {
        Preferences.shared.zoomOut()
    }

    @objc func resetZoom(_ sender: Any?) {
        Preferences.shared.resetZoom()
    }

    @objc func reloadDocument(_ sender: Any?) {
        markdownDocument?.reloadFromDisk()
    }

    @objc func printDocument(_ sender: Any?) {
        let printInfo = NSPrintInfo.shared
        let op = webView.printOperation(with: printInfo)
        if let window {
            op.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
        }
    }

    @objc func showFindBar(_ sender: Any?) {
        isFindBarVisible = true
        findBarContainer.isHidden = false
        findBarHeightConstraint.constant = 36
        window?.makeFirstResponder(findField)
        findField.selectText(nil)
    }

    @objc func hideFindBar(_ sender: Any?) {
        isFindBarVisible = false
        findBarHeightConstraint.constant = 0
        findBarContainer.isHidden = true
        window?.makeFirstResponder(webView)
    }

    @objc func findNext(_ sender: Any?) {
        performFind(backwards: false)
    }

    @objc func findPrevious(_ sender: Any?) {
        performFind(backwards: true)
    }

    private func performFind(backwards: Bool) {
        let query = findField.stringValue
        guard !query.isEmpty else { return }
        let config = WKFindConfiguration()
        config.backwards = backwards
        config.caseSensitive = false
        config.wraps = true
        webView.find(query, configuration: config) { _ in }
    }

    func controlTextDidChange(_ obj: Notification) {
        if (obj.object as? NSSearchField) === findField {
            performFind(backwards: false)
        }
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            hideFindBar(nil)
            return true
        }
        return false
    }

    // MARK: - Drag & Drop

    private func openDroppedFiles(_ urls: [URL]) {
        let placeholderToClose = (markdownDocument?.isEmptyPlaceholder == true) ? markdownDocument : nil
        for url in urls {
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in }
        }
        if let placeholderToClose {
            placeholderToClose.close()
        }
    }

    // MARK: - WKNavigationDelegate

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        hasLoadedInitialHTML = true
        webView.pageZoom = CGFloat(Preferences.shared.zoomPercent) / 100.0
        if let scrollY = pendingScrollY {
            pendingScrollY = nil
            webView.evaluateJavaScript("window.scrollTo(0, \(scrollY));", completionHandler: nil)
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard navigationAction.navigationType == .linkActivated,
              let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }

        // In-page anchor link (#section)
        if url.scheme == LocalResourceSchemeHandler.scheme, let fragment = url.fragment, !fragment.isEmpty {
            let escaped = fragment
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "'", with: "\\'")
            webView.evaluateJavaScript("document.getElementById('\(escaped)')?.scrollIntoView({ behavior: 'smooth' });", completionHandler: nil)
            decisionHandler(.cancel)
            return
        }

        // Relative link inside the Markdown document
        if url.scheme == LocalResourceSchemeHandler.scheme,
           let baseDir = markdownDocument?.fileURL?.deletingLastPathComponent() {
            let rawPath = url.path.removingPercentEncoding ?? url.path
            let trimmed = rawPath.hasPrefix("/") ? String(rawPath.dropFirst()) : rawPath
            let targetURL = baseDir.appendingPathComponent(trimmed).standardizedFileURL

            let markdownExts = Set(["md", "markdown", "mdown", "mkd", "mkdn", "mdwn"])
            if markdownExts.contains(targetURL.pathExtension.lowercased()),
               FileManager.default.fileExists(atPath: targetURL.path) {
                NSDocumentController.shared.openDocument(withContentsOf: targetURL, display: true) { _, _, _ in }
            } else if FileManager.default.fileExists(atPath: targetURL.path) {
                NSWorkspace.shared.open(targetURL)
            }
            decisionHandler(.cancel)
            return
        }

        // External web / mailto links open in the default browser
        if let scheme = url.scheme?.lowercased(), ["http", "https", "mailto"].contains(scheme) {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.cancel)
    }
}
