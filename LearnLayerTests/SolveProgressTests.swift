//
//  SolveProgressTests.swift
//  LearnLayerTests
//
//  The phrases while «Resolução» works. No network.
//

import Foundation
import Testing
@testable import LearnLayer

@Suite struct SolveProgressTests {
    private let dwell = SolveProgress.dwell

    @Test func aSolveOpensOnTheQuestionAndDoesNotInventLaterStages() {
        var clock = SolveClock()
        #expect(SolveProgress.stage(clock: clock, elapsed: 0) == .reading)
        #expect(SolveProgress.stage(clock: clock, elapsed: dwell * 4) == .reading)
        clock.solveCallAt = 0.2
        #expect(SolveProgress.stage(clock: clock, elapsed: 0.2) == .reading)
        #expect(SolveProgress.stage(clock: clock, elapsed: dwell) == .solving)
        #expect(SolveProgress.stage(clock: clock, elapsed: 60) == .solving)
        #expect(SolveProgress.stage(clock: clock, elapsed: 60) != .checking)
        #expect(SolveProgress.stage(clock: clock, elapsed: 60) != .equations)
        #expect(SolveProgress.stage(clock: clock, elapsed: 60) != .figure)
    }

    @Test func aNamedFigureIsSpokenOnlyAfterTheSolveIsLookingAtIt() {
        var clock = SolveClock(hasFigure: true)
        #expect(SolveProgress.stage(clock: clock, elapsed: dwell) == .reading)
        clock.figureAt = 1
        clock.solveCallAt = 1
        #expect(SolveProgress.stage(clock: clock, elapsed: 1) == .reading)
        #expect(SolveProgress.stage(clock: clock, elapsed: dwell) == .figure)
        #expect(SolveProgress.stage(clock: clock, elapsed: dwell * 2) == .solving)
    }

    @Test func equationsAppearWhenTheyArriveAndACheckOnlyWhenItStarts() {
        var clock = SolveClock(hasFigure: true, figureAt: 0.4, equationsAt: 4, solveCallAt: 0.4)
        #expect(SolveProgress.stage(clock: clock, elapsed: 4) == .figure)
        #expect(SolveProgress.stage(clock: clock, elapsed: 6) == .equations)
        #expect(SolveProgress.stage(clock: clock, elapsed: 8) == .solving)
        clock.equationsAt = nil
        #expect(SolveProgress.stage(clock: clock, elapsed: 30) == .solving)
        clock.checkingAt = 9
        #expect(SolveProgress.stage(clock: clock, elapsed: 8.9) != .checking)
        #expect(SolveProgress.stage(clock: clock, elapsed: 9) == .checking)
        clock.ready = true
        #expect(SolveProgress.stage(clock: clock, elapsed: 30) == nil)
    }

    @Test func aPhraseNeverWalksBackwards() {
        let clock = SolveClock(equationsAt: 20, solveCallAt: 1)
        let solving = SolveProgress.stage(clock: clock, elapsed: 20, notBefore: .solving)
        #expect(solving == .solving)
        let checked = SolveProgress.stage(clock: SolveClock(solveCallAt: 0, checkingAt: 2), elapsed: 2, notBefore: .reading)
        #expect(checked == .checking)
    }

    @Test func aRhetoricalFigureIsNotADiagramAndACircuitIs() {
        #expect(!SolveProgress.mentionsFigure("Identifique a figura de estilo."))
        #expect(!SolveProgress.mentionsFigure("Name the figure of speech."))
        #expect(SolveProgress.mentionsFigure("No circuito da figura, as malhas são I1, I2 e I3."))
        #expect(SolveProgress.mentionsFigure("From the graph below, read the value."))
        #expect(!SolveProgress.figureStarted(in: #"{"figure": null}"#))
        #expect(SolveProgress.figureStarted(in: #"{"figure": "três malhas"}"#))
        #expect(!SolveProgress.equationsStarted(in: #"{"steps": ["explica"]}"#))
        #expect(SolveProgress.equationsStarted(in: #"{"latex": "R_1 I_1"}"#))
    }

    // MARK: Phrases that fit the exercise

    private static let samples: [(SolveKind, String)] = [
        (.circuit, "No circuito da figura, calcule a resistência equivalente."),
        (.circuit, "Use Kirchhoff to find the loop currents."),
        (.induction, "Prove n por indução que 2^n > n."),
        (.induction, "Prove by induction that the sum is n(n+1)/2."),
        (.graph, "A partir do gráfico, indique o máximo da função."),
        (.graph, "Read the zero from the graph."),
        (.calculus, "Calcule a derivada de f(x) = x^2 e o limite em 0."),
        (.calculus, "Find the limit of the derivative."),
        (.text, "Comente a segunda estrofe do poema."),
        (.text, "Summarise the passage in the text."),
        (.chemistry, "Quantas moles existem em 18 g de água?"),
        (.chemistry, "Balance the chemical reaction."),
        (.generic, "Resolva a equação 2x + 3 = 7."),
        (.generic, "Solve for x."),
    ]

    @Test func theKindIsPickedFromTheQuestionWords() {
        for (kind, text) in Self.samples {
            #expect(SolveKind.detect(text) == kind, "\(text)")
        }
        #expect(SolveKind.detect("") == .generic)
    }

    private func translated(_ phrase: String) -> String {
        let bundle = Bundle(for: QuestionSession.self)
        guard let path = bundle.path(forResource: "pt-PT", ofType: "lproj"), let pt = Bundle(path: path) else { return "" }
        return pt.localizedString(forKey: phrase, value: "", table: nil)
    }

    @Test func everyKindHasShortPhrasesInEnglishAndPortuguese() {
        var seen = Set<String>()
        for kind in SolveKind.allCases {
            for stage in [SolveStage.reading, .figure, .equations, .solving, .checking] {
                let english = SolveProgress.phrase(stage, kind: kind)
                let portuguese = translated(english)
                #expect(english.hasSuffix("…") && english.count <= 28, "\(english)")
                #expect(!portuguese.isEmpty && portuguese.hasSuffix("…") && portuguese.count <= 28, "\(english)")
                if kind != .generic { seen.insert(english) }
            }
        }
        #expect(translated("Reading the circuit…") == "A ler o circuito…")
        #expect(translated("Identifying the loops…") == "A identificar as malhas…")
        #expect(translated("Setting up the induction…") == "A montar a indução…")
        #expect(translated("Analysing the graph…") == "A analisar o gráfico…")
        #expect(translated("Reading the text…") == "A ler o texto…")
        #expect(translated("Reading the question…") == "A ler o enunciado…")
    }

    @Test func eachKindSpeaksItsOwnPhraseAndOthersFallBack() {
        #expect(SolveProgress.phrase(.reading, kind: .circuit) == "Reading the circuit…")
        #expect(SolveProgress.phrase(.equations, kind: .circuit) == "Identifying the loops…")
        #expect(SolveProgress.phrase(.equations, kind: .induction) == "Setting up the induction…")
        #expect(SolveProgress.phrase(.reading, kind: .graph) == "Analysing the graph…")
        #expect(SolveProgress.phrase(.reading, kind: .text) == "Reading the text…")
        #expect(SolveProgress.phrase(.equations, kind: .chemistry) == "Balancing the equation…")
        #expect(SolveProgress.phrase(.reading, kind: .generic) == "Reading the question…")
        #expect(SolveProgress.phrase(.equations, kind: .text) == "Setting up the equations…")
        #expect(SolveProgress.phrase(.solving, kind: .circuit) == "Solving…")
        #expect(SolveProgress.dwell == 2.5)
    }
}
