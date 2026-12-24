import AppKit
import Foundation
import UniformTypeIdentifiers

final class MarkdownDocumentController: NSDocumentController {
    override func openDocument(
        withContentsOf url: URL,
        display displayDocument: Bool,
        completionHandler: @escaping (NSDocument?, Bool, Error?) -> Void
    ) {
        let emptyPlaceholders = documents.compactMap { $0 as? MarkdownDocument }.filter { $0.isEmptyPlaceholder }
        super.openDocument(withContentsOf: url, display: displayDocument) { doc, alreadyOpen, error in
            if doc != nil {
                for placeholder in emptyPlaceholders {
                    placeholder.close()
                }
            }
            completionHandler(doc, alreadyOpen, error)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var documentController: MarkdownDocumentController?

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Install custom NSDocumentController before AppKit instantiates the default one.
        documentController = MarkdownDocumentController()
        buildMainMenu()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak self] in
            if NSDocumentController.shared.documents.isEmpty {
                self?.openWelcomeWindow()
            }
        }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openWelcomeWindow()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    private func openWelcomeWindow() {
        let placeholder = MarkdownDocument()
        NSDocumentController.shared.addDocument(placeholder)
        placeholder.makeWindowControllers()
        placeholder.showWindows()
    }

    // MARK: - Tab Switching (⌘1..⌘9)

    @discardableResult
    static func selectTab(at index: Int, in tabGroup: NSWindowTabGroup) -> Bool {
        let tabs = tabGroup.windows
        guard index >= 0, index < tabs.count else {
            return false
        }
        let target = tabs[index]
        tabGroup.selectedWindow = target
        target.makeKeyAndOrderFront(nil)
        return true
    }

    @objc func selectTab(_ sender: NSMenuItem) {
        guard let activeWindow = NSApp.keyWindow ?? NSApp.mainWindow,
              let tabGroup = activeWindow.tabGroup else {
            return
        }
        Self.selectTab(at: sender.tag, in: tabGroup)
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(selectTab(_:)) {
            let index = menuItem.tag
            guard let activeWindow = NSApp.keyWindow ?? NSApp.mainWindow,
                  let tabGroup = activeWindow.tabGroup,
                  index >= 0,
                  index < tabGroup.windows.count else {
                menuItem.title = "Tab \(index + 1)"
                menuItem.state = .off
                return false
            }
            let tabWindow = tabGroup.windows[index]
            let title = tabWindow.title
            menuItem.title = title.isEmpty ? "Tab \(index + 1)" : "Tab \(index + 1) — \(title)"
            menuItem.state = (tabGroup.selectedWindow === tabWindow) ? .on : .off
            return true
        }
        return true
    }

    // MARK: - Default Handler Registration for Finder

    @objc func setAsDefaultMarkdownViewer(_ sender: Any?) {
        let bundleURL = Bundle.main.bundleURL
        guard bundleURL.pathExtension.lowercased() == "app" else {
            let alert = NSAlert()
            alert.messageText = "Run from MDViewer.app"
            alert.informativeText = "To register as Finder's default Markdown viewer, launch MDViewer from the packaged MDViewer.app bundle (for example in /Applications/MDViewer.app)."
            alert.runModal()
            return
        }

        var targetTypes: [UTType] = []
        if let mdType = UTType("net.daringfireball.markdown") {
            targetTypes.append(mdType)
        }
        if let extType = UTType(filenameExtension: "md"), !targetTypes.contains(extType) {
            targetTypes.append(extType)
        }
        if let markdownExtType = UTType(filenameExtension: "markdown"), !targetTypes.contains(markdownExtType) {
            targetTypes.append(markdownExtType)
        }

        guard !targetTypes.isEmpty else { return }

        let group = DispatchGroup()
        var firstError: Error?

        for utType in targetTypes {
            group.enter()
            NSWorkspace.shared.setDefaultApplication(at: bundleURL, toOpen: utType) { error in
                if let error, firstError == nil {
                    firstError = error
                }
                group.leave()
            }
        }

        group.notify(queue: .main) {
            let alert = NSAlert()
            if let error = firstError {
                alert.alertStyle = .warning
                alert.messageText = "Could Not Update Default Handler"
                alert.informativeText = error.localizedDescription
            } else {
                alert.alertStyle = .informational
                alert.messageText = "MDViewer Is Now Your Default Markdown Viewer"
                alert.informativeText = "Clicking .md and .markdown files in Finder will now open them automatically in MDViewer."
            }
            alert.runModal()
        }
    }

