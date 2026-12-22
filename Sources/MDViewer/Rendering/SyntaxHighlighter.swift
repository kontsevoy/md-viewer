import Foundation

enum SyntaxHighlighter {
    private static let commonKeywords: Set<String> = [
        // General / C-family / Swift / Go / Rust / JS / TS / Java / Python / Ruby / Shell / SQL
        "if", "else", "elif", "elsif", "for", "while", "do", "switch", "case", "default",
        "break", "continue", "return", "yield", "throw", "throws", "rethrows", "try", "catch", "finally",
        "func", "function", "fn", "def", "lambda", "async", "await", "defer", "go", "select",
        "class", "struct", "enum", "union", "trait", "impl", "protocol", "interface", "extension",
        "type", "typealias", "typedef", "namespace", "module", "package", "import", "export", "from", "as", "using", "include",
        "let", "var", "const", "mut", "static", "final", "public", "private", "protected", "internal", "fileprivate", "open",
        "override", "virtual", "abstract", "inline", "extern", "pub", "crate", "super", "self", "Self", "this",
        "new", "delete", "sizeof", "typeof", "instanceof", "in", "is", "not", "and", "or", "where", "guard", "repeat",
        "true", "false", "nil", "null", "None", "True", "False", "undefined", "NaN", "void",
        "match", "loop", "move", "ref", "unsafe", "dyn", "async", "init", "deinit", "get", "set", "willSet", "didSet",
        "with", "pass", "raise", "assert", "del", "global", "nonlocal", "except",
        "SELECT", "FROM", "WHERE", "JOIN", "LEFT", "RIGHT", "INNER", "OUTER", "ON", "GROUP", "BY", "ORDER",
        "INSERT", "INTO", "VALUES", "UPDATE", "SET", "DELETE", "CREATE", "TABLE", "INDEX", "DROP", "ALTER", "AS", "LIMIT",
        "select", "from", "where", "join", "group", "order", "insert", "into", "values", "update", "create", "table", "limit",
        "then", "fi", "esac", "done", "local", "echo", "exit"
    ]

    private static let hashCommentLanguages: Set<String> = [
        "py", "python", "sh", "bash", "zsh", "shell", "rb", "ruby", "yaml", "yml", "toml", "perl", "r", "dockerfile", "makefile", "conf", "ini"
    ]

    private static let dashCommentLanguages: Set<String> = [
        "sql", "lua", "haskell", "hs", "elm", "ada"
    ]

