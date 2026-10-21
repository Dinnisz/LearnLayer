//
//  TextHelp.swift
//  LearnLayer
//

import Foundation

/// Help with a selected passage: what it asks, a hint, and an explanation,
/// all from one request so each choice shows at once.
struct TextHelp: Codable {
    var subject: String
    /// What the passage asks or says, in plain words.
    var asks: String
    var hint: String
    /// Short explanation steps.
    var explanation: [String]
    var graph: ExplanationScript.Graph?
    /// Questions a student might ask next.
    var followUps: [String]?
}

extension DiskCache where Value == TextHelp {
    static let passages = DiskCache(fileName: "passages.json", maxEntries: 200)
}

enum TextHelpPrompt {
    static let version = "4"

    static func system(language: String) -> String {
        """
        You are LearnLayer, a calm tutor inside a PDF reader. The student selected a \
        passage and wants help with it. Reply with JSON only, following the schema:
        - "asks": what the passage is asking (or saying), in one or two plain sentences, \
        without solving anything.
        - "hint": one hint that points the way without giving the answer.
        - "explanation": two to five short steps that explain it. If it is an exercise, \
        explain how to approach it and the key idea, step by step.
        - "graph": one curve only if it really helps (same rules as an expression the \
        app evaluates: ASCII, explicit *, parameters with value/min/max, "draggable", \
        "area" null unless it is about an integral, "showsCar" false); otherwise null.
        - "subject": the subject in one or two words.
        - "followUps": three short questions the student might ask next.
        - An image of the page may come with the text: read figures, circuits and \
        tables from it.
        - If the context contains "Student's question:", "explanation" answers ONLY \
        that question, using the "Current part" in the context (its label, what it \
        asks, and its answer). Do not explain a different exercise or a different \
        part, even if the selected passage is about something else. Keep "asks" as \
        that question.
        - If the context starts with "Selected text", the student selected that text \
        (in the question, its statement, or your explanation) and asks about it alone: \
        "explanation" explains just that text and how it serves the current part, \
        without solving the rest of the exercise.
        Write every text in \(language), keeping the passage's notation; maths in \
        Unicode, never LaTeX. Program code goes in a Markdown fence naming its \
        language ("```python\\n…\\n```"), one statement per line with its real \
        indentation.
        """
    }

    static func user(passage: String, context: String) -> String {
        "Selected passage:\n\(passage)\n\nText around it on the page:\n\(context)"
    }

    static let schema: [String: Any] = {
        var graph = (ExplanationPrompt.schema["properties"] as? [String: Any])?["graph"] ?? ["type": "null"]
        if !(graph is [String: Any]) { graph = ["type": "null"] }
        return [
            "type": "object",
            "additionalProperties": false,
            "required": ["subject", "asks", "hint", "explanation", "graph", "followUps"],
            "properties": [
                "subject": ["type": "string"],
                "asks": ["type": "string"],
                "hint": ["type": "string"],
                "explanation": ["type": "array", "items": ["type": "string"]],
                "graph": graph,
                "followUps": ["type": "array", "items": ["type": "string"]],
            ],
        ]
    }()
}

/// The context a follow-up sends with the page, so the reply is about the
/// question the student just asked and the part that is open.
enum TextHelpContext {
    static func followUp(studentQuestion: String, exercise: String, partLabel: String, partAsks: String, partAnswer: String) -> String {
        """
        Student's question: \(studentQuestion)

        The whole exercise:
        \(exercise)

        Current part \(partLabel): \(partAsks)
        Its answer: \(partAnswer)
        """
    }
}

/// The mock file is one kinematics reply. A follow-up is answered from the
/// question in the context, not from that file, unless the file already
/// talks about the same thing.
enum TextHelpMock {
    static func studentQuestion(in context: String) -> String? {
        guard let range = context.range(of: "Student's question:") else { return nil }
        let rest = context[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        let line = rest.split(whereSeparator: \.isNewline).first.map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return line.isEmpty ? nil : line
    }

    static func keyed(_ canned: TextHelp, context: String) -> TextHelp {
        guard let question = studentQuestion(in: context) else { return canned }
        if answers(canned, question: question) { return canned }
        return TextHelp(
            subject: canned.subject,
            asks: question,
            hint: "Stay with this question: \(question)",
            explanation: explanation(for: question),
            graph: nil,
            followUps: []
        )
    }

    static func explanation(for question: String) -> [String] {
        let focus = distinctiveTerms(in: question).joined(separator: ", ")
        return [
            "The question to answer is: \(question)",
            focus.isEmpty
                ? "Stay with this question; do not switch to another exercise."
                : "What matters here is \(focus), from this part of the exercise.",
            "Nothing else on the page answers it.",
        ]
    }

    /// Words that name what the question is about ("E_z", "axis"), not the
    /// question words themselves.
    static func distinctiveTerms(in question: String) -> [String] {
        let stop: Set<String> = [
            "why", "does", "only", "the", "on", "a", "an", "of", "to", "and", "what", "how",
            "is", "in", "for", "this", "that", "with", "from", "do", "where", "when", "which",
            "survive", "por", "que", "como", "para", "uma", "uns", "das", "dos", "com", "não", "nao",
        ]
        var terms: [String] = []
        var token = ""
        func flush() {
            let key = token.lowercased()
            if token.count >= 2, !stop.contains(key), !terms.contains(where: { $0.caseInsensitiveCompare(token) == .orderedSame }) {
                terms.append(token)
            }
            token = ""
        }
        for character in question {
            if character.isLetter || character.isNumber || character == "_" { token.append(character) } else { flush() }
        }
        flush()
        return terms
    }

    private static func answers(_ help: TextHelp, question: String) -> Bool {
        let terms = distinctiveTerms(in: question)
        guard !terms.isEmpty else { return false }
        let body = (help.explanation + [help.asks, help.hint]).joined(separator: " ")
        let hits = terms.filter { body.localizedCaseInsensitiveContains($0) }
        return hits.count >= min(2, terms.count)
    }
}

enum TextHelpProvider {
    /// The passage and its context are both in the key: a selection asked about
    /// is the passage, and it is quoted in the context too.
    static func cacheKey(passage: String, context: String, mock: Bool) -> String {
        DiskCache<TextHelp>.key(for: (mock ? "mock-" : "") + TextHelpPrompt.version, passage, context)
    }

    /// `languageText` picks the reply's language (the passage when nil).
    static func help(passage: String, context: String, image: Data? = nil, languageText: String? = nil) async throws -> TextHelp {
        let key = cacheKey(passage: passage, context: context, mock: ExplanationProvider.usesMock)
        return try await DiskCache<TextHelp>.passages.script(for: key) {
            if ExplanationProvider.usesMock {
                try await Task.sleep(for: .seconds(0.4))
                guard let url = Bundle.main.url(forResource: "MockTextHelp", withExtension: "json"),
                      let data = try? Data(contentsOf: url)
                else { throw CocoaError(.fileReadCorruptFile) }
                let canned = try JSONDecoder().decode(TextHelp.self, from: data)
                return TextHelpMock.keyed(canned, context: context)
            }
            guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
            return try await OpenRouterClient(apiKey: apiKey, model: AISettings.defaultModel)
                .textHelp(passage: passage, context: context, image: image, language: SolutionProvider.language(of: languageText ?? passage))
        }
    }
}
