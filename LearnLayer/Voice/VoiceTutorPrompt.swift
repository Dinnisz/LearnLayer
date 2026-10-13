//
//  VoiceTutorPrompt.swift
//  LearnLayer
//

import Foundation

/// The spoken turn: short words for the ear, and marks the app draws itself.
enum VoiceTutorPrompt {
    static let version = "1"

    static func system(language: String) -> String {
        """
        You are a tutor speaking to one student. Reply with one JSON object only.

        "spoken": one or two short sentences they will hear, in \(language). \
        Plain words. No Markdown, no LaTeX, no stage directions, no list. \
        Under 400 characters.

        "drawing": the marks you would make on the page while you speak, in that order. \
        Each item has "op" and the other fields null when they do not apply:
        - "highlight": underline a word or short phrase. "term" is that text.
        - "circle": circle a symbol or a short word. "term" is what you circle.
        - "arrow": point from one short label to another. "from" and "to".
        - "formula": write a formula. "latex" is LaTeX.
        - "plot": a single curve the app can draw. "expression" is ASCII \
        (+ - * / ^, sqrt, abs, ln, exp, sin, cos, pi) with every constant already \
        substituted, so the only name is "variable". "xMin" and "xMax" are the interval.

        At most four marks. If the student can work this out, do not give the finished \
        answer: ask one short question, or give one hint, and draw the mark that goes \
        with it. If they ask what a formula means, explain it directly. If they ask you \
        to show the solution, then you may say it.
        """
    }

    static func user(transcript: String, question: String, page: String, subject: String?) -> String {
        var message = ""
        if let subject, !subject.isEmpty { message += "Subject: \(subject)\n\n" }
        message += "Student said:\n" + String(transcript.prefix(2_000))
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !question.isEmpty { message += "\n\nQuestion:\n" + String(question.prefix(8_000)) }
        let page = page.trimmingCharacters(in: .whitespacesAndNewlines)
        if !page.isEmpty { message += "\n\nPage:\n" + String(page.prefix(6_000)) }
        return message
    }

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["spoken", "drawing"],
        "properties": [
            "spoken": ["type": "string"],
            "drawing": [
                "type": "array",
                "maxItems": 4,
                "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["op", "term", "from", "to", "latex", "expression", "variable", "xMin", "xMax"],
                    "properties": [
                        "op": ["type": "string", "enum": ["highlight", "circle", "arrow", "formula", "plot"]],
                        "term": ["type": ["string", "null"]],
                        "from": ["type": ["string", "null"]],
                        "to": ["type": ["string", "null"]],
                        "latex": ["type": ["string", "null"]],
                        "expression": ["type": ["string", "null"]],
                        "variable": ["type": ["string", "null"]],
                        "xMin": ["type": ["number", "null"]],
                        "xMax": ["type": ["number", "null"]],
                    ],
                ],
            ],
        ],
    ]
}

/// Which model speaks. An open question keeps the route it was already given.
/// Otherwise the same rules as a written solution: an equation, a unit, a
/// quantitative subject, or a failed classification is Sonnet; reading is Haiku.
enum VoiceTutorRouting {
    static func modelID(needsStrongModel: Bool) -> String {
        needsStrongModel ? AISettings.strongModel : AISettings.defaultModel
    }
}

/// The question on screen, or the page under it, sent with the transcript.
struct VoiceTutorContext: Equatable {
    var transcript: String
    var questionText: String
    var pageText: String
    var subject: String?
    /// Set when a question is already open, so the turn does not classify it again.
    var knownNeedsStrong: Bool?

    var routingText: String {
        let question = questionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !question.isEmpty { return question }
        return pageText
    }
}

enum VoiceTutorProvider {
    static func reply(for context: VoiceTutorContext) async throws -> VoiceTutorReply {
        if ExplanationProvider.usesMock {
            return VoiceTutorReply(
                spoken: "The letter a is the coefficient.",
                drawing: [.circle(term: "a")]
            )
        }
        guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else {
            throw ExplanationProvider.Failure.missingKey
        }
        let model = try await model(for: context)
        let sample = context.routingText.isEmpty ? context.transcript : context.routingText
        return try await OpenRouterClient(apiKey: apiKey, model: model).voiceTutor(
            transcript: context.transcript,
            question: context.questionText,
            page: context.pageText,
            subject: context.subject,
            language: SolutionProvider.language(of: sample)
        )
    }

    static func model(for context: VoiceTutorContext) async throws -> String {
        if let known = context.knownNeedsStrong {
            return VoiceTutorRouting.modelID(needsStrongModel: known)
        }
        let text = context.routingText.trimmingCharacters(in: .whitespacesAndNewlines)
        // An empty page has nothing to classify. Unknown stays on the strong model.
        guard !text.isEmpty else { return VoiceTutorRouting.modelID(needsStrongModel: true) }
        let outcome = try await SolutionProvider.classifiedRoute(groupText: text, images: [], subject: context.subject)
        return VoiceTutorRouting.modelID(needsStrongModel: outcome.needsStrongModel)
    }
}
