//
//  StepRequest.swift
//  LearnLayer
//

import Foundation

/// The student asks for one step of the solution on screen ("explica o ponto 1", "não
/// percebi o passo dois", "explain step 3"): only that step is expanded.
nonisolated enum StepRequest: Equatable, Sendable {
    case number(Int)
    case last

    private static let words: [String: Int] = [
        "um": 1, "uma": 1, "one": 1, "dois": 2, "duas": 2, "two": 2, "tres": 3, "three": 3,
        "quatro": 4, "four": 4, "cinco": 5, "five": 5, "seis": 6, "six": 6, "sete": 7, "seven": 7,
        "oito": 8, "eight": 8, "nove": 9, "nine": 9, "dez": 10, "ten": 10,
    ]
    private static let ordinals: [String: Int] = [
        "primeiro": 1, "primeira": 1, "first": 1, "segundo": 2, "segunda": 2, "second": 2,
        "terceiro": 3, "terceira": 3, "third": 3, "quarto": 4, "quarta": 4, "fourth": 4,
        "quinto": 5, "quinta": 5, "fifth": 5, "sexto": 6, "sexta": 6, "sixth": 6,
        "setimo": 7, "setima": 7, "seventh": 7, "oitavo": 8, "oitava": 8, "eighth": 8,
        "nono": 9, "nona": 9, "ninth": 9, "decimo": 10, "decima": 10, "tenth": 10,
    ]
    private static let nouns = "(?:ponto|passo|etapa|step|point)"

    /// The step the words ask for, or nil. "passo a passo" and "step by step" are not requests.
    static func parse(_ transcript: String) -> StepRequest? {
        let text = transcript.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .replacingOccurrences(of: "º", with: "").replacingOccurrences(of: "ª", with: "")
        if firstMatch(#"\b(?:ultimo|ultima|last|final)\s+"# + nouns + #"\b"#, in: text) != nil {
            return .last
        }
        // "passo 2", "ponto dois", "step three", "passo n.º 2"
        if let found = firstMatch(#"\b"# + nouns + #"\s+(?:n\.?\s*)?(\d{1,2}|[a-z]+)\b"#, in: text, group: 1),
           let number = Int(found) ?? words[found], number > 0 {
            return .number(number)
        }
        // "o segundo passo", "second step", "2.º passo", "2o passo"
        if let found = firstMatch(#"\b(\d{1,2}|[a-z]+)\.?\s*o?\s+"# + nouns + #"\b"#, in: text, group: 1),
           let number = Int(found) ?? ordinals[found], number > 0 {
            return .number(number)
        }
        return nil
    }

    /// The step from 0, when it is one of the `count` there are.
    func index(count: Int) -> Int? {
        switch self {
        case .last: return count > 0 ? count - 1 : nil
        case .number(let number): return (1...max(count, 1)).contains(number) && count > 0 ? number - 1 : nil
        }
    }

    private static func firstMatch(_ pattern: String, in text: String, group: Int = 0) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.range(at: group).location != NSNotFound else { return nil }
        return ns.substring(with: match.range(at: group))
    }
}

/// What a voice turn is told besides the words: which one step to expand, and how the
/// plan wants the explanation to point.
nonisolated enum VoiceTutorDirective {
    /// Expand only this step. `number` counts from 1, as the student says it.
    static func stepDetail(number: Int, total: Int, text: String, hasFigure: Bool) -> String {
        var note = """
            Step to expand: the student asked about step \(number) of \(total) only. Explain \
            ONLY that step, in more detail than the solution shows: why it is done, what each \
            symbol in it stands for, and a tiny numeric example only if it helps (short round \
            numbers, never long scientific notation read aloud). Do not go on to other steps \
            and do not repeat the final result. About four to six short sentences in "spoken", \
            then offer to continue. Stay consistent with the figure description and the steps \
            about where each point and angle is: if the step says α is at B, it is at B in every \
            sentence. Never place it somewhere else first and then correct yourself; work it out \
            before speaking and say it once. Step \(number) reads: \(text)
            """
        note += hasFigure
            ? "\nA figure is on screen: tie the explanation to it with a mark, and when a number or "
                + "a point on the curve matters, draw a \"plot\" with a \"label\" on its \"point\" "
                + "only if the step uses that function."
            : "\nNo figure is on screen: if a quick picture helps, sketch it with arrows between the labels that matter, or draw a "
                + "\"plot\" only when the step uses that function, "
                + "with a \"label\" on its \"point\"."
        return note
    }

    /// The plan's pointer flag as an instruction for the spoken turn. Nil when it says nothing.
    static func pointing(_ plan: ExplanationPlan?, hasFigure: Bool, language: TutorLanguage = .pt) -> String? {
        guard let plan, plan.pointer else { return nil }
        return hasFigure
            ? "Pointing: this student learns from figures. Put the graph or figure first, say "
                + (language == .en ? "\"look at the graph\"" : "\"olha para o gráfico\"") + " (or the figure) and mark the exact part before the algebra."
            : "Pointing: this student learns from figures. Prefer a sketch or a labelled \"point\" on a \"plot\" "
                + "of a function the steps use over a long formula whenever the idea can be drawn."
    }

    /// The notes joined, or nil when there are none.
    static func combine(_ notes: [String?]) -> String? {
        let kept = notes.compactMap { $0 }.filter { !$0.isEmpty }
        return kept.isEmpty ? nil : kept.joined(separator: "\n\n")
    }
}
