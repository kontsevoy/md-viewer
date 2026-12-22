import Foundation

enum DocumentStyles {
    static let css: String = """
    :root {
        color-scheme: light dark;
    }

    * {
        box-sizing: border-box;
    }

    html, body {
        margin: 0;
        padding: 0;
        background-color: var(--bg);
        color: var(--fg);
        font-family: var(--font-family);
        font-size: 14px;
        line-height: 1.65;
        -webkit-font-smoothing: antialiased;
        text-rendering: optimizeLegibility;
    }

    ::selection {
        background-color: var(--selection-bg);
        color: var(--selection-fg);
    }

    main.markdown-body {
        max-width: 96ch;
        margin: 0 auto;
        padding: 32px 40px 72px 40px;
        word-wrap: break-word;
        overflow-wrap: break-word;
    }

    @media (max-width: 680px) {
        main.markdown-body {
            padding: 20px 20px 48px 20px;
        }
    }

    /* Headings */
    h1, h2, h3, h4, h5, h6 {
        color: var(--heading);
        font-family: var(--font-family);
        font-weight: 700;
        line-height: 1.3;
        margin-top: 1.7em;
        margin-bottom: 0.65em;
        scroll-margin-top: 16px;
    }

    main.markdown-body > h1:first-child,
    main.markdown-body > h2:first-child,
    main.markdown-body > h3:first-child {
        margin-top: 0;
    }

    h1 {
        font-size: 1.75em;
        padding-bottom: 0.35em;
        border-bottom: 1px solid var(--border);
    }

    h2 {
        font-size: 1.4em;
        padding-bottom: 0.25em;
        border-bottom: 1px solid var(--border);
    }

    h3 { font-size: 1.18em; }
    h4 { font-size: 1.05em; }
    h5 { font-size: 0.96em; color: var(--fg-muted); }
    h6 { font-size: 0.9em; color: var(--fg-muted); }

    /* Paragraphs & inline formatting */
    p {
        margin-top: 0;
        margin-bottom: 1.05em;
    }

    strong, b {
        color: var(--bold);
        font-weight: 700;
    }

    em, i {
        font-style: italic;
    }

    del, s {
        color: var(--fg-muted);
    }

    a {
        color: var(--link);
        text-decoration: underline;
        text-underline-offset: 3px;
        text-decoration-thickness: 1px;
    }

    a:hover {
        opacity: 0.82;
    }

    /* Lists */
    ul, ol {
        margin-top: 0;
        margin-bottom: 1.05em;
        padding-left: 2em;
    }

    li + li {
        margin-top: 0.3em;
    }

    li > p {
        margin-bottom: 0.45em;
    }

    li > input[type="checkbox"] {
        margin: 0 0.55em 0 -1.5em;
        vertical-align: middle;
        accent-color: var(--link);
    }

    /* Blockquotes */
    blockquote {
        margin: 0 0 1.1em 0;
        padding: 0.5em 1.1em;
        color: var(--fg-muted);
        background-color: var(--surface);
        border-left: 3px solid var(--link);
        border-radius: 0 4px 4px 0;
    }

    blockquote > :last-child {
        margin-bottom: 0;
    }

    /* Inline code & code blocks */
    code, pre, kbd, samp {
        font-family: var(--font-family);
    }

    code {
        background-color: var(--surface-alt);
        padding: 0.14em 0.4em;
        border-radius: 4px;
        font-size: 0.94em;
    }

    pre {
        margin: 0 0 1.2em 0;
        padding: 14px 16px;
        background-color: var(--surface);
        border: 1px solid var(--border);
        border-radius: 6px;
        overflow-x: auto;
        line-height: 1.5;
    }

    pre code {
        background: transparent;
        padding: 0;
        border-radius: 0;
        font-size: 0.92em;
        color: var(--fg);
        white-space: pre;
    }

    kbd {
        display: inline-block;
        padding: 0.1em 0.45em;
        font-size: 0.85em;
        border: 1px solid var(--border);
        border-radius: 4px;
        background-color: var(--surface);
        box-shadow: inset 0 -1px 0 var(--border);
    }

    /* Syntax tokens */
    .tok-keyword  { color: var(--syntax-keyword); font-weight: 600; }
    .tok-string   { color: var(--syntax-string); }
    .tok-number   { color: var(--syntax-number); }
    .tok-comment  { color: var(--syntax-comment); font-style: italic; }
    .tok-type     { color: var(--syntax-type); }
    .tok-function { color: var(--syntax-function); }
    .tok-operator { color: var(--syntax-operator); }

    /* Tables */
    table {
        border-collapse: collapse;
        width: 100%;
        margin: 0 0 1.25em 0;
        display: block;
        overflow-x: auto;
        font-size: 0.94em;
    }

    thead th {
        background-color: var(--surface);
        color: var(--heading);
        font-weight: 700;
        text-align: left;
    }

    th, td {
        padding: 8px 12px;
        border: 1px solid var(--border);
    }

    tbody tr:nth-child(even) {
        background-color: var(--surface);
    }

    /* Horizontal rule */
    hr {
        border: 0;
        height: 1px;
        background-color: var(--border);
        margin: 1.8em 0;
    }

    /* Images */
    img {
        max-width: 100%;
        height: auto;
        border-radius: 4px;
        vertical-align: middle;
    }

    /* Empty state */
    .empty-state {
        min-height: calc(100vh - 80px);
        display: flex;
        flex-direction: column;
        align-items: center;
        justify-content: center;
        text-align: center;
        color: var(--fg-muted);
        gap: 10px;
        user-select: none;
    }

    .empty-state .empty-badge {
        font-size: 2.1em;
        font-weight: 700;
        color: var(--heading);
        letter-spacing: -0.02em;
    }

    .empty-state .empty-hint {
        font-size: 0.95em;
    }

    @media print {
        main.markdown-body {
            max-width: none;
            padding: 0;
        }
        pre {
            white-space: pre-wrap;
            word-break: break-word;
        }
    }
    """

    static let themeHelperScript: String = """
    window.__mdViewerApplyAppearance = function(vars, fontStack, isDark) {
        const root = document.documentElement;
        root.style.colorScheme = isDark ? 'dark' : 'light';
        root.style.setProperty('--font-family', fontStack);
        for (const [k, v] of Object.entries(vars)) {
            root.style.setProperty(k, v);
        }
    };
    """
}
