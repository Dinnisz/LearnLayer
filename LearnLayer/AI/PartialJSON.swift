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
        if let answer = part["answer"] as? [String: Any], let text = answer["text"] as? String, !text.isEmpty { answerText = text }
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
