import Foundation
import cmark_gfm
import cmark_gfm_extensions

enum MarkdownRenderer {
    private static let registerExtensionsOnce: Void = {
        cmark_gfm_core_extensions_ensure_registered()
    }()

    static func renderDocument(
        markdown: String,
        theme: Theme,
        fontStack: String
    ) -> String {
        let bodyHTML = markdownToHTML(markdown)
        let processedHTML = postProcessHTML(bodyHTML)
        return wrapInHTMLPage(
            body: "<main class=\"markdown-body\">\(processedHTML)</main>",
            theme: theme,
            fontStack: fontStack
        )
    }

    static func renderEmptyState(theme: Theme, fontStack: String) -> String {
        let body = """
        <main class="markdown-body">
            <div class="empty-state">
                <div class="empty-badge"># MDViewer</div>
                <div class="empty-hint">Drop a Markdown file here or press <kbd>⌘O</kbd> to open one.</div>
            </div>
        </main>
        """
        return wrapInHTMLPage(body: body, theme: theme, fontStack: fontStack)
    }

    private static func wrapInHTMLPage(body: String, theme: Theme, fontStack: String) -> String {
        var varsLines = theme.cssVariablesMap().map { "\($0.key): \($0.value);" }
        varsLines.append("--font-family: \(fontStack);")
        let varsBlock = varsLines.joined(separator: "\n        ")
        let colorScheme = theme.isDark ? "dark" : "light"

        return """
        <!DOCTYPE html>
        <html lang="en" style="color-scheme: \(colorScheme);">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <style>
        :root {
        \(varsBlock)
        }
        \(DocumentStyles.css)
        </style>
        <script>
        \(DocumentStyles.themeHelperScript)
        </script>
        </head>
        <body>
        \(body)
        </body>
        </html>
        """
    }

    private static func markdownToHTML(_ markdown: String) -> String {
        _ = registerExtensionsOnce

        let options = CMARK_OPT_DEFAULT | CMARK_OPT_UNSAFE | CMARK_OPT_STRIKETHROUGH_DOUBLE_TILDE
        guard let parser = cmark_parser_new(options) else {
            return "<pre>\(SyntaxHighlighter.escapeHTML(markdown))</pre>"
        }
        defer { cmark_parser_free(parser) }

        let extensionNames = ["table", "strikethrough", "autolink", "tasklist", "tagfilter"]
        for name in extensionNames {
            if let ext = cmark_find_syntax_extension(name) {
                cmark_parser_attach_syntax_extension(parser, ext)
            }
        }

        markdown.withCString { ptr in
            cmark_parser_feed(parser, ptr, strlen(ptr))
        }

        guard let doc = cmark_parser_finish(parser) else {
            return "<pre>\(SyntaxHighlighter.escapeHTML(markdown))</pre>"
        }
        defer { cmark_node_free(doc) }

        let extensions = cmark_parser_get_syntax_extensions(parser)
        guard let htmlPtr = cmark_render_html(doc, options, extensions) else {
            return "<pre>\(SyntaxHighlighter.escapeHTML(markdown))</pre>"
        }
        defer { free(htmlPtr) }

        return String(cString: htmlPtr)
    }

    private static func postProcessHTML(_ html: String) -> String {
        var result = addHeadingIDs(html)
        result = rewriteRelativeImageSources(result)
        result = highlightCodeBlocks(result)
        return result
    }

    private static func addHeadingIDs(_ html: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "<h([1-6])>(.*?)</h\\1>", options: [.dotMatchesLineSeparators]) else {
            return html
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        guard !matches.isEmpty else { return html }

        var slugCounts: [String: Int] = [:]
        var output = ""
        var lastIndex = 0

        for match in matches {
            output += nsHTML.substring(with: NSRange(location: lastIndex, length: match.range.location - lastIndex))
            let level = nsHTML.substring(with: match.range(at: 1))
            let inner = nsHTML.substring(with: match.range(at: 2))
            let plain = stripHTMLTags(inner)
            let baseSlug = slugify(plain)
            let count = slugCounts[baseSlug, default: 0]
            slugCounts[baseSlug] = count + 1
            let uniqueSlug = count == 0 ? baseSlug : "\(baseSlug)-\(count)"
            output += "<h\(level) id=\"\(uniqueSlug)\">\(inner)</h\(level)>"
            lastIndex = match.range.location + match.range.length
        }

        output += nsHTML.substring(from: lastIndex)
        return output
    }

