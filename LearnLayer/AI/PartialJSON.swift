//
//  PartialJSON.swift
//  LearnLayer
//

import Foundation

/// Reads the start of a JSON reply as it streams in: everything up to the
/// last complete value, with the open objects and arrays closed. A string or
/// number still arriving is left out, never cut short, so what it gives can
/// be shown as it is.
enum PartialJSON {
    static func value(of prefix: String) -> Any? {
        guard let repaired = repaired(prefix) else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(repaired.utf8), options: [.fragmentsAllowed])
    }

    /// The prefix cut after its last complete value, its containers closed;
    /// nil before the first `{` or `[`.
    static func repaired(_ prefix: String) -> String? {
        enum Container { case object, array }
        // Where an object is: waiting for a key, for its colon, for a value, or after one.
        enum Expect { case key, colon, value, comma }
        var stack: [(container: Container, expect: Expect)] = []
        var safeEnd: String.Index?
        var safeStack: [Container] = []
        var inString = false, isKey = false, escaped = false
        var scalarStart: String.Index?
        var started = false
        var rootStart = prefix.startIndex

        func markSafe(_ end: String.Index) {
            safeEnd = end
            safeStack = stack.map(\.container)
        }
        /// A value just ended in the container on top.
        func valueEnded(at end: String.Index) {
            if !stack.isEmpty { stack[stack.count - 1].expect = .comma }
            markSafe(end)
        }

        var index = prefix.startIndex
        while index < prefix.endIndex {
            let character = prefix[index]
            let next = prefix.index(after: index)
            if inString {
                if escaped { escaped = false } else if character == "\\" { escaped = true } else if character == "\"" {
                    inString = false
                    if isKey {
                        if !stack.isEmpty { stack[stack.count - 1].expect = .colon }
                    } else {
                        valueEnded(at: next)
                    }
                }
                index = next
                continue
            }
            if let start = scalarStart {
                // A number or literal ends at the first character that can't be in it.
                if character.isLetter || character.isNumber || "+-.".contains(character) {
                    index = next
                    continue
                }
                let scalar = String(prefix[start..<index])
                scalarStart = nil
                guard (try? JSONSerialization.jsonObject(with: Data(scalar.utf8), options: [.fragmentsAllowed])) != nil else { return nil }
                valueEnded(at: index)
            }
            switch character {
            case "{", "[":
                guard started || stack.isEmpty else { break }
                if !started { rootStart = index }
                started = true
                stack.append((character == "{" ? .object : .array, character == "{" ? .key : .value))
                markSafe(next)
            case "}", "]":
                guard !stack.isEmpty else { return nil }
                stack.removeLast()
                valueEnded(at: next)
                if stack.isEmpty { return String(prefix[rootStart..<next]) }
            case "\"":
                guard started else { break }
                inString = true
                isKey = stack.last?.container == .object && stack.last?.expect == .key
            case ":":
                if !stack.isEmpty { stack[stack.count - 1].expect = .value }
            case ",":
                if let top = stack.last { stack[stack.count - 1].expect = top.container == .object ? .key : .value }
            default:
                if started, !character.isWhitespace { scalarStart = index }
            }
            index = next
        }
        guard let safeEnd else { return nil }
        var text = String(prefix[rootStart..<safeEnd])
        // A comma left dangling before the cut is dropped.
        while let last = text.last, last == "," || last.isWhitespace { text.removeLast() }
        for container in safeStack.reversed() { text.append(container == .object ? "}" : "]") }
        return text
    }
}

/// A streamed reply that arrived as a tool call (`<invoke name="respond">`)
/// instead of the JSON object that was asked for. Read back as JSON when the
/// parameters carry it, so that call can be used and is not requested again.
enum ToolCallMarkup {
    static func looksLikeToolCall(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("{"), !trimmed.hasPrefix("[") else { return false }
        let lower = trimmed.lowercased()
        let openings = ["<invoke", "<function_calls", "<function_call", "<tool_call"]
        if openings.contains(where: { lower.contains($0) }) { return true }
        // The opening tag is still arriving ("<", "<inv", …).
        return lower.hasPrefix("<") && openings.contains { $0.hasPrefix(lower) }
    }