    // MARK: - Main Menu Construction

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu(title: "MDViewer")
        appMenu.addItem(withTitle: "About MDViewer", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())

        let defaultHandlerItem = NSMenuItem(
            title: "Set as Default for .md Files…",
            action: #selector(setAsDefaultMarkdownViewer(_:)),
            keyEquivalent: ""
        )
        defaultHandlerItem.target = self
        appMenu.addItem(defaultHandlerItem)

        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide MDViewer", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        let hideOthers = appMenu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
        hideOthers.keyEquivalentModifierMask = [.command, .option]
        appMenu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit MDViewer", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        // File menu
        let fileMenuItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        fileMenu.addItem(withTitle: "Open…", action: #selector(NSDocumentController.openDocument(_:)), keyEquivalent: "o")

        let recentMenuItem = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        let recentMenu = NSMenu(title: "Open Recent")
        recentMenu.perform(Selector(("_setMenuName:")), with: "NSRecentDocumentsMenu")
        recentMenu.addItem(withTitle: "Clear Menu", action: #selector(NSDocumentController.clearRecentDocuments(_:)), keyEquivalent: "")
        recentMenuItem.submenu = recentMenu
        fileMenu.addItem(recentMenuItem)

        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileMenu.addItem(withTitle: "Reload File", action: #selector(DocumentWindowController.reloadDocument(_:)), keyEquivalent: "r")
        fileMenu.addItem(.separator())
        fileMenu.addItem(withTitle: "Print…", action: #selector(DocumentWindowController.printDocument(_:)), keyEquivalent: "p")
        fileMenuItem.submenu = fileMenu
        mainMenu.addItem(fileMenuItem)

        // Edit menu
        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Find…", action: #selector(DocumentWindowController.showFindBar(_:)), keyEquivalent: "f")
        editMenu.addItem(withTitle: "Find Next", action: #selector(DocumentWindowController.findNext(_:)), keyEquivalent: "g")
        let findPrev = editMenu.addItem(withTitle: "Find Previous", action: #selector(DocumentWindowController.findPrevious(_:)), keyEquivalent: "g")
        findPrev.keyEquivalentModifierMask = [.command, .shift]
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        // View menu
        let viewMenuItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Zoom In (+10%)", action: #selector(DocumentWindowController.zoomIn(_:)), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "Zoom Out (−10%)", action: #selector(DocumentWindowController.zoomOut(_:)), keyEquivalent: "-")
        viewMenu.addItem(withTitle: "Reset Zoom (100%)", action: #selector(DocumentWindowController.resetZoom(_:)), keyEquivalent: "0")
        viewMenu.addItem(.separator())
        let fullScreen = viewMenu.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fullScreen.keyEquivalentModifierMask = [.command, .control]
        viewMenuItem.submenu = viewMenu
        mainMenu.addItem(viewMenuItem)

        // Window menu
        let windowMenuItem = NSMenuItem()
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowMenu.addItem(.separator())

        let selectTabMenuItem = NSMenuItem(title: "Select Tab", action: nil, keyEquivalent: "")
        let selectTabMenu = NSMenu(title: "Select Tab")
        for tabIndex in 0..<9 {
            let item = NSMenuItem(
                title: "Tab \(tabIndex + 1)",
                action: #selector(selectTab(_:)),
                keyEquivalent: "\(tabIndex + 1)"
            )
            item.keyEquivalentModifierMask = [.command]
            item.tag = tabIndex
            item.target = self
            selectTabMenu.addItem(item)
        }
        selectTabMenuItem.submenu = selectTabMenu
        windowMenu.addItem(selectTabMenuItem)

        windowMenu.addItem(.separator())
        windowMenu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        windowMenuItem.submenu = windowMenu
        mainMenu.addItem(windowMenuItem)
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }
}
