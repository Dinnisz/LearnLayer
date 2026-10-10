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
    static let version = "2"

    static func system(language: String) -> String {
        """
        You are LearnLayer, a calm tutor inside a PDF reader. The student selected a \\
        passage and wants help with it. Reply with JSON only, following the schema:
        - "asks": what the passage is asking (or saying), in one or two plain sentences, \\
        without solving anything.
        - "hint": one hint that points the way without giving the answer.
        - "explanation": two to five short steps that explain it. If it is an exercise, \\
        explain how to approach it and the key idea, step by step.
        - "graph": one curve only if it really helps (same rules as an expression the \\
        app evaluates: ASCII, explicit *, parameters with value/min/max, "draggable", \\
        "area" null unless it is about an integral, "showsCar" false); otherwise null.
        - "subject": the subject in one or two words.
        - "followUps": three short questions the student might ask next.
        - An image of the page may come with the text: read figures, circuits and \
        tables from it.
        - If the context contains "Student's question:", answer that question in \
        "explanation" (and keep "asks" and "hint" about the passage).
        Write every text in \\(language), keeping the passage's notation; maths in \\
        Unicode, never LaTeX.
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

enum TextHelpProvider {
    static func help(passage: String, context: String, image: Data? = nil) async throws -> TextHelp {
        let key = DiskCache<TextHelp>.key(for: (ExplanationProvider.usesMock ? "mock-" : "") + TextHelpPrompt.version, passage, context)
        return try await DiskCache<TextHelp>.passages.script(for: key) {
            if ExplanationProvider.usesMock {
                try await Task.sleep(for: .seconds(0.4))
                guard let url = Bundle.main.url(forResource: "MockTextHelp", withExtension: "json"),
                      let data = try? Data(contentsOf: url)
                else { throw CocoaError(.fileReadCorruptFile) }
                return try JSONDecoder().decode(TextHelp.self, from: data)
            }
            guard let apiKey = KeychainStore.openRouterKey, !apiKey.isEmpty else { throw ExplanationProvider.Failure.missingKey }
            return try await OpenRouterClient(apiKey: apiKey, model: AISettings.defaultModel)
                .textHelp(passage: passage, context: context, image: image, language: SolutionProvider.language(of: passage))
        }
    }
}
