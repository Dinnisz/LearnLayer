//
//  ProblemSolution.swift
//  LearnLayer
//

import Foundation

/// The model's worked solution for one group of exam questions (I.1, I.2,
/// I.3…), solved together so later parts build on earlier results. The app
/// shows it a hint or a step at a time, and checks the student's own answers
/// against `answer.expression`.
struct ProblemSolution: Codable {
    var subject: String
    var parts: [Part]
    /// Physics checks the app evaluates before trusting the answers.
    var checks: [ExplanationScript.Check]
    /// A curve worth drawing (e.g. E_z and V against z), or nil.
    var graph: ExplanationScript.Graph?
    /// Some part depends on a figure the model could not read.
    var needsFigure: Bool
    /// For a timing diagram to fill in: the levels and the circuit behind them.
    var timing: TimingAnswer?
    /// How the model read the figure (components, values, connections), shown so the student can check it.
    var figure: String?
    /// Formulas the solution relies on, kept at hand beside it.
    var formulas: [Formula]?
    /// The question as read from its picture, typeset by the app (see `QuestionTranscription`).
    var question: QuestionTranscription?

    /// Formulas a step of this part actually names or writes. A formula that
    /// only another part of the group uses stays off this part's stage.
    func formulas(for part: Part) -> [Formula] {
        let haystack = ([part.asks, part.hint, part.answer.text, part.answerLatex ?? ""]
            + part.steps
            + (part.cards ?? []).flatMap { [$0.title, $0.note ?? "", $0.latex] }
        ).joined(separator: "\n")
        return (formulas ?? []).filter { FormulaUse.isReferenced(name: $0.name, latex: $0.latex, in: haystack) }
    }

    /// Formulas a step actually names or writes. The rest stay off the stage.
    var formulasAtHand: [Formula] {
        let haystack = parts.map { part in
            ([part.asks, part.hint, part.answer.text, part.answerLatex ?? ""]
                + part.steps
                + (part.cards ?? []).flatMap { [$0.title, $0.note ?? "", $0.latex] }
            ).joined(separator: "\n")
        }.joined(separator: "\n")
        return (formulas ?? []).filter { FormulaUse.isReferenced(name: $0.name, latex: $0.latex, in: haystack) }
    }
    /// A drawing would help: something varies (a function, motion, a field) or
    /// a student would sketch what the exam doesn't print. Decides "Draw It".
    var drawing = false
    /// Kept so a reply that still includes it can be read. It does not choose
    /// the model and it does not escalate.
    var confidence: Double? = nil

    /// Languages, literature and philosophy are never drawn, whatever the model says.
    var subjectAllowsDrawing: Bool {
        let subject = subject.lowercased()
        let neverDrawn = [
            "portugu", "english", "inglês", "ingles", "french", "francês", "frances", "français", "german", "alemão",
            "spanish", "espanhol", "español", "latin", "latim", "língua", "lingua", "language", "literat",
            "filosof", "philosoph",
        ]
        return !neverDrawn.contains { subject.contains($0) }
    }

    var canDraw: Bool { drawing && subjectAllowsDrawing }

    /// The model said a figure is missing, but the question does not depend on
    /// one: Portuguese, French, English or Philosophy, or a written answer from
    /// a text that is not led by a diagram.
    func ignoresMissingFigure(questionText: String) -> Bool {
        if Self.isLanguageOrPhilosophy(subject) { return true }
        let calculates = parts.contains { part in
            part.answer.expression != nil || part.equation != nil || part.signTable != nil
                || part.complex != nil || part.space != nil
        }
        if calculates { return false }
        if parts.contains(where: { $0.evidence?.isEmpty == false || $0.paragraphs?.isEmpty == false }) { return true }
        return Self.isDocumentQuestion(questionText) && !Self.isDiagramLed(questionText)
    }

    /// Portuguese and English names of the same subject. "French" does not
    /// contain "franc" (Francês / Français do), so both stems are listed.
    private static func isLanguageOrPhilosophy(_ subject: String) -> Bool {
        let name = subject.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        let stems = [
            "portugu", // Português, Portuguese
            "ingles", "english",
            "franc", "french",
            "filosof", "philosoph",
        ]
        return stems.contains { name.contains($0) }
    }

    /// "o texto", "le document" — not "contexto", which only contains the letters.
    private static func isDocumentQuestion(_ text: String) -> Bool {
        let folded = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        let pattern = #"\b(textos?|textes?|excertos?|extraits?|documentos?|documents?|poemas?|poemes?|cantigas?|passages?|extracts?)\b"#
        return folded.range(of: pattern, options: .regularExpression) != nil
    }