    static func highlight(code: String, language: String?) -> String {
        let lang = (language ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if lang == "diff" || lang == "patch" {
            return highlightDiff(code)
        }
        if lang == "json" || lang == "jsonc" {
            return highlightJSON(code)
        }

        let supportsHashComment = hashCommentLanguages.contains(lang)
        let supportsDashComment = dashCommentLanguages.contains(lang)
        let supportsSlashComment = !supportsHashComment || lang == "toml"

        var out = ""
        out.reserveCapacity(code.count * 2)

        let chars = Array(code)
        let count = chars.count
        var i = 0

        while i < count {
            let c = chars[i]

            // Line comment //
            if supportsSlashComment && c == "/" && i + 1 < count && chars[i + 1] == "/" {
                let start = i
                while i < count && chars[i] != "\n" { i += 1 }
                appendSpan(&out, className: "tok-comment", text: String(chars[start..<i]))
                continue
            }

            // Block comment /* ... */
            if supportsSlashComment && c == "/" && i + 1 < count && chars[i + 1] == "*" {
                let start = i
                i += 2
                while i + 1 < count && !(chars[i] == "*" && chars[i + 1] == "/") { i += 1 }
                i = min(count, i + 2)
                appendSpan(&out, className: "tok-comment", text: String(chars[start..<i]))
                continue
            }

            // Hash comment #
            if supportsHashComment && c == "#" {
                let start = i
                while i < count && chars[i] != "\n" { i += 1 }
                appendSpan(&out, className: "tok-comment", text: String(chars[start..<i]))
                continue
            }

            // Dash comment --
            if supportsDashComment && c == "-" && i + 1 < count && chars[i + 1] == "-" {
                let start = i
                while i < count && chars[i] != "\n" { i += 1 }
                appendSpan(&out, className: "tok-comment", text: String(chars[start..<i]))
                continue
            }

            // Strings: "...", '...', `...`
            if c == "\"" || c == "'" || c == "`" {
                let quote = c
                let start = i
                i += 1
                while i < count {
                    if chars[i] == "\\" && i + 1 < count {
                        i += 2
                        continue
                    }
                    if chars[i] == quote {
                        i += 1
                        break
                    }
                    if quote != "`" && chars[i] == "\n" {
                        break
                    }
                    i += 1
                }
                appendSpan(&out, className: "tok-string", text: String(chars[start..<i]))
                continue
            }

            // Numbers
            if c.isNumber && (i == 0 || !isIdentPart(chars[i - 1])) {
                let start = i
                if c == "0" && i + 1 < count && (chars[i + 1] == "x" || chars[i + 1] == "X" || chars[i + 1] == "b" || chars[i + 1] == "B") {
                    i += 2
                    while i < count && (chars[i].isHexDigit || chars[i] == "_") { i += 1 }
                } else {
                    while i < count && (chars[i].isNumber || chars[i] == "." || chars[i] == "_") { i += 1 }
                }
                appendSpan(&out, className: "tok-number", text: String(chars[start..<i]))
                continue
            }

            // Identifiers, keywords, types, functions
            if isIdentStart(c) {
                let start = i
                i += 1
                while i < count && isIdentPart(chars[i]) { i += 1 }
                let word = String(chars[start..<i])

                if commonKeywords.contains(word) {
                    appendSpan(&out, className: "tok-keyword", text: word)
                } else if i < count && chars[i] == "(" {
                    appendSpan(&out, className: "tok-function", text: word)
                } else if let first = word.first, first.isUppercase, word.count > 1, word.contains(where: { $0.isLowercase }) {
                    appendSpan(&out, className: "tok-type", text: word)
                } else {
                    out += escapeHTML(word)
                }
                continue
            }

            // Operators / decorators
            if "@+-*/%=!<>&|^~?:".contains(c) {
                appendSpan(&out, className: "tok-operator", text: String(c))
                i += 1
                continue
            }

            out += escapeHTML(String(c))
            i += 1
        }

        return out
    }

    private static func highlightJSON(_ code: String) -> String {
        var out = ""
        let chars = Array(code)
        let count = chars.count
        var i = 0

        while i < count {
            let c = chars[i]
            if c == "\"" {
                let start = i
                i += 1
                while i < count {
                    if chars[i] == "\\" && i + 1 < count {
                        i += 2
                        continue
                    }
                    if chars[i] == "\"" {
                        i += 1
                        break
                    }
                    i += 1
                }
                // Check if followed by colon (JSON key)
                var j = i
                while j < count && (chars[j] == " " || chars[j] == "\t") { j += 1 }
                let isKey = (j < count && chars[j] == ":")
                appendSpan(&out, className: isKey ? "tok-function" : "tok-string", text: String(chars[start..<i]))
                continue
            }
            if c == "-" || c.isNumber {
                let start = i
                i += 1
                while i < count && (chars[i].isNumber || ".eE+-".contains(chars[i])) { i += 1 }
                let text = String(chars[start..<i])
                if text == "-" {
                    out += "-"
                } else {
                    appendSpan(&out, className: "tok-number", text: text)
                }
                continue
            }
            if c.isLetter {
                let start = i
                while i < count && chars[i].isLetter { i += 1 }
                let word = String(chars[start..<i])
                if word == "true" || word == "false" || word == "null" {
                    appendSpan(&out, className: "tok-keyword", text: word)
                } else {
                    out += escapeHTML(word)
                }
                continue
            }
            out += escapeHTML(String(c))
            i += 1
        }
        return out
    }

    private static func highlightDiff(_ code: String) -> String {
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false)
        return lines.map { lineSub -> String in
            let line = String(lineSub)
            if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix("@@") {
                return "<span class=\"tok-type\">\(escapeHTML(line))</span>"
            } else if line.hasPrefix("+") {
                return "<span class=\"tok-string\">\(escapeHTML(line))</span>"
            } else if line.hasPrefix("-") {
                return "<span class=\"tok-keyword\">\(escapeHTML(line))</span>"
            }
            return escapeHTML(line)
        }.joined(separator: "\n")
    }

    private static func appendSpan(_ out: inout String, className: String, text: String) {
        out += "<span class=\"\(className)\">\(escapeHTML(text))</span>"
    }

    private static func isIdentStart(_ c: Character) -> Bool {
        c.isLetter || c == "_"
    }

    private static func isIdentPart(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "_"
    }

    static func escapeHTML(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.count)
        for ch in text {
            switch ch {
            case "&": result += "&amp;"
            case "<": result += "&lt;"
            case ">": result += "&gt;"
            case "\"": result += "&quot;"
            default: result.append(ch)
            }
        }
        return result
    }

    static func unescapeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }
}