    static func isComplete(_ text: String) -> Bool {
        ["</invoke>", "</function_calls>", "</function_call>", "</tool_call>"].contains {
            text.range(of: $0, options: .caseInsensitive) != nil
        }
    }

    /// The JSON object the tool call was sending, or nil when it isn't recoverable.
    static func jsonObject(in text: String) -> String? {
        guard looksLikeToolCall(text) else { return nil }
        let parameters = parameterBodies(in: text)
        guard !parameters.isEmpty else { return nil }
        if parameters.count == 1, let object = jsonValue(parameters[0].body) as? [String: Any] {
            return encode(object)
        }
        let wrappers = ["response", "json", "result", "answer", "data", "output"]
        for parameter in parameters where wrappers.contains(parameter.name.lowercased()) {
            if let object = jsonValue(parameter.body) as? [String: Any], object["parts"] != nil {
                return encode(object)
            }
        }
        var object: [String: Any] = [:]
        for parameter in parameters {
            object[parameter.name] = jsonValue(parameter.body)
        }
        return encode(object)
    }

    private static func parameterBodies(in text: String) -> [(name: String, body: String)] {
        var found: [(name: String, body: String)] = []
        var search = text.startIndex
        while search < text.endIndex,
              let open = text.range(of: "<parameter", options: .caseInsensitive, range: search..<text.endIndex) {
            guard let tagEnd = text.range(of: ">", range: open.upperBound..<text.endIndex) else { break }
            let tag = String(text[open.upperBound..<tagEnd.lowerBound])
            let name = attribute("name", in: tag) ?? "value"
            if tag.trimmingCharacters(in: .whitespaces).hasSuffix("/") {
                found.append((name, ""))
                search = tagEnd.upperBound
                continue
            }
            guard let close = text.range(of: "</parameter>", options: .caseInsensitive, range: tagEnd.upperBound..<text.endIndex) else { break }
            found.append((name, String(text[tagEnd.upperBound..<close.lowerBound])))
            search = close.upperBound
        }
        return found
    }

    private static func attribute(_ name: String, in tag: String) -> String? {
        for quote in ["\"", "'"] {
            guard let start = tag.range(of: name + "=" + quote, options: .caseInsensitive) else { continue }
            let rest = tag[start.upperBound...]
            guard let end = rest.range(of: quote) else { continue }
            return String(rest[..<end.lowerBound])
        }
        return nil
    }

    private static func jsonValue(_ body: String) -> Any {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = parsedJSON(trimmed) { return value }
        let decoded = decodeEntities(trimmed)
        if decoded != trimmed, let value = parsedJSON(decoded) { return value }
        if decoded.isEmpty { return NSNull() }
        return decoded
    }

    private static func parsedJSON(_ text: String) -> Any? {
        var text = text
        if text.hasPrefix("<![CDATA[") && text.hasSuffix("]]>") {
            text = String(text.dropFirst("<![CDATA[".count).dropLast("]]>".count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let data = text.data(using: .utf8), !text.isEmpty else { return nil }
        return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    /// Ampersand first, so `&amp;quot;` becomes a quote and not the word amp.
    private static func decodeEntities(_ text: String) -> String {
        var text = text
        for (entity, character) in [("&amp;", "&"), ("&quot;", "\""), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">")] {
            text = text.replacingOccurrences(of: entity, with: character)
        }
        return text
    }

    private static func encode(_ object: [String: Any]) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return nil }
        return text
    }
}

/// What to do with the reply so far while it streams. Tool-call markup is held
/// back until it can be read as JSON, and rejected once it is finished and can't.
enum StreamedReply {
    enum Event: Equatable {
        case forward
        case hold
        case json(String)
        case reject
    }

    static func event(for content: String) -> Event {
        guard ToolCallMarkup.looksLikeToolCall(content) else { return .forward }
        if ToolCallMarkup.isComplete(content) {
            if let json = ToolCallMarkup.jsonObject(in: content) { return .json(json) }
            return .reject
        }
        return .hold
    }
}

/// A solution reply the model didn't quite close: a missing value becomes null,
/// and a card object that still isn't JSON is dropped. The rest of the reply stays.
enum SolutionJSON {
    static func repaired(_ text: String) -> String {
        droppingBrokenCards(fillingMissingValues(closingSlippedBrackets(text)))
    }