    /// The stem sends the student to a printed diagram, so a missing figure is real.
    private static func isDiagramLed(_ text: String) -> Bool {
        var folded = text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
        for phrase in ["figura de estilo", "figura de retorica", "figure de style", "figure of speech", "rhetorical figure"] {
            folded = folded.replacingOccurrences(of: phrase, with: " ")
        }
        if folded.contains("figura seguinte") || folded.contains("figure below") || folded.contains("figura abaixo") { return true }
        let pattern = #"\b(observe|observa|na|da|a partir da|from the|in the|see the)\s+(?:(?:a|o|the)\s+)?(figura|figure|grafico|diagrama|diagram)\b"#
        return folded.range(of: pattern, options: .regularExpression) != nil
    }

    struct Formula: Codable {
        var name: String
        var latex: String
    }

    struct Part: Codable {
        /// The label as printed: "I.1".
        var label: String
        /// The topic it tests ("Lei de Gauss"), for the student's weak spots.
        var topic: String?
        /// What the part asks, in one sentence.
        var asks: String
        /// One hint that doesn't give the answer away.
        var hint: String
        var steps: [String]
        var answer: Answer
        /// Labels of earlier parts whose results this one uses.
        var uses: [String]
        /// Questions a student might ask next ("Why is V₅ = 0?").
        var followUps: [String]?
        /// The same solution as typeset step cards (LaTeX), when the model gives them.
        var cards: [Card]?
        /// The final answer in LaTeX, shown boxed.
        var answerLatex: String?
        /// When the part asks for a function solving a differential equation:
        /// that equation, so any correct answer is accepted.
        var equation: DifferentialEquation?
        /// For monotony, extrema, concavity, a function's sign or an
        /// inequality with products or quotients: the table, checked by the app.
        var signTable: SignTable?
        /// For continuity at a point: the two branches, drawn by the app.
        var continuity: Continuity?
        /// For a question answered from a text or document: the passages it rests on.
        var evidence: [Evidence]?
        /// The written answer, paragraph by paragraph, each with the evidence it uses.
        var paragraphs: [AnswerParagraph]?
        /// What the figure should show ("complex", "space"…), when the
        /// question's words don't say (see `FigureTopic`).
        var figureTopic: String?
        /// For complex numbers: z and the power asked, drawn by the app.
        var complex: ComplexFigure?
        /// For an Oxyz frame: the points, line and plane, drawn by the app.
        var space: SpaceFigure?
    }

    /// A passage the answer rests on: the exact words, where they are, the
    /// point they make and why it matters for the question.
    struct Evidence: Codable, Equatable {
        /// An exact excerpt of the source, at most about 25 words.
        var quote: String
        /// "Texto A", "Documento 1", "linhas 3-5".
        var source: String?
        /// The point, in at most about 12 words.
        var point: String
        /// Why it answers the question, in one sentence.
        var why: String
    }

    struct AnswerParagraph: Codable, Equatable {
        var text: String
        /// Indices into `evidence` of the points this paragraph uses.
        var uses: [Int]

        init(text: String, uses: [Int]) {
            self.text = text
            self.uses = uses
        }

