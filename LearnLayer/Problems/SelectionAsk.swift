//
//  SelectionAsk.swift
//  LearnLayer
//

import CoreGraphics
import Foundation
import Observation
import SwiftUI

/// Where the student selected the text they ask about.
enum SelectionSource: String, CaseIterable {
    /// The lifted exam question.
    case question
    /// The group's statement lifted above it (or a passage on the PDF page).
    case statement
    /// The tutor's own words: the hint, a step, an answer to a follow-up.
    case explanation

    /// How the prompt names it.
    var promptName: String {
        switch self {
        case .question: "question"
        case .statement: "statement"
        case .explanation: "explanation"
        }
    }
}

/// A selection the student asked about: cleaned, capped, and what is sent for it.
/// Asking goes through the follow-up the exercise already has (`TextHelpProvider`,
/// cached and under `-costCap`), or through the voice tutor when a conversation is on.
struct SelectionAsk: Equatable {
    /// Longer selections are cut, so one drag over a page doesn't become a huge prompt.
    static let maximumCharacters = 800
    /// What the heading over the answer quotes.
    static let previewCharacters = 80

    let source: SelectionSource
    /// The selection as sent: cleaned, capped.
    let text: String
    /// The selection was longer than `maximumCharacters` and was cut.
    let isShortened: Bool

    /// Nil when nothing worth asking about is selected (blank, or only punctuation).
    init?(_ raw: String, source: SelectionSource) {
        let cleaned = Self.cleaned(raw)
        guard Self.isMeaningful(cleaned) else { return nil }
        let capped = Self.capped(cleaned, limit: Self.maximumCharacters)
        self.source = source
        text = capped.text
        isShortened = capped.shortened
    }

    // MARK: Cleaning

    /// Invisible characters out, words hyphenated across a line joined, spaces
    /// collapsed, blank lines dropped. Line breaks between lines are kept.
    static func cleaned(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        for invisible in ["\u{00AD}", "\u{200B}", "\u{200C}", "\u{200D}", "\u{FEFF}"] {
            text = text.replacingOccurrences(of: invisible, with: "")
        }
        // "deriva-\nda" → "derivada"; a minus before a new line of maths stays.
        text = text.replacingOccurrences(of: #"(\p{Ll})-[ \t]*\n[ \t]*(\p{Ll})"#, with: "$1$2", options: .regularExpression)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            line.replacingOccurrences(of: #"[ \t\u{00A0}]+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        return lines.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// At least one letter, digit or symbol: "x" or "∫" is worth asking about, "." is not.
    static func isMeaningful(_ text: String) -> Bool {
        let meaningful = CharacterSet.letters.union(.decimalDigits).union(.symbols)
        return text.unicodeScalars.contains { meaningful.contains($0) }
    }

    /// Cut to `limit` characters, at a space when one is near the end, with "…".
    static func capped(_ text: String, limit: Int) -> (text: String, shortened: Bool) {
        guard limit > 0, text.count > limit else { return (text, false) }
        let hard = text.prefix(limit)
        // Back to the last space within the final quarter, so a word isn't cut in half.
        let floor = hard.index(hard.startIndex, offsetBy: limit * 3 / 4)
        let cut = hard[floor...].lastIndex(where: \.isWhitespace).map { hard[..<$0] } ?? hard
        return (cut.trimmingCharacters(in: .whitespacesAndNewlines) + "…", true)
    }

    // MARK: What is sent

    /// The selection on one line, for a question that quotes it.
    var oneLine: String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    /// What the heading over the answer quotes.
    var preview: String {
        Self.capped(oneLine, limit: Self.previewCharacters).text
    }

    /// The student's question, in the prompt's words, on one line.
    var studentQuestion: String {
        "What does this selected text from the \(source.promptName) mean here, and why does it matter for this part: \"\(oneLine)\"?"
    }

    /// What a voice turn says it heard. The tutor always speaks pt-PT.
    var voiceTranscript: String {
        "Explica-me só esta parte que selecionei: «\(oneLine)»"
    }

    /// The follow-up request for an exercise that is open: the selection is the
    /// passage, and the context names it, the question, the exercise and the part.
    func helpRequest(exercise: String, partLabel: String, partAsks: String, partAnswer: String) -> SelectionAskRequest {
        let context = "Selected text (from the \(source.promptName)):\n\(text)\n\n"
            + TextHelpContext.followUp(
                studentQuestion: studentQuestion, exercise: exercise,
                partLabel: partLabel, partAsks: partAsks, partAnswer: partAnswer
            )
        // A short selection ("f'(x)") can't name a language; the exercise can.
        let language = exercise.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? text : exercise
        return SelectionAskRequest(passage: text, context: context, languageText: language)
    }
}

/// One follow-up request for a selection, as `TextHelpProvider.help` takes it.
struct SelectionAskRequest: Equatable {
    let passage: String
    let context: String
    /// The text the reply's language is read from.
    let languageText: String

    var cacheKey: String {
        TextHelpProvider.cacheKey(passage: passage, context: context, mock: ExplanationProvider.usesMock)
    }
}

/// Which flow answers a selection.
enum SelectionAskRoute: Equatable {
    /// The voice tutor says it and draws on the question.
    case voice
    /// The written follow-up under the question.
    case explanation

    /// A conversation the student started with the tutor keeps going by voice;
    /// otherwise the answer is written, as a typed question is.
    static func route(voiceConversationActive: Bool) -> Self {
        voiceConversationActive ? .voice : .explanation
    }
}

/// Points and rects between a lifted block in the view (origin top-left,
/// uniformly scaled) and its PDF page (points, origin bottom-left).
enum SelectionGeometry {
    static func pagePoint(_ point: CGPoint, in frame: CGRect, bounds: CGRect) -> CGPoint {
        guard frame.width > 0, frame.height > 0 else { return CGPoint(x: bounds.minX, y: bounds.maxY) }
        return CGPoint(
            x: bounds.minX + (point.x - frame.minX) / frame.width * bounds.width,
            y: bounds.maxY - (point.y - frame.minY) / frame.height * bounds.height
        )
    }

    static func viewRect(_ rect: CGRect, in frame: CGRect, bounds: CGRect) -> CGRect {
        guard bounds.width > 0, bounds.height > 0 else { return .null }
        let scaleX = frame.width / bounds.width, scaleY = frame.height / bounds.height
        return CGRect(
            x: frame.minX + (rect.minX - bounds.minX) * scaleX,
            y: frame.minY + (bounds.maxY - rect.maxY) * scaleY,
            width: rect.width * scaleX,
            height: rect.height * scaleY
        )
    }
}

/// Which selectable surface holds the selection, so only one "Ask" button
/// shows at a time, and where asking goes.
@Observable
final class SelectionAskCenter {
    private(set) var owner: UUID?
    @ObservationIgnored var handler: ((SelectionAsk) -> Void)?

    func claim(_ id: UUID) { owner = id }

    func release(_ id: UUID) {
        if owner == id { owner = nil }
    }

    func ask(_ selection: SelectionAsk) {
        owner = nil
        handler?(selection)
    }
}

extension EnvironmentValues {
    @Entry var selectionAsk: SelectionAskCenter? = nil
}

/// The small "Ask" pill shown at the end of a selection.
struct SelectionAskButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "questionmark.bubble")
                    .font(.system(size: 11, weight: .semibold))
                Text("Ask")
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.accentColor, in: Capsule())
            .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .help(Text("Ask about the selected text"))
    }
}
