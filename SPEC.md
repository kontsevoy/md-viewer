# MDViewer — Application Specification & Rebuild Guide

> **How to use this file:** Drop `SPEC.md` into an empty directory in a fresh AI coding session and prompt:
> *"Read `SPEC.md` and build the application exactly as specified, then run every check in the Verification section."*

---

## 1. Overview & Goals

Build **MDViewer**, a lightweight, native macOS desktop Markdown (`.md`) viewer written in Swift and AppKit, packaged as a standalone `.app` bundle (`MDViewer.app`).

### Core Principles
- **Minimal UI, maximum reading area:** No sidebar, no status bar, no formatting chrome — just a clean document canvas and an always-visible compact toolbar.
- **Native & fast:** Swift + AppKit + Apple's built-in `WKWebView` + native C `cmark-gfm` parser. Zero Electron, zero Node.js, zero external CDN/network requests at runtime.
- **Zero full-Xcode requirement:** Must build cleanly using Swift Package Manager (`swift build`) with only macOS Command Line Tools installed, plus a shell script that assembles and signs `dist/MDViewer.app`.
- **Non-sandboxed local app:** Explicitly non-sandboxed so it can read macOS `Terminal.app` color profiles directly from `~/Library/Preferences/com.apple.Terminal.plist`.

---

## 2. Tech Stack & Packaging

- **Target platform:** macOS 13.0+ (Apple Silicon / arm64 native).
- **Language:** Swift (SwiftPM `swift-tools-version: 6.0`, target `.swiftLanguageMode(.v5)`).
- **Frameworks:** `AppKit`, `WebKit`, `UniformTypeIdentifiers`, `Foundation`.
- **Dependency:** `https://github.com/apple/swift-cmark.git` (`branch: "gfm"`), linking products `cmark-gfm` and `cmark-gfm-extensions`.
- **Bundle identifier:** `com.local.md-viewer`
- **App bundle script (`scripts/build-app.sh`):**
  - Accepts build configuration (`release` default) and optional `--install` flag.
  - Runs `swift build -c <config>`, assembles `dist/MDViewer.app/Contents/{MacOS/MDViewer,Info.plist,Resources/AppIcon.icns}`, and ad-hoc signs with `codesign --force --deep --sign -`.
  - When `--install` is passed, copies to `/Applications/MDViewer.app`, re-signs, and registers with Launch Services via `/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f`.
- **App icon (`Resources/AppIcon.icns`):** Clean dark rounded macOS squircle icon with a crisp monospace `#md` emblem (generated via CoreGraphics + `iconutil` at all standard 16–1024px sizes).

---

## 3. User Interface & Behavior

