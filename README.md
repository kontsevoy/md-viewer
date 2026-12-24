# MDViewer

A minimalist native macOS Markdown viewer built with Swift, AppKit, `WKWebView`, and `cmark-gfm`.

## Features

- [x] Always-visible compact toolbar maximizing content space
- [x] Monospace-only font picker (`SF Mono`, `Menlo`, `Monaco`, `PT Mono`, plus any installed monospace fonts)
- [x] Color theme selector with **Terminal.app** profiles + **25 curated open-source Light & Dark palettes**
- [x] Zoom controls (`−10%`, `+10%`, and click-to-reset `100%`) with `⌘-` / `⌘+` / `⌘0`
- [x] Persistent settings across restarts (`UserDefaults` + window frame autosave)
- [x] GitHub Flavored Markdown (tables, task lists, strikethrough, autolinks, syntax-highlighted code blocks)
- [x] Live file reload preserving scroll position when edited externally
- [x] Local relative images, `#heading` anchors, relative `.md` links, drag-and-drop, Find (`⌘F`), and Print (`⌘P`)
- [x] Finder `.md` file association + one-click default handler registration

## Build & Install

```bash
# Build release bundle at dist/MDViewer.app
./scripts/build-app.sh release

# Build and install to /Applications/MDViewer.app
./scripts/build-app.sh release --install
```

To make Finder open all `.md` files automatically in MDViewer when clicked:

1. Install to `/Applications/MDViewer.app` using `--install` above.
2. Open **MDViewer** and choose **MDViewer → Set as Default for .md Files…** from the menu bar (or use Finder **Get Info → Open with → Change All…**).

## Keyboard Shortcuts

| Action | Shortcut |
| ------ | -------- |
| Open file | `⌘O` |
| Zoom in (+10%) | `⌘+` |
| Zoom out (−10%) | `⌘-` |
| Reset zoom (100%) | `⌘0` |
| Find in document | `⌘F` |
| Find next / previous | `⌘G` / `⌘⇧G` |
| Reload file | `⌘R` |
| Print / Save as PDF | `⌘P` |
| Switch to tab 1–9 | `⌘1` – `⌘9` |

> Tip: Drop any `.md` file onto an open MDViewer window or the Dock icon to view it immediately.