    private static func rewriteRelativeImageSources(_ html: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "(<img\\b[^>]*?\\bsrc=\")([^\"]+)(\")", options: [.caseInsensitive]) else {
            return html
        }
        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        guard !matches.isEmpty else { return html }

        var output = ""
        var lastIndex = 0

        for match in matches {
            output += nsHTML.substring(with: NSRange(location: lastIndex, length: match.range.location - lastIndex))
            let prefix = nsHTML.substring(with: match.range(at: 1))
            let src = nsHTML.substring(with: match.range(at: 2))
            let suffix = nsHTML.substring(with: match.range(at: 3))

            let lower = src.lowercased()
            let isExternal = lower.hasPrefix("http://")
                || lower.hasPrefix("https://")
                || lower.hasPrefix("data:")
                || lower.hasPrefix("\(LocalResourceSchemeHandler.scheme):")

            if isExternal {
                output += prefix + src + suffix
            } else {
                let unescaped = SyntaxHighlighter.unescapeHTML(src)
                let cleaned = unescaped.hasPrefix("file://")
                    ? String(unescaped.dropFirst("file://".count))
                    : unescaped
                let host = cleaned.hasPrefix("/") ? "abs" : "doc"
                let pathPart = cleaned.hasPrefix("/") ? String(cleaned.dropFirst()) : cleaned
                let encodedPath = pathPart.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? pathPart
                output += "\(prefix)\(LocalResourceSchemeHandler.scheme)://\(host)/\(encodedPath)\(suffix)"
            }

            lastIndex = match.range.location + match.range.length
        }

        output += nsHTML.substring(from: lastIndex)
        return output
    }

    private static func highlightCodeBlocks(_ html: String) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "<pre><code(?:\\s+class=\"language-([^\"]+)\")?>([\\s\\S]*?)</code></pre>",
            options: []
        ) else {
            return html
        }

        let nsHTML = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        guard !matches.isEmpty else { return html }

        var output = ""
        var lastIndex = 0

        for match in matches {
            output += nsHTML.substring(with: NSRange(location: lastIndex, length: match.range.location - lastIndex))
            let language: String? = match.range(at: 1).location != NSNotFound
                ? nsHTML.substring(with: match.range(at: 1))
                : nil
            let escapedCode = nsHTML.substring(with: match.range(at: 2))
            let rawCode = SyntaxHighlighter.unescapeHTML(escapedCode)
            let highlighted = SyntaxHighlighter.highlight(code: rawCode, language: language)
            let classAttr = language.map { " class=\"language-\(SyntaxHighlighter.escapeHTML($0))\"" } ?? ""
            output += "<pre><code\(classAttr)>\(highlighted)</code></pre>"
            lastIndex = match.range.location + match.range.length
        }

        output += nsHTML.substring(from: lastIndex)
        return output
    }

    private static func stripHTMLTags(_ html: String) -> String {
        html.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }

    private static func slugify(_ text: String) -> String {
        let lower = SyntaxHighlighter.unescapeHTML(text).lowercased()
        let allowed = lower.unicodeScalars.map { scalar -> Character in
            if CharacterSet.alphanumerics.contains(scalar) {
                return Character(scalar)
            }
            if scalar == " " || scalar == "-" || scalar == "_" {
                return "-"
            }
            return "\0"
        }
        let filtered = String(allowed.filter { $0 != "\0" })
        let collapsed = filtered.replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
        let trimmed = collapsed.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "section" : trimmed
    }
}