### 3.1 Window & Always-Visible Toolbar
- Standard resizable macOS window (`minSize: 480×320`, default `920×740`), `titleVisibility = .visible`, `toolbarStyle = .unifiedCompact`, `tabbingMode = .preferred`.
- Window title shows the document filename (plus macOS proxy icon via `NSDocument`), or `"MDViewer"` on the empty welcome window.
- `NSToolbar` is **always visible** (`isVisible = true`, `allowsUserCustomization = false`, `autosavesConfiguration = false`, `displayMode = .iconOnly`). Do not include a "Hide Toolbar" menu item.
- Toolbar items (right-aligned via leading `.flexibleSpace`):
  1. **Monospace Font Picker (`NSPopUpButton`, ~158pt, `.small`, `.texturedRounded`)**
     - Lists **only monospace fonts** installed on the system, sorted alphabetically, with each menu item rendered using a 12pt preview of that font.
  2. **Color Theme Picker (`NSPopUpButton`, ~178pt, `.small`, `.texturedRounded`)**
     - Grouped with disabled section headers and separators:
       1. `Terminal.app` (if profiles exist, with the user's default profile first and labeled `"<Name> (Terminal Default)"`)
       2. `Curated Light`
       3. `Curated Dark`
     - Each theme menu item includes a 14×14 rounded-square color swatch icon showing its background fill, border stroke, and a center dot in its text color.
  3. **Zoom Controls (`NSSegmentedControl`, momentary, `.small`, `.texturedRounded`, 3 segments)**
     - Segment 0 (`−`, 28pt): Zoom out −10% (disabled at 50%).
     - Segment 1 (`100%`, 52pt): Displays current integer zoom percentage; clicking immediately resets zoom to `100%`.
     - Segment 2 (`+`, 28pt): Zoom in +10% (disabled at 300%).
- Window `appearance` (`.darkAqua` vs `.aqua`) and `window.backgroundColor` update dynamically to match the active theme so the toolbar and resize borders harmonize seamlessly.

### 3.2 Empty / Welcome State
- When launched with no file (or when clicking the Dock icon with no visible windows), display a clean themed drop window:
  - `# MDViewer`
  - `Drop a Markdown file here or press ⌘O to open one.`
- Opening a real `.md` file automatically closes any open empty placeholder document.

### 3.3 Keyboard Shortcuts & Menu Bar
- **MDViewer menu:** About MDViewer, **Set as Default for .md Files…**, Hide (`⌘H`), Hide Others (`⌥⌘H`), Show All, Quit (`⌘Q`).
- **File menu:** Open… (`⌘O`), Open Recent (wired to `NSRecentDocumentsMenu` + Clear Menu), Close Window (`⌘W`), Reload File (`⌘R`), Print… (`⌘P`).
- **Edit menu:** Copy (`⌘C`), Select All (`⌘A`), Find… (`⌘F`), Find Next (`⌘G`), Find Previous (`⇧⌘G`).
- **View menu:** Zoom In (+10%) (`⌘+`), Zoom Out (−10%) (`⌘-`), Reset Zoom (100%) (`⌘0`), Enter Full Screen (`⌃⌘F`).
- **Window menu:** Minimize (`⌘M`), Zoom, **Select Tab** submenu (`Tab 1` `⌘1` … `Tab 9` `⌘9` dynamically showing open tab titles, marking the active tab, and disabling out-of-range slots), Bring All to Front (wired to `NSApp.windowsMenu`).

### 3.4 Inline Find Bar (`⌘F`)
- Hidden by default (0pt height) so it takes zero space until invoked.
- Pin a compact 36pt bar at the bottom of the window with an `NSSearchField`, previous (`‹`), next (`›`), and `Done` buttons.
- Uses `WKWebView.find(_:configuration:)` (case-insensitive, wrapping). Dismisses cleanly on `Esc` or `Done`.

### 3.5 Persistence (`UserDefaults`)
All settings survive restarts and synchronize immediately across all open windows via `NotificationCenter` (`MDViewerPreferencesDidChange`):
- `MDViewer.zoomPercent` (`Int`): default `100`, step `10`, clamped `50...300` (snapped to multiples of 10 so there is zero floating-point drift).
- `MDViewer.fontFamily` (`String`): default `"SF Mono"` (fallback `"Menlo"`), re-validated against installed monospace fonts on launch.
- `MDViewer.themeID` (`String`): `"terminal:<ProfileName>"` or `"builtin:<slug>"`; defaults to the user's active `Terminal.app` default profile if available, else Flexoki Dark/Light matching system appearance.
- Window size & position: `window.setFrameAutosaveName("MDViewerMainWindowFrame")`.
- Recent documents: managed natively by `NSDocumentController`.

---

## 4. Document Handling, Live Reload & Finder Integration

### 4.1 Read-Only `NSDocument` + Live File Watching
- `MarkdownDocument` (`@objc(MDViewerMarkdownDocument)`):
  - Read-only (`autosavesInPlace = false`, `isDocumentEdited = false`).
  - Decodes UTF-8 with graceful fallbacks to UTF-16 and ISO-Latin-1.
  - Watches `fileURL` via `DispatchSource.makeFileSystemObjectSource` (`O_EVTONLY`, events `[.write, .rename, .delete, .extend, .attrib]`) with a ~120ms debounce.
  - Handles atomic save-by-replace editors (Vim, VS Code, macOS editors) by re-attaching the file watcher on `.rename` / `.delete`.
  - Reloads the document while preserving the user's current `window.scrollY`.
- Drag-and-drop: `DropAwareWebView` subclass of `WKWebView` accepts dropped `.md`, `.markdown`, `.mdown`, `.mkd`, `.mkdn`, `.mdwn`, `.mdtxt`, `.mdtext`, and `.txt` file URLs.

### 4.2 Finder `.md` File Association
- `Resources/Info.plist`:
  - Declares `CFBundleDocumentTypes` with `CFBundleTypeRole = Viewer`, `LSHandlerRank = Default`, `NSDocumentClass = MDViewerMarkdownDocument`, `LSItemContentTypes = [net.daringfireball.markdown]`, and extensions `md`, `markdown`, `mdown`, `mkd`, `mkdn`, `mdwn`, `mdtxt`, `mdtext`.
  - Declares `UTImportedTypeDeclarations` for `net.daringfireball.markdown` conforming to `public.plain-text` with MIME types `text/markdown`, `text/x-markdown`.
- **Set as Default for .md Files…** menu action:
  - Verifies the app is running from a `.app` bundle, then calls `NSWorkspace.shared.setDefaultApplication(at: Bundle.main.bundleURL, toOpen:)` for `net.daringfireball.markdown` and the UTTypes for `.md` and `.markdown`, showing a confirmation or warning `NSAlert`.

---

## 5. Markdown Rendering (`WKWebView`)

- **Parser:** `cmark-gfm` with `CMARK_OPT_DEFAULT | CMARK_OPT_UNSAFE | CMARK_OPT_STRIKETHROUGH_DOUBLE_TILDE` and registered extensions: `table`, `strikethrough`, `autolink`, `tasklist`, `tagfilter`.
- **Post-processing:**
  1. **Heading anchor IDs:** Add GitHub-style deduplicated `id="<slug>"` attributes to `<h1>`–`<h6>`.
  2. **Relative images:** Rewrite non-external `<img src="...">` paths to `mdlocal://doc/<percent-encoded-path>` (or `mdlocal://abs/...` for leading `/`).
  3. **Offline syntax highlighting (`SyntaxHighlighter.swift`):** Highlight `<pre><code class="language-...">` blocks in Swift using semantic token spans (`.tok-keyword`, `.tok-string`, `.tok-number`, `.tok-comment`, `.tok-type`, `.tok-function`, `.tok-operator`), including dedicated JSON and diff/patch handlers and full HTML entity escaping.
- **Custom URL Scheme (`LocalResourceSchemeHandler`):** Per-window `WKURLSchemeHandler` registered on `"mdlocal"` resolving relative paths safely against the document's parent directory and inferring MIME types via `UTType(filenameExtension:)`.
- **Link navigation policy (`WKNavigationDelegate`):**
  - `#fragment` links on `mdlocal://`: smooth in-page `scrollIntoView`.
  - Relative `.md` links: open directly in MDViewer via `NSDocumentController.shared.openDocument(withContentsOf:display:)`.
  - Other existing relative files: open via `NSWorkspace.shared.open`.
  - External `http://`, `https://`, `mailto:` links: open in the user's default browser via `NSWorkspace.shared.open`.
- **Zero-flicker appearance updates:**
  - All colors and typography bind to CSS custom properties (`--bg`, `--surface`, `--surface-alt`, `--border`, `--fg`, `--fg-muted`, `--heading`, `--bold`, `--link`, `--selection-bg`, `--selection-fg`, `--font-family`, `--syntax-*`).
  - Changing theme or font invokes an inline JS helper `window.__mdViewerApplyAppearance(vars, fontStack, isDark)` in place without reloading HTML or resetting scroll.
  - Changing zoom updates `webView.pageZoom = CGFloat(zoomPercent) / 100.0`.
- **Typography & CSS (`DocumentStyles.swift`):**
  - 100% monospace layout (`font-size: 14px`, `line-height: 1.65`), centered `max-width: 96ch`, responsive padding, clear heading hierarchy with subtle bottom borders on `h1`/`h2`, styled GFM tables with alternating row shading, accent-colored task checkboxes, bordered code blocks, left-bordered blockquotes, `max-width: 100%` images, and `@media print` rules.

---

## 6. Themes & Monospace Font Discovery

### 6.1 Monospace-Only Font Catalog (`MonospaceFontCatalog.swift`)
- Always includes `"SF Mono"` (previewed via `NSFont.monospacedSystemFont(ofSize:weight:)`; CSS stack `ui-monospace, "SF Mono", Menlo, monospace`).
- Scans `NSFontManager.shared.availableFontFamilies` (excluding dot-prefixed internal families) and inspects family members (`availableMembers(ofFontFamily:)`), including a family **only** if a face has `fontDescriptor.symbolicTraits.contains(.monoSpace)` or `NSFontManager.shared.traits(of:).contains(.fixedPitchFontMask)`.

### 6.2 Terminal.app Theme Loader (`TerminalThemeLoader.swift`)
- Reads `~/Library/Preferences/com.apple.Terminal.plist` → `Window Settings` dictionary, plus `Default Window Settings` (fallback `Startup Window Settings`) to mark the default profile.
- Decodes archived `NSColor` data (`NSKeyedUnarchiver.unarchivedObject(ofClass:from:)` with a non-secure-coding fallback) for `BackgroundColor`, `TextColor`, `TextBoldColor`, `SelectionColor`, and `ANSI*Color`.
- Composites translucent Terminal backgrounds over a dark/light backdrop, detects `isDark` via relative luminance (`< 0.35`), derives `surface`, `surfaceAlt`, `border`, and `textMuted` via sRGB blending, and ensures readable contrast (`>= 3.2`) for links and syntax tokens.

### 6.3 Curated Open-Source Palettes (`CuratedThemes.swift`)
- **Curated Light (10):** Flexoki Light, Catppuccin Latte, Solarized Light, Gruvbox Light, Rosé Pine Dawn, Tokyo Night Day, Nord Light, One Light, Everforest Light, Kanagawa Lotus.
- **Curated Dark (15):** Flexoki Dark, Catppuccin Mocha, Catppuccin Macchiato, Catppuccin Frappé, Solarized Dark, Gruvbox Dark, Rosé Pine, Rosé Pine Moon, Tokyo Night, Tokyo Night Storm, Nord, Dracula, One Dark, Everforest Dark, Kanagawa Wave.

---

## 7. Project Structure

```text
md-viewer/
├── .gitignore
├── Package.swift
├── Package.resolved
├── README.md
├── SPEC.md
├── Resources/
│   ├── AppIcon.icns
│   └── Info.plist
├── scripts/
│   └── build-app.sh
└── Sources/MDViewer/
    ├── App/
    │   ├── AppDelegate.swift
    │   ├── MDViewerApp.swift
    │   ├── Preferences.swift
    │   └── SelfTest.swift
    ├── Document/
    │   ├── DocumentWindowController.swift
    │   └── MarkdownDocument.swift
    ├── Rendering/
    │   ├── DocumentStyles.swift
    │   ├── LocalResourceSchemeHandler.swift
    │   ├── MarkdownRenderer.swift
    │   └── SyntaxHighlighter.swift
    └── Themes/
        ├── CuratedThemes.swift
        ├── MonospaceFontCatalog.swift
        ├── TerminalThemeLoader.swift
        └── Theme.swift
```

---

## 8. Key Decisions & Hard-Won Pitfalls (Do Not Regress)

1. **Never set `self.document = document` inside `DocumentWindowController.init`:**
   - AppKit's `NSDocument.addWindowController(_:)` skips adding a window controller to its internal `windowControllers` array if `controller.document === self`. If you set `self.document` inside `init`, ARC immediately deallocates the `DocumentWindowController`, `NSWindow`, and `WKWebView` before `showWindows()` runs, leaving the app with zero visible windows.
   - Instead, use a parameterless `DocumentWindowController()`, call `addWindowController(controller)` first in `MarkdownDocument.makeWindowControllers()`, and then call `controller.reloadContent(preserveScroll: false)`.
2. **`CFBundleTypeRole = Viewer` suppresses untitled documents:**
   - Because the app is a read-only `Viewer`, `NSDocumentController.defaultType` is `nil` and `applicationShouldOpenUntitledFile` will not create a window on launch.
   - Return `false` from `applicationShouldOpenUntitledFile(_:)`, and explicitly create/show a placeholder `MarkdownDocument` in `applicationDidFinishLaunching` (via `DispatchQueue.main.async` if `documents.isEmpty`) and in `applicationShouldHandleReopen(_:hasVisibleWindows:)`.
3. **Include `"SF Mono"` explicitly:**
   - `NSFont(name: "SFMono-Regular", size: 13)` returns `nil` on macOS even though Apple's system monospace font exists via `NSFont.monospacedSystemFont(ofSize:weight:)` and CSS `ui-monospace`. Always include `"SF Mono"` explicitly and use `monospacedSystemFont` for its menu preview.
4. **Avoid undeclared UTIs in `Info.plist`:**
   - Only list `net.daringfireball.markdown` in `LSItemContentTypes` (do not include `public.markdown`, which triggers `NSDocumentController` unknown-UTI warnings in macOS logs).
5. **Match `NSDocumentClass` to `@objc` name:**
   - Annotate `MarkdownDocument` with `@objc(MDViewerMarkdownDocument)` and use `MDViewerMarkdownDocument` in `Info.plist` so Objective-C runtime class lookup is unambiguous.
6. **Use `Darwin.close(fd)` inside `NSDocument`:**
   - Unqualified `close(fd)` inside an `NSDocument` subclass resolves to `NSDocument.close()` instead of POSIX `close`.
7. **Built-in `--self-test` mode instead of `XCTest`:**
   - macOS Command Line Tools (without full Xcode) does not include `XCTest` or `Testing` frameworks. Provide `MDViewer --self-test` in `SelfTest.swift` so automated verification always runs cleanly on any Mac with Swift CLT.
8. **Git ignore policy (`.gitignore`):**
   - Ignore `.build/`, `.swiftpm/`, `dist/`, `*.app/`, Xcode/editor artifacts, and `.DS_Store`. Keep `Package.resolved` and `Resources/AppIcon.icns` tracked.

---

## 9. Verification Checklist

Run and verify every item after building:

1. **Build release bundle:**
   ```bash
   ./scripts/build-app.sh release
   ```
2. **Validate bundle metadata & signature:**
   ```bash
   plutil -lint dist/MDViewer.app/Contents/Info.plist
   codesign -dv dist/MDViewer.app
   ```
3. **Run built-in self-tests:**
   ```bash
   ./dist/MDViewer.app/Contents/MacOS/MDViewer --self-test
   ```
   Must pass all checks:
   - Monospace-only font catalog (excludes Helvetica/Arial/Times New Roman, includes `SF Mono` and `Menlo`).
   - All 10 curated light + 15 curated dark themes have unique IDs and valid hex colors.
   - `Terminal.app` profiles decode cleanly with valid colors (when `com.apple.Terminal.plist` exists).
   - GFM rendering produces heading slug IDs, tables, task checkboxes, strikethrough, autolinks, `mdlocal://` relative images, and syntax-highlighted code spans.
   - Zoom steps ±10%, clamps `50...300`, resets to `100`, and persists zoom/theme/font to `UserDefaults`.
   - `MarkdownDocument.makeWindowControllers()` retains `windowControllers.count == 1` with a non-nil `NSWindow`.
4. **Verify live GUI windows on screen (`CGWindowListCopyWindowInfo`):**
   - Launching `open dist/MDViewer.app` with no file shows **1 visible welcome window**.
   - Launching `open -a dist/MDViewer.app README.md` replaces the placeholder and shows **1 visible document window**.