        private enum CodingKeys: String, CodingKey { case text, uses }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
            uses = (try? container.decodeIfPresent([Int].self, forKey: .uses)) ?? []
        }
    }

    /// One step of a worked solution: a short title, a sentence or two on
    /// why the step is taken, its formula (empty for a step in words), and
    /// optional side-by-side sub-results.
    struct Card: Codable {
        var title: String
        /// Why: the justification the marking scheme asks for.
        var note: String?
        var latex: String
        var branches: [Branch]?
        /// The data this step uses, copied word for word from the statement
        /// ("v0 = 12 m/s"), underlined there while the step is open. Nil in
        /// answers written before the field existed.
        var quotes: [String]?
        /// What the mascot says for this step: the idea behind it, the usual mistake, the
        /// intuition, in spoken words. Never the written text read back. Nil in answers
        /// written before the field existed (the title and note are then read).
        var say: String?
        /// Key words of the question, copied word for word, underlined while the step is
        /// explained: the ideas the step turns on, where `quotes` are its data.
        var highlight: [String]?
        /// The spot in the question's crop the step is about, with a mark and a short label.
        var focus: Focus?
        /// For a 3D figure beside the steps: the turn to show it at while this step is
        /// explained, in degrees about the vertical. Nil lets it spin slowly by itself.
        var yaw: Double?
        /// For a 3D figure built in parts (a circuit): the part this step is about, by id,
        /// raised while the rest dims. Not `highlight`, which holds the question's key words.
        var figureHighlight: String?
        /// For a 3D figure built in parts: how many of them (in order) are on the board while
        /// this step is explained. Nil shows them all.
        var assembleStep: Int?

        init(
            title: String, note: String? = nil, latex: String = "", branches: [Branch]? = nil, quotes: [String]? = nil,
            say: String? = nil, highlight: [String]? = nil, focus: Focus? = nil, yaw: Double? = nil,
            figureHighlight: String? = nil, assembleStep: Int? = nil
        ) {
            self.title = title
            self.note = note
            self.latex = LatexText.tightConnectives(latex)
            self.branches = branches
            self.quotes = quotes
            self.say = say
            self.highlight = highlight
            self.focus = focus
            self.yaw = yaw
            self.figureHighlight = figureHighlight
            self.assembleStep = assembleStep
        }

        private enum CodingKeys: String, CodingKey {
            case title, note, latex, branches, quotes, say, highlight, focus, yaw, figureHighlight, assembleStep
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
            note = try? container.decodeIfPresent(String.self, forKey: .note)
            // Written as the morph and the typeset line both lay it out.
            latex = LatexText.tightConnectives((try? container.decodeIfPresent(String.self, forKey: .latex)) ?? "")
            branches = try? container.decodeIfPresent([Branch].self, forKey: .branches)
            quotes = try? container.decodeIfPresent([String].self, forKey: .quotes)
            say = try? container.decodeIfPresent(String.self, forKey: .say)
            highlight = try? container.decodeIfPresent([String].self, forKey: .highlight)
            focus = try? container.decodeIfPresent(Focus.self, forKey: .focus)
            // A number or a numeric string ("90"); anything else is no turn.
            yaw = (try? container.decodeIfPresent(PremadeFigure.PremadeValue.self, forKey: .yaw))?.number.flatMap { $0.isFinite ? $0 : nil }
            figureHighlight = (try? container.decodeIfPresent(String.self, forKey: .figureHighlight))
                .flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0.trimmingCharacters(in: .whitespaces) }
            // A whole number of parts, as a number or a numeric string; anything else shows them all.
            assembleStep = (try? container.decodeIfPresent(PremadeFigure.PremadeValue.self, forKey: .assembleStep))?.number
                .flatMap { $0.isFinite && $0 >= 0 && $0 <= 1000 && $0 == $0.rounded() ? Int($0) : nil }
        }
    }

    /// A region of the question's crop and how to point at it. The box is normalised: x and y
    /// from the crop's top-left, all four in 0...1 of its width and height.
    struct Focus: Codable, Equatable {
        var x: Double
        var y: Double
        var w: Double
        var h: Double
        /// "circle" or "arrow"; anything else is a circle.
        var mark: String?
        /// A short label for what is there ("v₀ = 12 m/s", "the slope"), a few words.
        var note: String?
        /// "question" (the default) or "statement": which lifted crop the box is in.
        var on: String?
    }

    struct Branch: Codable {
        var title: String
        var latex: String
    }

    struct Answer: Codable {
        /// The result as the student would write it, in Unicode.
        var text: String
        /// The same result in ASCII for checking ("sigma/(2*eps0)*(sqrt(R^2+z^2)-abs(z))"), or nil when it is not a formula.
        var expression: String?

        init(text: String, expression: String?) {
            self.text = text
            self.expression = Self.formula(expression)
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            text = try container.decode(String.self, forKey: .text)
            expression = Self.formula(try container.decodeIfPresent(String.self, forKey: .expression))
        }

        /// A model that cannot write JSON null writes the word: that is no formula (it was plotted as a curve).
        private static func formula(_ raw: String?) -> String? {
            guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty, !["null", "none", "nil", "n/a", "-"].contains(raw.lowercased()) else { return nil }
            return raw
        }
    }

    /// The part with this label, however the brackets are written ("c)", "(c)", "c").
    func part(_ label: String) -> Part? {
        parts.first { $0.label == label } ?? parts.first { Self.plain($0.label) == Self.plain(label) }
    }

    private static func plain(_ text: String) -> String {
        text.lowercased().filter { !"()[]. ".contains($0) }
    }

    /// Only the parts that were asked for. A picture of a whole page can show
    /// other questions, and the model may answer those too; they are dropped.
    /// Left whole when none of the labels match, so a relabelled answer survives.
    func restricted(to labels: [String]) -> ProblemSolution {
        guard !labels.isEmpty else { return self }
        let kept = parts.filter { part in labels.contains { $0 == part.label || Self.plain($0) == Self.plain(part.label) } }
        guard !kept.isEmpty, kept.count < parts.count else { return self }
        var copy = self
        copy.parts = kept
        return copy
    }
}

