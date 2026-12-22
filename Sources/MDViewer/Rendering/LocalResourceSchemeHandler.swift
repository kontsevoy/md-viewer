import Foundation
import UniformTypeIdentifiers
import WebKit

final class LocalResourceSchemeHandler: NSObject, WKURLSchemeHandler {
    static let scheme = "mdlocal"

    var baseDirectoryURL: URL?

    func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
        guard let url = urlSchemeTask.request.url,
              let baseDir = baseDirectoryURL else {
            urlSchemeTask.didFailWithError(NSError(domain: NSURLErrorDomain, code: NSURLErrorFileDoesNotExist))
            return
        }

        // URL format: mdlocal://doc/<relative-path> or mdlocal://abs/<absolute-path>
        let rawPath = url.path.removingPercentEncoding ?? url.path
        let trimmedPath = rawPath.hasPrefix("/") ? String(rawPath.dropFirst()) : rawPath

        let resolvedURL: URL
        if url.host == "abs" {
            resolvedURL = URL(fileURLWithPath: "/" + trimmedPath).standardizedFileURL
        } else {
            resolvedURL = baseDir.appendingPathComponent(trimmedPath).standardizedFileURL
        }

        guard FileManager.default.isReadableFile(atPath: resolvedURL.path),
              let data = try? Data(contentsOf: resolvedURL) else {
            urlSchemeTask.didFailWithError(NSError(domain: NSURLErrorDomain, code: NSURLErrorFileDoesNotExist))
            return
        }

        let mimeType = mimeTypeForURL(resolvedURL)
        let response = URLResponse(
            url: url,
            mimeType: mimeType,
            expectedContentLength: data.count,
            textEncodingName: nil
        )
        urlSchemeTask.didReceive(response)
        urlSchemeTask.didReceive(data)
        urlSchemeTask.didFinish()
    }

    func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {
        // Synchronous local file reads complete immediately.
    }

    private func mimeTypeForURL(_ url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        if let utType = UTType(filenameExtension: ext), let mime = utType.preferredMIMEType {
            return mime
        }
        switch ext {
        case "svg": return "image/svg+xml"
        case "webp": return "image/webp"
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        default: return "application/octet-stream"
        }
    }
}
