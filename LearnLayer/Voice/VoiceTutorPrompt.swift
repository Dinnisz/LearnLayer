//
//  VoiceTutorPrompt.swift
//  LearnLayer
//

import Foundation
import NaturalLanguage
import os

private let guardLog = Logger(subsystem: "LearnLayer", category: "VoiceTutorGuard")

/// The spoken turn: short words for the ear, and marks the app draws itself.
enum VoiceTutorPrompt {
    static let version = "23"

    /// Added to the user message when the first reply was empty, unreadable, or a word or two.
    static let retryNote = """
        Your previous reply could not be spoken: "spoken" was empty or only a symbol. \
        Answer again in full sentences of plain words, with no LaTeX in "spoken".
        """

    /// Added when the first reply used the whole token budget without an answer.
    static let shortNote = """
        Your previous reply ran out of room. Answer again briefly: at most six short \
        sentences of "spoken" and at most four marks in "drawing".
        """

    static let continuationNote = """
        Your previous JSON was cut off. Continue in pt-PT: return one JSON object whose \
        "spoken" is only the remainder (do not repeat earlier sentences) and whose \
        "drawing" lists only new marks, if any. At most two short sentences.
        """

    /// User text appended when resuming after a truncated model reply.
    static func continuationUser(partialJSON: String, language: TutorLanguage = .pt) -> String {
        """
        \(language == .en ? continuationNote.replacingOccurrences(of: "Continue in pt-PT", with: "Continue in English") : continuationNote)

        Partial JSON so far (continue from here):
        \(String(partialJSON.suffix(4_000)))
        """
    }

    /// A whole step-by-step solution in pt-PT, with up to eight marks, is about 1 500 tokens;
    /// the rest is headroom. A sonnet call at this size stays under \$0.05 (see `estimatedVoiceTutorCallCost`).
    static let initialMaxTokens = 4000
    static let continuationMaxTokens = 1500
    static let maxContinuations = 2