// Read answers tolerantly: when the schema can't be enforced, a missing
// field becomes empty instead of failing the whole answer.
extension ProblemSolution {
    // In the order the reply is written (see ProblemPrompt).
    private enum CodingKeys: String, CodingKey {
        case question, subject, figure, parts, checks, graph, needsFigure, timing, formulas, drawing, confidence
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        subject = try container.decodeIfPresent(String.self, forKey: .subject) ?? ""
        if let blocks = try? container.decodeIfPresent([QuestionTranscription.Block].self, forKey: .question) {
            question = QuestionTranscription(blocks: blocks)
        }
        parts = try container.decode([Part].self, forKey: .parts)
        checks = (try? container.decodeIfPresent([ExplanationScript.Check].self, forKey: .checks)) ?? []
        graph = try? container.decodeIfPresent(ExplanationScript.Graph.self, forKey: .graph)
        needsFigure = (try? container.decodeIfPresent(Bool.self, forKey: .needsFigure)) ?? false
        timing = try? container.decodeIfPresent(TimingAnswer.self, forKey: .timing)
        figure = try? container.decodeIfPresent(String.self, forKey: .figure)
        formulas = try? container.decodeIfPresent([Formula].self, forKey: .formulas)
        drawing = (try? container.decodeIfPresent(Bool.self, forKey: .drawing)) ?? false
        confidence = try? container.decodeIfPresent(Double.self, forKey: .confidence)
    }
}

extension ProblemSolution.Part {
    // In the order the reply is written (see ProblemPrompt).
    private enum CodingKeys: String, CodingKey {
        case label, topic, figureTopic, asks, evidence, paragraphs, answer, answerLatex, cards
        case equation, hint, steps, uses, followUps, signTable, continuity, complex, space
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        label = try container.decode(String.self, forKey: .label)
        topic = try? container.decodeIfPresent(String.self, forKey: .topic)
        // Only a differential equation: an ordinary one would send the attempt to the wrong check.
        equation = (try? container.decodeIfPresent(DifferentialEquation.self, forKey: .equation))?.flatMap { $0.isDifferential ? $0 : nil }
        asks = try container.decodeIfPresent(String.self, forKey: .asks) ?? ""
        hint = try container.decodeIfPresent(String.self, forKey: .hint) ?? ""
        steps = try container.decodeIfPresent([String].self, forKey: .steps) ?? []
        if let text = try? container.decodeIfPresent(String.self, forKey: .answer) {
            answer = ProblemSolution.Answer(text: text, expression: nil)
        } else {
            answer = (try? container.decodeIfPresent(ProblemSolution.Answer.self, forKey: .answer)) ?? .init(text: "", expression: nil)
        }
        uses = (try? container.decodeIfPresent([String].self, forKey: .uses)) ?? []
        followUps = try? container.decodeIfPresent([String].self, forKey: .followUps)
        cards = Self.lossyCards(from: container)
        answerLatex = try? container.decodeIfPresent(String.self, forKey: .answerLatex)
        signTable = try? container.decodeIfPresent(SignTable.self, forKey: .signTable)
        continuity = try? container.decodeIfPresent(Continuity.self, forKey: .continuity)
        evidence = try? container.decodeIfPresent([ProblemSolution.Evidence].self, forKey: .evidence)
        paragraphs = try? container.decodeIfPresent([ProblemSolution.AnswerParagraph].self, forKey: .paragraphs)
        figureTopic = try? container.decodeIfPresent(String.self, forKey: .figureTopic)
        complex = try? container.decodeIfPresent(ComplexFigure.self, forKey: .complex)
        space = try? container.decodeIfPresent(SpaceFigure.self, forKey: .space)
    }

    /// One bad card is dropped. The cards around it stay.
    private static func lossyCards(from container: KeyedDecodingContainer<CodingKeys>) -> [ProblemSolution.Card]? {
        guard container.contains(.cards) else { return nil }
        if (try? container.decodeNil(forKey: .cards)) == true { return nil }
        guard var array = try? container.nestedUnkeyedContainer(forKey: .cards) else { return nil }
        var cards: [ProblemSolution.Card] = []
        while !array.isAtEnd {
            if let card = try? array.decode(ProblemSolution.Card.self) {
                cards.append(card)
                continue
            }
            guard (try? array.decode(JSONSkip.self)) != nil else { break }
        }
        return cards
    }
}

/// Consumes one JSON value so a card the model mangled doesn't discard the others.
private struct JSONSkip: Decodable {
    init(from decoder: Decoder) throws {
        if let keyed = try? decoder.container(keyedBy: AnyKey.self) {
            for key in keyed.allKeys { _ = try keyed.decode(JSONSkip.self, forKey: key) }
            return
        }
        if var unkeyed = try? decoder.unkeyedContainer() {
            while !unkeyed.isAtEnd { _ = try unkeyed.decode(JSONSkip.self) }
            return
        }
        let single = try decoder.singleValueContainer()
        if single.decodeNil() { return }
        if (try? single.decode(Bool.self)) != nil { return }
        if (try? single.decode(Double.self)) != nil { return }
        if (try? single.decode(String.self)) != nil { return }
        throw DecodingError.dataCorruptedError(in: single, debugDescription: "unreadable value")
    }

    private struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int?
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { self.stringValue = "\(intValue)"; self.intValue = intValue }
    }
}
