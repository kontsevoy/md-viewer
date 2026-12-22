import AppKit
import Foundation

@objc(MDViewerMarkdownDocument)
final class MarkdownDocument: NSDocument {
    private(set) var markdownText: String?
    private var fileWatcher: DispatchSourceFileSystemObject?
    private var watchedFileDescriptor: Int32 = -1
    private var reloadDebounceWorkItem: DispatchWorkItem?

    var isEmptyPlaceholder: Bool {
        fileURL == nil && markdownText == nil
    }

    override class var autosavesInPlace: Bool { false }
    override var isDocumentEdited: Bool { false }

    override func makeWindowControllers() {
        let controller = DocumentWindowController()
        addWindowController(controller)
        controller.reloadContent(preserveScroll: false)
    }

    override func read(from url: URL, ofType typeName: String) throws {
        let data = try Data(contentsOf: url)
        self.markdownText = Self.decodeText(from: data)
        startWatchingFile(at: url)
    }

    override func data(ofType typeName: String) throws -> Data {
        Data((markdownText ?? "").utf8)
    }

    override func close() {
        stopWatchingFile()
        super.close()
    }

    deinit {
        stopWatchingFile()
    }

    func reloadFromDisk() {
        guard let url = fileURL else { return }
        guard let data = try? Data(contentsOf: url) else { return }
        let updated = Self.decodeText(from: data)
        self.markdownText = updated
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            for controller in self.windowControllers {
                (controller as? DocumentWindowController)?.reloadContent(preserveScroll: true)
            }
        }
    }

    private func startWatchingFile(at url: URL) {
        stopWatchingFile()

        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        watchedFileDescriptor = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .extend, .attrib],
            queue: DispatchQueue.global(qos: .utility)
        )

        source.setEventHandler { [weak self] in
            guard let self else { return }
            let flags = source.data
            let wasReplaced = flags.contains(.rename) || flags.contains(.delete)

            DispatchQueue.main.async {
                self.reloadDebounceWorkItem?.cancel()
                let workItem = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.reloadFromDisk()
                    if wasReplaced, let currentURL = self.fileURL {
                        self.startWatchingFile(at: currentURL)
                    }
                }
                self.reloadDebounceWorkItem = workItem
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: workItem)
            }
        }

        source.setCancelHandler {
            Darwin.close(fd)
        }

        fileWatcher = source
        source.resume()
    }

    private func stopWatchingFile() {
        reloadDebounceWorkItem?.cancel()
        reloadDebounceWorkItem = nil
        if let watcher = fileWatcher {
            watcher.cancel()
            fileWatcher = nil
        }
        watchedFileDescriptor = -1
    }

    private static func decodeText(from data: Data) -> String {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        if let utf16 = String(data: data, encoding: .utf16) {
            return utf16
        }
        if let latin1 = String(data: data, encoding: .isoLatin1) {
            return latin1
        }
        return String(decoding: data, as: UTF8.self)
    }
}