    /// Bracket slips: `["a", "b", "answer": {...}]` where the array was never
    /// closed before the next key, and a `}` closing an array or a `]` closing an
    /// object. Valid JSON is left as it is.
    static func closingSlippedBrackets(_ text: String) -> String {
        let characters = Array(text)
        var result = ""
        var stack: [Character] = []
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if character == "\"" {
                var end = index + 1
                var escaped = false
                while end < characters.count {
                    if escaped { escaped = false } else if characters[end] == "\\" { escaped = true } else if characters[end] == "\"" { break }
                    end += 1
                }
                var after = end + 1
                while after < characters.count, characters[after].isWhitespace { after += 1 }
                let isKey = after < characters.count && characters[after] == ":"
                if isKey, stack.last == "[" {
                    // A key inside an array: the array ended before it.
                    while stack.last == "[" {
                        stripTrailingComma(&result)
                        result.append("]")
                        stack.removeLast()
                    }
                    result.append(",")
                }
                result.append(contentsOf: characters[index..<min(end + 1, characters.count)])
                index = end + 1
                continue
            }
            switch character {
            case "{", "[":
                stack.append(character)
                result.append(character)
            case "}", "]":
                // A closer that doesn't match what is open is the other kind's: `[... }` and `{... ]`.
                let wanted: Character = stack.last == "[" ? "]" : (stack.last == "{" ? "}" : character)
                if !stack.isEmpty { stack.removeLast() }
                result.append(wanted)
            default:
                result.append(character)
            }
            index += 1
        }
        return result
    }

    private static func stripTrailingComma(_ text: inout String) {
        var trimmed = text
        while let last = trimmed.last, last.isWhitespace { trimmed.removeLast() }
        if trimmed.last == "," { trimmed.removeLast() }
        text = trimmed
    }

