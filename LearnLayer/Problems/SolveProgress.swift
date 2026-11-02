//
//  SolveProgress.swift
//  LearnLayer
//
//  What to say while «Resolução» is still working. A phrase appears only after the
//  pipeline has actually reached that stage. A gentle dwell keeps the earlier
//  phrases readable; nothing here says the solution is finished.
//

import Foundation

/// Stages of one solve, in the order a student hears them.
enum SolveStage: Int, Equatable, Sendable {
    case reading, figure, equations, solving, checking
}

/// The sort of exercise, guessed from its words. Only the phrases change, never the pipeline.
enum SolveKind: Equatable, Sendable, CaseIterable {
    case generic, circuit, induction, graph, calculus, text, chemistry

    /// First match wins, most specific first. Accents and case do not matter.
    static func detect(_ text: String) -> SolveKind {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
        let rules: [(SolveKind, String)] = [
            (.circuit, #"\b(circuitos?|circuits?|malhas?|resistenc\w*|resistors?|resistances?|loops?|kirchhoff)\b"#),
            (.induction, #"\b(inducao|inducoes|induction|prove n|prove by|prove that|prove por|prove que)\b"#),
            (.chemistry, #"\b(quimic\w*|chemi\w*|moles?|mols?|molar\w*|reacao|reacoes|reactions?|estequiometr\w*|stoichiometr\w*)\b"#),
            (.graph, #"\b(graficos?|graphs?)\b"#),
            (.calculus, #"\b(derivad\w*|derivatives?|limites?|limits?|integrais?|integral|integrals)\b"#),
            (.text, #"\b(poemas?|poems?|poesia|poetry|sonetos?|textos?|texts?|excertos?|passages?|estrofes?|stanzas?)\b"#),
        ]
        for (kind, pattern) in rules where folded.range(of: pattern, options: .regularExpression) != nil {
            return kind
        }
        return .generic
    }
}

/// When each stage became true, in seconds since the solve was asked for.
/// Nil means that stage has not happened, so it is never spoken.
struct SolveClock: Equatable, Sendable {
    /// The question names a figure, circuit, graph or diagram (not a figure of speech).
    var hasFigure = false
    /// Seconds since the start when the figure stage became fair to name.
    var figureAt: TimeInterval?
    /// The streamed reply started writing equations.
    var equationsAt: TimeInterval?
    /// The solve request itself was sent.
    var solveCallAt: TimeInterval?
    /// A check of the result started (the answer is being verified, not shown yet).
    var checkingAt: TimeInterval?
    /// The solution is on screen. No phrase.
    var ready = false
    /// What sort of exercise this is, so the reading and equations phrases fit it.
    var kind = SolveKind.generic

    /// Records `elapsed` the first time `event` is true.
    mutating func note(_ event: WritableKeyPath<SolveClock, TimeInterval?>, at elapsed: TimeInterval, when happened: Bool) {
        guard happened, self[keyPath: event] == nil else { return }
        self[keyPath: event] = max(0, elapsed)
    }
}

enum SolveProgress {
    /// How long one phrase stays before the next one that has already happened.
    static let dwell: TimeInterval = 2.5

    /// The phrase for `elapsed` seconds into the solve, or nil once the solution is ready.
    /// `notBefore` is the phrase already on screen: a later event never walks backwards.
    static func stage(clock: SolveClock, elapsed: TimeInterval, notBefore: SolveStage? = nil) -> SolveStage? {
        guard !clock.ready else { return nil }
        let elapsed = max(0, elapsed.isFinite ? elapsed : 0)
        if let checking = clock.checkingAt, elapsed >= checking { return .checking }
        let shown = walked(clock: clock, elapsed: elapsed)
        guard let notBefore else { return shown }
        return shown.rawValue >= notBefore.rawValue ? shown : notBefore
    }

    /// The English phrase (also its String Catalog key) for a stage. Short enough for one line.
    static func phrase(_ stage: SolveStage, kind: SolveKind) -> String {
        switch (stage, kind) {
        case (.reading, .circuit): "Reading the circuit…"
        case (.reading, .graph): "Analysing the graph…"
        case (.reading, .calculus): "Analysing the function…"
        case (.reading, .text): "Reading the text…"
        case (.reading, .chemistry): "Reading the reaction…"
        case (.equations, .circuit): "Identifying the loops…"
        case (.equations, .induction): "Setting up the induction…"
        case (.equations, .chemistry): "Balancing the equation…"
        case (.reading, _): "Reading the question…"
        case (.figure, _): "Reading the figure…"
        case (.equations, _): "Setting up the equations…"
        case (.solving, _): "Solving…"
        case (.checking, _): "Checking the result…"
        }
    }

    /// The question sends the student to a printed figure. A rhetorical figure does not count.
    static func mentionsFigure(_ text: String) -> Bool {
        var folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
        for phrase in ["figura de estilo", "figura de retorica", "figure de style", "figure of speech", "rhetorical figure"] {
            folded = folded.replacingOccurrences(of: phrase, with: " ")
        }
        return folded.range(
            of: #"\b(figuras?|figures?|circuitos?|circuits?|graficos?|graphs?|diagramas?|diagrams?|esquemas?)\b"#,
            options: .regularExpression
        ) != nil
    }

    /// The streamed JSON has started a figure transcription, not `"figure": null`.
    static func figureStarted(in content: String) -> Bool {
        content.range(of: #""figure"\s*:\s*""#, options: .regularExpression) != nil
    }

    /// The streamed JSON has started a formula.
    static func equationsStarted(in content: String) -> Bool {
        content.range(of: #""latex"\s*:\s*""#, options: .regularExpression) != nil
            || content.contains("\\frac") || content.contains("\\begin{")
    }

    private static func walked(clock: SolveClock, elapsed: TimeInterval) -> SolveStage {
        let sequence: [(SolveStage, TimeInterval?)] = [
            (.reading, 0),
            (.figure, clock.hasFigure ? clock.figureAt : nil),
            (.equations, clock.equationsAt),
            (.solving, clock.solveCallAt),
        ]
        var shown = SolveStage.reading
        var cursor = 0.0
        for (stage, unlocked) in sequence {
            guard let unlocked, unlocked <= elapsed else { continue }
            let reveal = max(unlocked, cursor)
            guard elapsed + 1e-6 >= reveal else { break }
            shown = stage
            cursor = reveal + dwell
        }
        return shown
    }
}
