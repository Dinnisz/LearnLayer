//
//  CodeText.swift
//  LearnLayer
//

import Foundation

/// A program inside a question, a step or an answer, kept line for line.
struct CodeBlock: Equatable {
    var language: CodeLanguage
    var code: String
    /// The fence's own tag ("py"), so the block can be written back as it came.
    var tag: String = ""

    var tokens: [CodeToken] { CodeTokenizer.tokens(code, language: language) }

    /// The lines as drawn: tabs become four spaces, so indentation keeps its width.
    var displayCode: String { code.replacingOccurrences(of: "\t", with: "    ") }
}

/// Finds the code in a text: Markdown fences (```python … ```, also one not
/// yet closed while the answer streams in) and, without a fence, two or more
/// lines that are plainly a program. Everything else stays prose.
enum CodeText {
    enum Segment: Equatable {
        case prose(String)
        case code(CodeBlock)
    }

    static func segments(_ text: String) -> [Segment] {
        guard text.contains("\n") || text.contains("```") else { return [.prose(text)] }
        var segments: [Segment] = []
        for part in fenced(text) {
            switch part {
            case .prose(let prose): segments.append(contentsOf: unfenced(prose))
            case .code: segments.append(part)
            }
        }
        guard segments.contains(where: \.isCode) else { return [.prose(text)] }
        return segments.compactMap { segment in
            guard case .prose(let prose) = segment else { return segment }
            let trimmed = prose.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : .prose(trimmed)
        }
    }

    static func containsCode(_ text: String) -> Bool {
        segments(text).contains(where: \.isCode)
    }

    /// Changes only the prose ("sen" → "sin", LaTeX → Unicode) and leaves the
    /// code as written. Code comes back fenced, so it is found again.
    static func mapProse(_ text: String, _ transform: (String) -> String) -> String {
        let parts = segments(text)
        guard parts.contains(where: \.isCode) else { return transform(text) }
        return parts.map { segment in
            switch segment {
            case .prose(let prose): return transform(prose)
            case .code(let block): return "```\(block.tag)\n\(block.code)\n```"
            }
        }.joined(separator: "\n")
    }