    /// `"latex": }` and `"latex":,` become `"latex": null`.
    private static func fillingMissingValues(_ text: String) -> String {
        var result = ""
        var inString = false
        var escaped = false
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if inString {
                result.append(character)
                if escaped { escaped = false } else if character == "\\" { escaped = true } else if character == "\"" { inString = false }
                index = text.index(after: index)
                continue
            }
            if character == "\"" {
                inString = true
                result.append(character)
                index = text.index(after: index)
                continue
            }
            if character == ":" {
                result.append(":")
                var cursor = text.index(after: index)
                var spaces = ""
                while cursor < text.endIndex, text[cursor].isWhitespace {
                    spaces.append(text[cursor])
                    cursor = text.index(after: cursor)
                }
                if cursor == text.endIndex || ",}]".contains(text[cursor]) {
                    result.append(" null")
                    index = cursor
                    continue
                }
                result.append(spaces)
                index = cursor
                continue
            }
            result.append(character)
            index = text.index(after: index)
        }
        return result
    }

    /// Each `"cards"` array keeps only the objects that parse. A broken one is omitted.
    private static func droppingBrokenCards(_ text: String) -> String {
        var output = ""
        var index = text.startIndex
        var inString = false
        var escaped = false
        while index < text.endIndex {
            let character = text[index]
            if inString {
                output.append(character)
                if escaped { escaped = false } else if character == "\\" { escaped = true } else if character == "\"" { inString = false }
                index = text.index(after: index)
                continue
            }
            if character == "\"", text[index...].hasPrefix("\"cards\"") {
                let afterKey = text.index(index, offsetBy: "\"cards\"".count)
                var cursor = afterKey
                while cursor < text.endIndex, text[cursor].isWhitespace { cursor = text.index(after: cursor) }
                if cursor < text.endIndex, text[cursor] == ":" {
                    cursor = text.index(after: cursor)
                    while cursor < text.endIndex, text[cursor].isWhitespace { cursor = text.index(after: cursor) }
                    if cursor < text.endIndex, text[cursor] == "[" {
                        output.append(contentsOf: text[index..<cursor])
                        let repaired = repairedCardArray(text, openBracket: cursor)
                        output.append(repaired.array)
                        index = repaired.end
                        continue
                    }
                }
            }
            if character == "\"" { inString = true }
            output.append(character)
            index = text.index(after: index)
        }
        return output
    }

    private static func repairedCardArray(_ text: String, openBracket: String.Index) -> (array: String, end: String.Index) {
        var kept: [String] = []
        var index = text.index(after: openBracket)
        while index < text.endIndex {
            while index < text.endIndex, text[index].isWhitespace || text[index] == "," {
                index = text.index(after: index)
            }
            guard index < text.endIndex else { break }
            if text[index] == "]" {
                return ("[" + kept.joined(separator: ",") + "]", text.index(after: index))
            }
            guard text[index] == "{" else { break }
            guard let object = scanContainer(text, from: index) else {
                return ("[" + kept.joined(separator: ",") + "]", text.endIndex)
            }
            if let cleaned = parsedObject(object.slice) { kept.append(cleaned) }
            index = object.end
        }
        return ("[" + kept.joined(separator: ",") + "]", index)
    }

    private static func scanContainer(_ text: String, from open: String.Index) -> (slice: String, end: String.Index)? {
        var depth = 0
        var inString = false
        var escaped = false
        var index = open
        while index < text.endIndex {
            let character = text[index]
            let next = text.index(after: index)
            if inString {
                if escaped { escaped = false } else if character == "\\" { escaped = true } else if character == "\"" { inString = false }
                index = next
                continue
            }
            if character == "\"" { inString = true }
            else if character == "{" { depth += 1 }
            else if character == "}" {
                depth -= 1
                if depth == 0 { return (String(text[open..<next]), next) }
            }
            index = next
        }
        return nil
    }

    private static func parsedObject(_ slice: String) -> String? {
        if isJSONObject(slice) { return slice }
        let cleaned = removingTrailingCommas(slice)
        return isJSONObject(cleaned) ? cleaned : nil
    }

    private static func isJSONObject(_ slice: String) -> Bool {
        guard let data = slice.data(using: .utf8),
              (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return false }
        return true
    }

    /// `{"latex":"x",}` is still that card.
    private static func removingTrailingCommas(_ text: String) -> String {
        var result = ""
        var inString = false
        var escaped = false
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            if inString {
                result.append(character)
                if escaped { escaped = false } else if character == "\\" { escaped = true } else if character == "\"" { inString = false }
                index = text.index(after: index)
                continue
            }
            if character == "\"" { inString = true; result.append(character); index = text.index(after: index); continue }
            if character == "," {
                var cursor = text.index(after: index)
                while cursor < text.endIndex, text[cursor].isWhitespace { cursor = text.index(after: cursor) }
                if cursor < text.endIndex, text[cursor] == "}" {
                    index = cursor
                    continue
                }
            }
            result.append(character)
            index = text.index(after: index)
        }
        return result
    }
}

/// What has arrived of the part being solved: its answer once complete, the
/// passages it quotes, the paragraphs written so far.
struct StreamedPart: Equatable {
    var answerText: String?
    var answerLatex: String?
    var evidence: [Evidence] = []
    var paragraphs: [String] = []
    /// The reply wrote "evidence" as null or reached the answer without it: not a text answer.
    var hasNoEvidence = false

    struct Evidence: Equatable {
        var quote: String
        var source: String?
        var point: String?
        var why: String?
    }

    /// The part labelled `label` (else the first) in a partial solution.
    init?(partialSolution content: String, label: String?) {
        guard let root = PartialJSON.value(of: content) as? [String: Any],
              let parts = root["parts"] as? [[String: Any]], !parts.isEmpty else { return nil }
        let part = parts.first { ($0["label"] as? String) == label } ?? parts[0]
        if let answer = part["answer"] as? [String: Any], let text = answer["text"] as? String, !text.isEmpty {
            answerText = text
        } else if let text = part["answer"] as? String, !text.isEmpty {
            answerText = text
        }
        if let latex = part["answerLatex"] as? String, !latex.isEmpty { answerLatex = latex }
        if let items = part["evidence"] as? [[String: Any]] {
            evidence = items.compactMap { item in
                guard let quote = item["quote"] as? String, !quote.isEmpty else { return nil }
                return Evidence(quote: quote, source: item["source"] as? String, point: item["point"] as? String, why: item["why"] as? String)
            }
        }
        paragraphs = (part["paragraphs"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }
        hasNoEvidence = part["evidence"] is NSNull || (part["evidence"] == nil && (answerText != nil || part["cards"] != nil))
    }
}