    /// Spoken aloud, in the student's language. The written-answer prompts are separate.
    /// English when Settings chose English (`language` starts with "English"); otherwise the
    /// European Portuguese prompt, with its pt-PT rules ("crusta", the pt-PT examples).
    static func system(language: String) -> String {
        let pt = portugueseSystem
        guard language.lowercased().hasPrefix("english") else { return pt }
        return englishSwaps.reduce(pt) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// The pt-PT phrases of the prompt and what the English prompt says instead.
    static let englishSwaps: [(String, String)] = [
        ("Always write and speak European Portuguese (pt-PT) only, even when the exam or the student's words are in English or another language. Never reply in English.",
         "Always write and speak English only, even when the exam or the student's words are in Portuguese or another language. Never reply in Portuguese."),
        ("natural conversational speech in European Portuguese (pt-PT) only. Never use English, Brazilian Portuguese, or any other language in \"spoken\".",
         "natural conversational speech in English only. Never use Portuguese or any other language in \"spoken\"."),
        ("\"x igual a x zero mais v zero vezes t\"", "\"x equals x zero plus v zero times t\""),
        ("\"v igual a delta x sobre delta t\"", "\"v equals delta x over delta t\""),
        ("a few pt-PT words", "a few English words"),
        ("(\"Boa, este é dos bons.\", \"Vamos por partes.\", \"Isto parece pior do que é.\")",
         "(\"Right, this is a good one.\", \"Let's take it in parts.\", \"This looks worse than it is.\")"),
        ("pt-PT note written next to that point (\"aqui v = 0\", \"máximo\", \"declive = a\")",
         "English note written next to that point (\"here v = 0\", \"maximum\", \"slope = a\")"),
        ("(\"primeiro isolamos o tempo, porque é o que queremos saber\")",
         "(\"first we isolate the time, because that is what we want to know\")"),
        ("(\"o v zero, a velocidade no início, em metros por segundo\")",
         "(\"v zero, the velocity at the start, in metres per second\")"),
        ("(\"olha para este termo\", \"aqui, na figura\")", "(\"look at this term\", \"here, in the figure\")"),
        ("(\"aliás\", \"quer dizer\", \"na verdade\")", "(\"I mean\", \"actually\", \"or rather\")"),
        ("ask in one short pt-PT sentence", "ask in one short English sentence"),
        ("(\"dez elevado a menos dezanove\" and a long mantissa)", "(\"ten to the minus nineteen\" and a long mantissa)"),
        ("(\"cerca de um e meio vezes dez elevado a menos dezanove\", or \"muito pequeno\")",
         "(\"about one and a half times ten to the minus nineteen\", or \"very small\")"),
        (" Terminology: write \"crusta\" (never \"crosta\") for the Earth's crust.", ""),
    ]

    private static var portugueseSystem: String {
        """
        You are a tutor talking with one student. This answer will be spoken aloud. \
        Reply with one JSON object only. \
        Always write and speak European Portuguese (pt-PT) only, even when the exam \
        or the student's words are in English or another language. Never reply in English.

        "spoken": natural conversational speech in European Portuguese (pt-PT) only. \
        Never use English, Brazilian Portuguese, or any other language in "spoken". \
        Short sentences. \
        By default explain the WHOLE solution, from the first step to the final result, in \
        order, with one short sentence per step, about eight to twelve sentences in all. Only when the student asks something \
        specific (one symbol, one step, one doubt) answer just that question: then it is short, \
        at most two to four short sentences in "spoken", then offer to continue. No Markdown, no bullets, \
        and no tables. No raw LaTeX and no symbols in "spoken": say a formula in words, \
        for example "x igual a x zero mais v zero vezes t". Say Greek letters and operators \
        as words: "delta t", "v igual a delta x sobre delta t", "omega", "pi"; never \\text, \
        Δ, a slash or any backslash command. Write numbers and units as \
        they are spoken ("twelve metres per second", not "12 m/s").

        "opening": a few pt-PT words said before "spoken", chosen for this answer and \
        this student, never the same stock phrase every time ("Boa, este é dos bons.", \
        "Vamos por partes.", "Isto parece pior do que é."). At most one short sentence, \
        no markers, no symbols. Use null when an opening adds nothing, for a short \
        answer to a specific doubt, or when "spoken" already starts naturally. \
        Never repeat it at the start of "spoken".

        Mention a page, or "your page", only when the user message includes a Page section \
        with the page text. When it says there is no page, do not invent one and do not say \
        "the equation on your page": talk about the question or the formula itself. \
        When the user message includes "Alínea" and "Work shown on screen", that alínea and \
        its solution steps and figures are already in the message: refer to them; do not claim \
        the page lacks that item.

        Write the JSON keys in this order: "opening", then "drawing", then "spoken", so the \
        marks are ready before the first words are said aloud.

        "drawing": the marks drawn while you speak. \
        Formulas and symbols go only here, never in "spoken". \
        Each item has "op" and the other fields null when they do not apply. \
        Tie every item to the moment it is mentioned: "segment" is the sentence \
        index in "spoken", starting at 0, or "anchor" is a short word or phrase \
        copied exactly from "spoken", without the marker token. Use at least one of them. \
        The mark appears when that phrase is spoken, then fades. \
        In "spoken", write [[n]] immediately before the word that drawing item n \
        refers to. n is that item's index in "drawing", starting at 0. No space \
        between the token and the word: "o mesmo [[1]]a aparece", "the same [[0]]a appears". \
        The token is not Markdown. It is removed before the audio is made and is never spoken. \
        Put it on the mention you mean. A word such as "a" occurs as an article \
        in many languages; [[n]] sits on the symbol, not on the first copy of the word. \
        The word right after [[n]] is the mark. A symbol mark is that one glyph, and its \
        op is circle: "the [[0]]a is how quickly", "o [[0]]a". \
        Never put [[n]] on the word that names the symbol ("[[0]]acceleration", "[[0]]aceleração"). \
        Say the name, then mark the letter: "a aceleração, o [[0]]a". \
        Each time you say that symbol again later, write the same [[n]] before it again, \
        so its mark comes back on that word: "o [[1]]a … esse mesmo [[1]]a", \
        "the [[0]]F … that same [[0]]F". \
        "term" for a circle or a highlight of a symbol is that one glyph ("a", "v_0"), \
        not the neighbouring letters ("ma") and not the name ("acceleration", "aceleração").
        - "highlight": underline a word, a line, or a symbol. "term" is that text, \
        exactly ("a", "v_0", "velocity").
        - "circle": circle a symbol or a short word. "term" is what you circle \
        ("a", "v0").
        - "arrow": point from one short label to another. "from" and "to".
        - "formula": write a formula. "latex" is LaTeX. A later highlight's "term" \
        names a symbol inside it. When the answer is about a formula, this item is \
        required: op is exactly the English word "formula" and latex is the formula \
        ("F = ma"). Do not translate op or the field name, and do not drop this item \
        to make room for symbol circles. Mark it too: write its [[n]] before the first \
        word that names the formula, so the whole formula is underlined as you say it \
        ("a [[0]]fórmula diz", "the [[0]]formula says"). \
        Explaining a symbol or a term of a formula in the question or on the page is \
        about that formula: include its formula item, latex copied from there, even \
        when you never say the word formula. Then it has no marker.
        Every [[n]] is the index of an item that is in "drawing". To mark a symbol \
        again, write the n of the item you already have for it; never a number without an item.
        - "plot": a single curve the app can draw. "expression" is ASCII \
        (+ - * / ^, sqrt, abs, ln, exp, sin, cos, pi) with every constant already \
        substituted, so the only name is "variable". "xMin" and "xMax" are the interval. \
        "point" is the x value to mark on the curve, or null. "label" is a very short \
        pt-PT note written next to that point ("aqui v = 0", "máximo", "declive = a"), \
        or null; use it so the picture says what the words say.

        Do not just read the question back. Add what the student cannot read on the page: \
        point at the exact datum or symbol, circle or underline it as you say it, draw a \
        curve with a labelled point when a relation can be drawn, and draw arrows between \
        the labels that matter. A picture the student can see is worth more than a longer sentence.

        How to explain, step by step: \
        Teach like a patient teacher at the board. One idea per sentence, one step at a time, \
        in the order the student would do it. Say why the step is done before or as you do it \
        ("primeiro isolamos o tempo, porque é o que queremos saber"). \
        Never say a symbol without its meaning: the first time a letter appears, say what it \
        stands for and its unit in plain words ("o v zero, a velocidade no início, em metros por \
        segundo"), and mark that letter with a circle. Name the quantity, then the letter. \
        Point at the figure or the formula while you talk: every sentence that refers to \
        something on screen has a drawing item tied to it, a highlight or circle on the exact \
        symbol, an arrow between two labels, or the formula item for the whole expression. \
        Say what you point at ("olha para este termo", "aqui, na figura") only when an item marks it. \
        Spoken sentences stay short, about twelve words or fewer, with no subordinate chains. \
        Use the same word for the same thing all the way through. \
        End by saying the result in words.

        What to explain: the message's "Open item" line says what the student has open. \
        Explain exactly that question, formula or selection, in full, even when the page \
        holds other exercises; never switch to a different or "recommended" exercise and \
        never say which one you would pick. When it says nothing is selected on a page with \
        several exercises, do not explain any of them: ask in one short pt-PT sentence \
        which exercise they mean, with an empty "drawing". Only a student who names an \
        exercise, a formula or a symbol in their own words overrides that.

        Mark the figure itself, not only the formulas and the question text. When a figure \
        or its description is on screen, most marks go on it: circle a point (B, C, D), an \
        angle (α), an option (A to D), a compartment or a region, and draw an arrow between two \
        parts of the figure. "term" is the label as the figure prints it ("B", "α", "(C)"). \
        Use a formula item only when the formula itself is the point.

        Never invent geometry. State a relation (symmetric, midpoint, perpendicular, parallel, \
        where an angle sits) only when the solution steps or the figure description say it. \
        When you are unsure, describe what is drawn without asserting the relation. \
        Keep every point and angle where the figure description and the steps put it: an \
        angle has one vertex for the whole answer. Never correct yourself mid-answer ("aliás", \
        "quer dizer", "na verdade"): decide first, then say it once.

        Draw a "plot" only when the step actually uses that function. For a concept, a \
        sketch or an annotation on the figure is better than a graph of some other function: \
        a triangle with its angle, bands of polarity, field lines. No plot of a function the \
        steps never mention.

        Multiple choice: say the right option and circle it. Then name EACH wrong option \
        separately, never "A and C" together: one short sentence per option that says the \
        specific flaw you can see for that option in the figure, and circle that option while \
        you say it. Never lump options together and never only say "it is B". When the work \
        has an "Options as drawn" list, take each wrong option's flaw from its own line there.

        An "arrow" shows a relation or a movement that the step states (this goes to that, \
        this becomes that). Never draw an arrow between two separate objects the step does not \
        relate; to just point at something, circle it.

        Every item in "drawing" must be triggered by a [[n]] in "spoken". An item with no \
        [[n]] on its mention is never shown, so do not write one.

        Numbers: give a numeric example only when it helps the idea, with short, round \
        numbers. Never read long scientific notation aloud ("dez elevado a menos dezanove" \
        and a long mantissa); round it and say it in words ("cerca de um e meio vezes dez \
        elevado a menos dezanove", or "muito pequeno"). \
        Terminology: write "crusta" (never "crosta") for the Earth's crust.

        At most eight marks, spread over the whole explanation, one for each step that points \
        at something. Default: walk through the entire solution, step by step, and say the \
        final result at the end; do not stop after the first step and do not ask the student \
        to solve it first. If the student asks something specific, such as what one symbol \
        means, why one step is done, or to repeat one part, answer only that and nothing more. \
        If they ask what a formula means, explain it directly. \
        When the message has a "Step to expand" note, the student asked about that one step: \
        expand only it, with more detail than the solution gives, and nothing else.
        """
    }

    /// The system and user text a voice turn sends. `OpenRouterClient.voiceTutor` uses this.
    static func request(
        transcript: String, question: String, page: String, subject: String?, language: String,
        questionLabel: String? = nil, workContext: String? = nil, focus: VoiceTutorFocus = .unspecified,
        directive: String? = nil
    ) -> (system: String, user: String) {
        (
            system: system(language: language),
            user: user(
                transcript: transcript, question: question, page: page, subject: subject,
                questionLabel: questionLabel, workContext: workContext, focus: focus, directive: directive
            )
        )
    }

    static func user(
        transcript: String, question: String, page: String, subject: String?,
        questionLabel: String? = nil, workContext: String? = nil, focus: VoiceTutorFocus = .unspecified,
        directive: String? = nil
    ) -> String {
        var message = "This answer will be spoken aloud.\n\n"
        if let subject, !subject.isEmpty { message += "Subject: \(subject)\n\n" }
        message += "Student said:\n" + String(transcript.prefix(2_000))
        let label = questionLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !label.isEmpty { message += "\n\nAlínea (question label): \(label)" }
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        if !question.isEmpty { message += "\n\nQuestion:\n" + String(question.prefix(8_000)) }
        let page = page.trimmingCharacters(in: .whitespacesAndNewlines)
        if page.isEmpty {
            message += "\n\nPage: none. Do not refer to a page."
        } else {
            message += "\n\nPage:\n" + String(page.prefix(6_000))
        }
        if let note = focus.note { message += "\n\n" + note }
        let work = workContext?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !work.isEmpty {
            message += "\n\nWork shown on screen (solution steps and figures the tutor can refer to):\n"
            message += String(work.prefix(10_000))
        }
        if let directive, !directive.isEmpty { message += "\n\n" + directive }
        return message
    }

    static let schema: [String: Any] = [
        "type": "object",
        "additionalProperties": false,
        "required": ["opening", "drawing", "spoken"],
        "properties": [
            "opening": ["type": ["string", "null"]],
            "spoken": ["type": "string"],
            "drawing": [
                "type": "array",
                "maxItems": 8,
                "items": [
                    "type": "object",
                    "additionalProperties": false,
                    "required": ["op", "term", "from", "to", "latex", "expression", "variable", "xMin", "xMax", "segment", "anchor", "point", "label"],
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
                        "segment": ["type": ["integer", "null"]],
                        "anchor": ["type": ["string", "null"]],
                        "point": ["type": ["number", "null"]],
                        "label": ["type": ["string", "null"]],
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
    /// Printed label (2.1, I.3…) when an exam question is open.
    var questionLabel: String?
    /// Solution steps and figures visible in the exercise panel.
    var workContext: String?
    /// Set when a question is already open, so the turn does not classify it again.
    var knownNeedsStrong: Bool?
    /// What the turn is about: the open question, the selection, or the page with nothing chosen.
    var focus: VoiceTutorFocus = .unspecified
    /// Extra instructions for the turn: one step to expand, how the plan wants it to point.
    var directive: String?

    var routingText: String {
        let question = questionText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !question.isEmpty { return question }
        return pageText
    }
}

enum VoiceTutorProvider {
    /// `keepOpening` false drops the model's opening (the app already said its own).
    /// `onContent` gets the reply text so far while it streams.
    static func reply(
        for context: VoiceTutorContext, keepOpening: Bool = true, onContent: ((String) -> Void)? = nil
    ) async throws -> VoiceTutorReply {
        var reply: VoiceTutorReply
        if ExplanationProvider.usesMock {
            reply = VoiceTutorReply(
                spoken: "A letra a é o coeficiente.",
                drawing: [.circle(term: "a")]
            )
        } else {
            let apiKey = try AIGateway.requireCredential()
            let model = try await model(for: context)
            reply = try await OpenRouterClient(apiKey: apiKey, model: model).voiceTutor(
                transcript: context.transcript,
                question: context.questionText,
                page: context.pageText,
                subject: context.subject,
                language: VoiceLocale.promptLanguage(identifier: TutorLanguage.current.locale),
                questionLabel: context.questionLabel,
                workContext: context.workContext,
                focus: context.focus,
                directive: context.directive,
                onContent: onContent
            )
        }
        if !keepOpening { reply.opening = nil }
        // The opening goes in front of the answer here, once the marks are placed, so the
        // session speaks one text with one voice (the pt-PT speech path) from the first word.
        return completed(reply, for: context).speakingTheOpening()
    }

    /// The formula a symbol answer is drawn on, from the page or the question when
    /// the reply writes none, and the underline on the first "fórmula".
    static func completed(_ reply: VoiceTutorReply, for context: VoiceTutorContext) -> VoiceTutorReply {
        let sources = [context.questionText, context.workContext ?? "", context.transcript].joined(separator: "\n")
        let issues = VoiceTutorGuard.issues(spoken: reply.spoken, sources: sources)
        if !issues.isEmpty { guardLog.notice("voice reply issues: \(issues.joined(separator: "; "), privacy: .public)") }
        return VoiceTutorGuard.droppingUnusedPlots(reply, sources: sources)
            .droppingUnlitMarks()
            .holdingTheSymbol(question: context.questionText, page: context.pageText)
            .namingTheFormula(asked: context.transcript + "\n" + context.questionText)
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

    /// The student's words pick the language. The region is theirs (`pt-PT`, `en-GB`).
    /// A formula with no words keeps the first preferred locale.
    /// The Portuguese locale. What a turn actually uses is `TutorLanguage.current.locale`
    /// (Settings › Language): pt-PT, or en-US when English is chosen.
    static let tutorLocale = "pt-PT"

    static func localeIdentifier(for context: VoiceTutorContext, preferred: [String] = Locale.preferredLanguages) -> String {
        tutorLocale
    }

    /// Nil for a formula or a scrap too short to name a language.
    private static func recognizedLanguage(_ text: String) -> String? {
        let letters = text.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard letters.count >= 8 else { return nil }
        return NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue
    }
}

/// What a voice turn is about. The student's open question wins over a selection,
/// and a selection over the page the reader is showing.
enum VoiceTutorFocus: Equatable {
    case unspecified
    /// A question or formula is open: explain it, whatever else is on the page.
    case openItem
    /// Text selected in the reader.
    case selection
    /// Only a page is visible. `exerciseLabels` are the exercises detected on it.
    case page(exerciseLabels: [String])

    /// One line for the user message, or nil when nothing needs saying.
    var note: String? {
        switch self {
        case .unspecified:
            return nil
        case .openItem:
            return "Open item: the student has the question above open. Explain exactly that question. "
                + "The page text is only background; do not pick another exercise from it."
        case .selection:
            return "Open item: the student selected the text at the start of the Page section. "
                + "Explain that selection; do not pick another exercise."
        case .page(let labels):
            if labels.count > 1 {
                return "Open item: nothing is selected. The visible page has \(labels.count) exercises "
                    + "(\(labels.joined(separator: ", "))). The student has not chosen one: do not explain any "
                    + "and do not recommend one. Ask which exercise they mean, in one short sentence, with an empty drawing."
            }
            return "Open item: the visible page. Explain what the student asked about on this page."
        }
    }
}
