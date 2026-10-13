//
//  VoiceTutorReply.swift
//  LearnLayer
//

import Foundation

/// What the tutor says, and the marks drawn while it is said.
struct VoiceTutorReply: Equatable {
    var spoken: String
    var drawing: [VoiceDrawingCommand]

    /// How many marks are on screen at `fraction` of the utterance (0...1).
    /// The first mark is there as speech starts; the rest arrive in order.
    static func revealedCount(commandCount: Int, fraction: Double) -> Int {
        guard commandCount > 0 else { return 0 }
        let clamped = min(max(fraction, 0), 1)
        let step = 1 / Double(commandCount)
        return min(commandCount, Int(clamped / step) + 1)
    }

    /// The JSON object in a model reply. A fence or a sentence around it is ignored.
    /// Commands that are not one of the five marks are dropped, so one bad item
    /// does not throw away the spoken line.
    static func decode(from content: String) throws -> VoiceTutorReply {
        guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}"), start <= end else {
            throw VoiceTutorDecodeError.unreadable
        }
        let slice = String(content[start...end])
        guard let data = slice.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw VoiceTutorDecodeError.unreadable }
        guard let spoken = object["spoken"] as? String else { throw VoiceTutorDecodeError.unreadable }
        let trimmed = spoken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw VoiceTutorDecodeError.emptySpoken }
        let raw = object["drawing"] as? [Any] ?? []
        return VoiceTutorReply(spoken: trimmed, drawing: raw.compactMap(VoiceDrawingCommand.init(json:)))
    }
}

enum VoiceTutorDecodeError: Error, Equatable {
    case unreadable
    case emptySpoken
}

/// A mark the app already knows how to draw: underline, circle, arrow, formula, curve.
enum VoiceDrawingCommand: Equatable {
    case highlight(term: String)
    case circle(term: String)
    case arrow(from: String, to: String)
    case formula(latex: String)
    /// `expression` is ASCII the plotter can read, with one `variable`.
    case plot(expression: String, variable: String, xMin: Double, xMax: Double)

    /// `op`, `type`, or `kind`. Unknown names and empty targets are nil.
    init?(json: Any) {
        guard let object = json as? [String: Any] else { return nil }
        let name = (Self.string(object["op"]) ?? Self.string(object["type"]) ?? Self.string(object["kind"]) ?? "")
            .lowercased()
        switch name {
        case "highlight", "underline":
            guard let term = Self.string(object["term"]) else { return nil }
            self = .highlight(term: term)
        case "circle":
            guard let term = Self.string(object["term"]) else { return nil }
            self = .circle(term: term)
        case "arrow":
            guard let from = Self.string(object["from"]), let to = Self.string(object["to"]) else { return nil }
            self = .arrow(from: from, to: to)
        case "formula", "write":
            guard let latex = Self.string(object["latex"]) ?? Self.string(object["formula"]) ?? Self.string(object["text"]) else {
                return nil
            }
            self = .formula(latex: latex)
        case "plot", "graph", "function":
            guard let expression = Self.string(object["expression"]) else { return nil }
            let variable = Self.string(object["variable"]) ?? "x"
            let xMin = Self.number(object["xMin"]) ?? -5
            let xMax = Self.number(object["xMax"]) ?? 5
            guard xMin.isFinite, xMax.isFinite, xMax > xMin else { return nil }
            self = .plot(expression: expression, variable: variable, xMin: xMin, xMax: xMax)
        default:
            return nil
        }
    }

    private static func string(_ value: Any?) -> String? {
        guard let raw = value as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        if let text = value as? String { return Double(text.replacingOccurrences(of: ",", with: ".")) }
        return nil
    }
}
