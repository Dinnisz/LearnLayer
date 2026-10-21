//
//  CodeTokenizer.swift
//  LearnLayer
//

import Foundation

/// The language a code block is coloured as. C-like languages without their
/// own keyword list (C#, Kotlin, Go) use `generic`; program output uses `plain`.
enum CodeLanguage: String, Equatable, CaseIterable {
    case swift, python, javascript, c, cpp, java, generic, plain

    /// The language a fence names ("```py"), or nil when the tag is unknown or absent.
    init?(fenceTag: String) {
        switch fenceTag.trimmingCharacters(in: .whitespaces).lowercased() {
        case "swift": self = .swift
        case "py", "python", "python3", "py3": self = .python
        case "js", "javascript", "jsx", "mjs", "node", "ts", "typescript", "tsx": self = .javascript
        case "c", "h": self = .c
        case "cpp", "c++", "cc", "cxx", "hpp", "hh": self = .cpp
        case "java": self = .java
        case "cs", "csharp", "c#", "kotlin", "kt", "go", "rust", "rs", "php", "ruby", "rb", "pseudo", "pseudocode", "code":
            self = .generic
        case "text", "txt", "plaintext", "output", "console", "shell-session": self = .plain
        default: return nil
        }
    }

    /// A guess from the code itself, for a block without a known tag.
    static func guess(_ code: String) -> CodeLanguage {
        func has(_ pattern: String) -> Bool {
            code.range(of: pattern, options: .regularExpression) != nil
        }
        if has(#"System\.out\.|public\s+static\s+void\s+main|(public|private)\s+class\s+\w+"#) { return .java }
        if has(#"#include\s*<(iostream|vector|string|map)>|std::|\bcout\s*<<|\bcin\s*>>"#) { return .cpp }
        if has(#"#include\s*[<"]|\bprintf\s*\(|\bscanf\s*\(|\bint\s+main\s*\("#) { return .c }
        if has(#"\bfunction\s*\w*\s*\(|\bconsole\.\w+\s*\(|=>"#) { return .javascript }
        // Swift before Python: both write `print(x)`, only Swift has `func` and `let x = 1` without `;`.
        if has(#"(?m)^\s*(func\s+\w+|guard\s|import\s+(Foundation|SwiftUI|UIKit)|(let|var)\s+\w+(\s*:\s*[\w\[\]?]+)?\s*=[^;\n]*$)"#) {
            return .swift
        }
        if has(#"(?m)^\s*(def\s+\w+\s*\(|elif\b|from\s+\w+(\.\w+)*\s+import\b)|(?m)\bprint\s*\(.*\)\s*$|(?m)^\s*(for|while|if)\b[^\n{;]*:\s*$"#) {
            return .python
        }
        if has(#"(?m)^\s*(const|let|var)\s+\w+\s*="#) { return .javascript }
        return .generic
    }
}

/// One coloured run of a code block. Joining every token's text gives the
/// code back exactly, spaces and line breaks included.
struct CodeToken: Equatable {
    enum Kind: String, Equatable, CaseIterable {
        case plain, keyword, string, number, comment, type, function
    }

    var kind: Kind
    var text: String
}

/// A small hand-written tokenizer, enough to colour the short programs of a
/// study sheet the way VS Code does: keywords, strings, numbers, comments,
/// type names and function names.
enum CodeTokenizer {
    static func tokens(_ code: String, language: CodeLanguage) -> [CodeToken] {
        guard language != .plain else { return code.isEmpty ? [] : [CodeToken(kind: .plain, text: code)] }
        let rules = Rules(language)
        let chars = Array(code)
        var tokens: [CodeToken] = []
        var index = 0
        /// The last word that was not a space or punctuation ("def", "class").
        var lastWord: String?

        func emit(_ kind: CodeToken.Kind, _ end: Int) {
            guard end > index else { return }
            let text = String(chars[index..<end])
            if kind == .plain, let last = tokens.last, last.kind == .plain {
                tokens[tokens.count - 1].text += text
            } else {
                tokens.append(CodeToken(kind: kind, text: text))
            }
            index = end
        }
        func starts(_ prefix: String, at position: Int) -> Bool {
            let prefix = Array(prefix)
            guard position + prefix.count <= chars.count else { return false }
            return Array(chars[position..<position + prefix.count]) == prefix
        }
        func lineEnd(from position: Int) -> Int {
            var end = position
            while end < chars.count, chars[end] != "\n" { end += 1 }
            return end
        }
        func stringEnd(from position: Int, quote: Character) -> Int {
            var end = position + 1
            while end < chars.count {
                let char = chars[end]
                if char == "\\" { end += 2; continue }
                if char == quote { return end + 1 }
                // Only a template literal runs over a line break.
                if char == "\n", quote != "`" { return end }
                end += 1
            }
            return chars.count
        }
        func blockEnd(from position: Int, opening: String, closing: String) -> Int {
            var end = position + opening.count
            while end < chars.count {
                if chars[end] == "\\", closing.hasPrefix("\"") || closing.hasPrefix("'") { end += 2; continue }
                if starts(closing, at: end) { return end + closing.count }
                end += 1
            }
            return chars.count
        }
        func atLineStart(_ position: Int) -> Bool {
            var back = position - 1
            while back >= 0, chars[back] == " " || chars[back] == "\t" { back -= 1 }
            return back < 0 || chars[back] == "\n"
        }
        func nextNonSpace(after position: Int) -> Character? {
            var next = position
            while next < chars.count, chars[next] == " " || chars[next] == "\t" { next += 1 }
            return next < chars.count ? chars[next] : nil
        }

        while index < chars.count {
            let char = chars[index]

            if rules.lineComments.contains(where: { starts($0, at: index) }) {
                emit(.comment, lineEnd(from: index))
                continue
            }
            if let block = rules.blockComment, starts(block.open, at: index) {
                emit(.comment, blockEnd(from: index, opening: block.open, closing: block.close))
                continue
            }
            if let triple = rules.tripleQuotes.first(where: { starts($0, at: index) }) {
                emit(.string, blockEnd(from: index, opening: triple, closing: triple))
                continue
            }
            if rules.quotes.contains(char) {
                emit(.string, stringEnd(from: index, quote: char))
                continue
            }
            if char == "#", rules.preprocessor, atLineStart(index) {
                var end = index + 1
                while end < chars.count, chars[end].isLetter { end += 1 }
                let directive = String(chars[index..<end])
                emit(.keyword, end)
                // `#include <stdio.h>`: the header reads as a string.
                if directive == "#include" {
                    var space = index
                    while space < chars.count, chars[space] == " " { space += 1 }
                    emit(.plain, space)
                    if index < chars.count, chars[index] == "<" {
                        var close = index
                        while close < chars.count, chars[close] != ">", chars[close] != "\n" { close += 1 }
                        emit(.string, min(close + 1, chars.count))
                    }
                }
                continue
            }
            if char == "@", index + 1 < chars.count, chars[index + 1].isLetter {
                var end = index + 1
                while end < chars.count, isWordChar(chars[end]) { end += 1 }
                emit(rules.attributeKind, end)
                continue
            }
            if char.isNumber || (char == "." && index + 1 < chars.count && chars[index + 1].isNumber
                                 && (index == 0 || !isWordChar(chars[index - 1]))) {
                emit(.number, numberEnd(chars, from: index))
                continue
            }
            if char.isLetter || char == "_" || (char == "$" && rules.dollarIdentifiers) {
                var end = index + 1
                while end < chars.count, isWordChar(chars[end]) || (chars[end] == "$" && rules.dollarIdentifiers) { end += 1 }
                let word = String(chars[index..<end])
                // Python's f"…", r'…', b"…": the prefix is part of the string.
                if language == .python, end < chars.count, chars[end] == "\"" || chars[end] == "'",
                   ["f", "r", "b", "u", "rb", "br", "fr", "rf"].contains(word.lowercased()) {
                    let quote = chars[end]
                    let triple = String(repeating: String(quote), count: 3)
                    let stop = starts(triple, at: end)
                        ? blockEnd(from: end, opening: triple, closing: triple)
                        : stringEnd(from: end, quote: quote)
                    emit(.string, stop)
                    continue
                }
                let kind = classify(word, previous: lastWord, next: nextNonSpace(after: end), rules: rules)
                emit(kind, end)
                lastWord = word
                continue
            }
            if !char.isWhitespace { lastWord = nil }
            emit(.plain, index + 1)
        }
        return tokens
    }

    private static func isWordChar(_ char: Character) -> Bool {
        char.isLetter || char.isNumber || char == "_"
    }

    /// 42, 3.14, 1e-9, 0xFF, 1_000, 2.5f, 10L. A range `1..<5` stops at the dots.
    private static func numberEnd(_ chars: [Character], from start: Int) -> Int {
        var end = start
        func digits(_ allowed: (Character) -> Bool) {
            while end < chars.count, allowed(chars[end]) || chars[end] == "_" { end += 1 }
        }
        if chars[end] == "0", end + 1 < chars.count, "xXbBoO".contains(chars[end + 1]) {
            end += 2
            digits { $0.isHexDigit }
        } else {
            digits { $0.isNumber }
            if end + 1 < chars.count, chars[end] == ".", chars[end + 1].isNumber {
                end += 1
                digits { $0.isNumber }
            }
            if end < chars.count, "eE".contains(chars[end]) {
                var exponent = end + 1
                if exponent < chars.count, "+-".contains(chars[exponent]) { exponent += 1 }
                if exponent < chars.count, chars[exponent].isNumber {
                    end = exponent
                    digits { $0.isNumber }
                }
            }
        }
        while end < chars.count, chars[end].isLetter { end += 1 }
        return end
    }

    private static func classify(_ word: String, previous: String?, next: Character?, rules: Rules) -> CodeToken.Kind {
        if rules.keywords.contains(word) { return .keyword }
        if let previous, rules.functionIntroducers.contains(previous) { return .function }
        if let previous, rules.typeIntroducers.contains(previous) { return .type }
        if rules.types.contains(word) { return .type }
        // `Point`, `ArrayList`: a capitalised name is a type. `MAX_SIZE` is a constant.
        if let first = word.first, first.isUppercase, word.contains(where: \.isLowercase) { return .type }
        if next == "(" { return .function }
        return .plain
    }

    /// What a language's tokens look like.
    struct Rules {
        var keywords: Set<String>
        var types: Set<String> = []
        var lineComments: [String] = ["//"]
        var blockComment: (open: String, close: String)? = ("/*", "*/")
        var quotes: Set<Character> = ["\"", "'"]
        var tripleQuotes: [String] = []
        var preprocessor = false
        var dollarIdentifiers = false
        var attributeKind: CodeToken.Kind = .keyword
        var functionIntroducers: Set<String> = []
        var typeIntroducers: Set<String> = ["class", "struct", "enum", "interface", "protocol", "extension"]

        init(_ language: CodeLanguage) {
            switch language {
            case .swift:
                keywords = [
                    "func", "let", "var", "if", "else", "guard", "return", "for", "in", "while", "repeat", "switch",
                    "case", "default", "break", "continue", "struct", "class", "enum", "protocol", "extension",
                    "import", "init", "deinit", "self", "Self", "super", "nil", "true", "false", "throws", "throw",
                    "try", "catch", "do", "where", "as", "is", "inout", "static", "private", "fileprivate",
                    "public", "internal", "open", "final", "override", "mutating", "lazy", "weak", "some", "any",
                    "async", "await", "defer", "typealias", "subscript", "operator", "fallthrough",
                ]
                types = ["Int", "Double", "Float", "String", "Bool", "Character", "Array", "Dictionary", "Set", "Void", "Any"]
                quotes = ["\""]
                tripleQuotes = ["\"\"\""]
                functionIntroducers = ["func"]
            case .python:
                keywords = [
                    "def", "class", "return", "if", "elif", "else", "for", "while", "in", "not", "and", "or", "is",
                    "import", "from", "as", "try", "except", "finally", "raise", "with", "pass", "break",
                    "continue", "lambda", "yield", "global", "nonlocal", "del", "assert", "async", "await",
                    "True", "False", "None", "self", "match", "case",
                ]
                types = ["int", "float", "str", "bool", "list", "dict", "set", "tuple", "object", "bytes"]
                lineComments = ["#"]
                blockComment = nil
                tripleQuotes = ["\"\"\"", "'''"]
                attributeKind = .function
                functionIntroducers = ["def"]
                typeIntroducers = ["class"]
            case .javascript:
                keywords = [
                    "function", "return", "if", "else", "for", "while", "do", "switch", "case", "default", "break",
                    "continue", "const", "let", "var", "new", "this", "class", "extends", "import", "export",
                    "from", "as", "of", "in", "instanceof", "typeof", "try", "catch", "finally", "throw", "async",
                    "await", "yield", "null", "undefined", "true", "false", "delete", "void", "static", "get",
                    "set", "super", "interface", "type", "enum", "implements", "public", "private", "protected",
                    "readonly",
                ]
                types = ["number", "string", "boolean", "any", "unknown", "never", "object"]
                quotes = ["\"", "'", "`"]
                dollarIdentifiers = true
                functionIntroducers = ["function"]
                typeIntroducers = ["class", "interface", "type", "enum", "extends", "implements", "new"]
            case .c, .cpp:
                // Built-in types are keywords in VS Code's C colours; named ones (size_t) are types.
                keywords = [
                    "if", "else", "for", "while", "do", "switch", "case", "default", "break", "continue", "return",
                    "struct", "union", "enum", "typedef", "static", "const", "extern", "sizeof", "goto", "volatile",
                    "unsigned", "signed", "NULL", "true", "false",
                    "int", "char", "float", "double", "long", "short", "void", "bool",
                ]
                types = ["size_t", "FILE"]
                if language == .cpp {
                    keywords.formUnion([
                        "class", "public", "private", "protected", "virtual", "override", "namespace", "using",
                        "new", "delete", "this", "template", "typename", "try", "catch", "throw", "nullptr",
                        "auto", "friend", "operator", "inline", "constexpr",
                    ])
                    types.formUnion(["string", "vector", "map", "set"])
                }
                preprocessor = true
                typeIntroducers = ["struct", "class", "enum", "union"]
            case .java:
                keywords = [
                    "public", "private", "protected", "static", "final", "abstract", "class", "interface", "enum",
                    "extends", "implements", "new", "return", "if", "else", "for", "while", "do", "switch", "case",
                    "default", "break", "continue", "try", "catch", "finally", "throw", "throws", "import",
                    "package", "this", "super", "null", "true", "false", "instanceof", "synchronized", "var",
                    "int", "long", "short", "byte", "char", "float", "double", "boolean", "void",
                ]
                attributeKind = .type
                typeIntroducers = ["class", "interface", "enum", "extends", "implements", "new"]
            case .generic, .plain:
                keywords = [
                    "if", "else", "elif", "for", "while", "do", "return", "function", "def", "func", "fn", "class",
                    "struct", "import", "from", "let", "var", "const", "new", "true", "false", "null", "nil",
                    "None", "True", "False", "and", "or", "not", "in", "switch", "case", "break", "continue",
                    "public", "private", "static", "void", "end", "then", "begin", "repeat", "until",
                    "int", "float", "double", "char", "bool", "boolean",
                ]
                types = ["string", "String"]
                lineComments = ["//", "#"]
                quotes = ["\"", "'", "`"]
                functionIntroducers = ["function", "def", "func", "fn"]
            }
        }
    }
}