    /// One line for a folded step: the fences dropped, line breaks as spaces.
    static func oneLine(_ text: String) -> String {
        guard text.contains("```") || text.contains("\n") else { return text }
        let parts = segments(text).map { segment -> String in
            switch segment {
            case .prose(let prose): return prose
            case .code(let block): return block.code
            }
        }
        return parts.joined(separator: " ")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    // MARK: Fences

    private static let fence = try! NSRegularExpression(pattern: "```")

    /// ```lang\n…``` blocks. A fence closed on its own line or on the code's
    /// last line; one never closed runs to the end (a streamed answer).
    static func fenced(_ text: String) -> [Segment] {
        guard text.contains("```") else { return [.prose(text)] }
        let string = text as NSString
        let marks = fence.matches(in: text, range: NSRange(location: 0, length: string.length)).map(\.range.location)
        var segments: [Segment] = []
        var cursor = 0
        var index = 0
        while index < marks.count {
            let open = marks[index]
            if open > cursor { segments.append(.prose(string.substring(with: NSRange(location: cursor, length: open - cursor)))) }
            let bodyStart = open + 3
            let close = index + 1 < marks.count ? marks[index + 1] : string.length
            var body = string.substring(with: NSRange(location: bodyStart, length: close - bodyStart))
            var tag = ""
            // The tag is the first line's only word: "```python\n". "```x = 1```" has none.
            if let newline = body.firstIndex(of: "\n") {
                let first = body[..<newline].trimmingCharacters(in: .whitespaces)
                if first.range(of: #"^[A-Za-z0-9+#._-]*$"#, options: .regularExpression) != nil {
                    tag = first
                    body = String(body[body.index(after: newline)...])
                }
            } else if close == string.length, body.range(of: #"^[A-Za-z0-9+#._-]*$"#, options: .regularExpression) != nil {
                // "```py" with nothing after it yet.
                tag = body
                body = ""
            }
            let code = dedented(trimmingBlankEdges(body))
            if !code.isEmpty {
                let language = CodeLanguage(fenceTag: tag) ?? CodeLanguage.guess(code)
                segments.append(.code(CodeBlock(language: language, code: code, tag: tag)))
            }
            cursor = min(close + 3, string.length)
            index += 2
        }
        if cursor < string.length { segments.append(.prose(string.substring(from: cursor))) }
        return segments
    }

    // MARK: Code without a fence

    /// Runs of at least two lines that are each code-like, one of them
    /// unmistakably code (`def f(x):`, `for (int i = 0; …) {`, `#include`).
    /// Two lines of algebra ("f(x) = 2x + 1") stay prose.
    static func unfenced(_ text: String) -> [Segment] {
        let lines = text.components(separatedBy: "\n")
        guard lines.count >= 2 else { return [.prose(text)] }
        var segments: [Segment] = []
        var prose: [String] = []
        var index = 0
        func flushProse() {
            if !prose.isEmpty { segments.append(.prose(prose.joined(separator: "\n"))) }
            prose = []
        }
        while index < lines.count {
            var end = index
            var lastCode = index - 1
            var strong = false
            var previous: String?
            while end < lines.count {
                let line = lines[end]
                if line.trimmingCharacters(in: .whitespaces).isEmpty { end += 1; continue }
                guard isCodeLike(line, after: previous) else { break }
                strong = strong || isStrongCode(line)
                previous = line
                lastCode = end
                end += 1
            }
            let codeLines = lastCode >= index
                ? lines[index...lastCode].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count : 0
            if codeLines >= 2, strong {
                flushProse()
                let code = dedented(trimmingBlankEdges(lines[index...lastCode].joined(separator: "\n")))
                segments.append(.code(CodeBlock(language: CodeLanguage.guess(code), code: code)))
                index = lastCode + 1
            } else {
                prose.append(lines[index])
                index += 1
            }
        }
        flushProse()
        return segments
    }

    private static let strongPattern = try! NSRegularExpression(pattern: #"""
        ^\s*(?:
            (?:def|class|func|function|fn)\s+[A-Za-z_]\w*\s*[(:<{]
          | (?:if|elif|while|for|switch|catch)\s*\(.*\)\s*\{?\s*$
          | (?:if|elif|while|for|with|try|else|except|finally)\b[^\n]*:\s*$
          | \#\s*(?:include|define|import)\b
          | (?:import|from)\s+[\w.]+(?:\s+import\s+[\w.*,\x20]+)?;?\s*$
          | (?:let|var|const|int|float|double|char|bool|long|String|auto)\s+[A-Za-z_]\w*(?:\[\])?\s*(?:=|;|:)
          | (?:public|private|protected|static)\s+[\w<>\[\]]+\s+[\w<>\[\]]*
          | return\b[^\n]*;\s*$
          | (?:print|printf|println|console\.log|System\.out\.\w+|std::cout|cout)\s*(?:\(|<<)
          | [}\])]+\s*(?:else\b.*)?;?\s*$
          | [A-Za-z_][\w.\[\]]*\s*(?:(?:\+=|-=|\*=|/=)|(?:\+\+|--)\s*;?\s*$)
        )
        """#, options: [.allowCommentsAndWhitespace])

    private static let latexPattern = try! NSRegularExpression(
        pattern: #"\\(?:frac|dfrac|sqrt|int|sum|lim|text|mathrm|left|right|cdot|times|alpha|beta|pi|theta|infty)\b|\$"#
    )

    static func isStrongCode(_ line: String) -> Bool {
        matches(strongPattern, line) && !matches(latexPattern, line)
    }

    /// A line that could belong to a program: strong code, a comment, a line
    /// ending in `;`, `{` or `}`, a call or assignment, or one indented under
    /// a line that opened a block (`:` or `{`).
    static func isCodeLike(_ line: String, after previous: String?) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !matches(latexPattern, line) else { return false }
        if isStrongCode(line) { return true }
        if trimmed.hasPrefix("//") || trimmed.hasPrefix("# ") || trimmed.hasPrefix("/*") || trimmed.hasPrefix("*") { return true }
        if let last = trimmed.last, ";{}".contains(last) { return true }
        if trimmed.range(of: #"^[A-Za-z_][\w.\[\]]*\s*=\s*\S"#, options: .regularExpression) != nil,
           trimmed.range(of: #"[;()\[\]"']|^\w+\s*=\s*\w+$"#, options: .regularExpression) != nil { return true }
        if trimmed.range(of: #"^[A-Za-z_][\w.]*\([^)]*\)$"#, options: .regularExpression) != nil { return true }
        if let previous, line.hasPrefix(" ") || line.hasPrefix("\t") {
            let opener = previous.trimmingCharacters(in: .whitespaces)
            if opener.hasSuffix(":") || opener.hasSuffix("{") { return true }
            // Deeper or equally indented than a code line above it.
            return indentation(line) >= indentation(previous) && indentation(line) > 0
        }
        return false
    }

    // MARK: Helpers

    private static func matches(_ regex: NSRegularExpression, _ line: String) -> Bool {
        regex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) != nil
    }

    private static func indentation(_ line: String) -> Int {
        line.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
    }

    private static func trimmingBlankEdges(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
        return lines.joined(separator: "\n")
    }

    /// The indentation every line shares is dropped (a fence inside a list);
    /// each line keeps its indentation relative to the others.
    static func dedented(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        let common = lines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            .map { $0.prefix { $0 == " " || $0 == "\t" }.count }
            .min() ?? 0
        guard common > 0 else { return lines.map { $0.trailingWhitespaceTrimmed }.joined(separator: "\n") }
        return lines.map { line in
            let blank = line.trimmingCharacters(in: .whitespaces).isEmpty
            return blank ? "" : String(line.dropFirst(common)).trailingWhitespaceTrimmed
        }.joined(separator: "\n")
    }
}

extension CodeText.Segment {
    var isCode: Bool {
        if case .code = self { return true }
        return false
    }
}

private extension String {
    var trailingWhitespaceTrimmed: String {
        var text = self
        while let last = text.last, last == " " || last == "\t" || last == "\r" { text.removeLast() }
        return text
    }
}
