//
//  LandingBlockersTests.swift
//  LearnLayerTests
//

import AppKit
import Testing
@testable import LearnLayer

/// "Let me try" with several solutions, the captured area's screen, the notch after Esc and
/// the reading of a picture. All local: no network, no model.
struct SolutionSetTests {
    private func numbers(_ text: String, many: Bool = true) -> [Double]? {
        SolutionSet.parse(text, expectsMany: many)?.numbers.sorted()
    }

    @Test func readsEveryWayOfWritingTwoSolutions() {
        #expect(numbers("-2,2") == [-2, 2])
        #expect(numbers("x = 2 or x = -2") == [-2, 2])
        #expect(numbers("x=2 ∨ x=-2") == [-2, 2])
        #expect(numbers("{-2, 2}") == [-2, 2])
        #expect(numbers("x = 2 ou x = −2") == [-2, 2])
        #expect(numbers("x = ±2") == [-2, 2])
        #expect(numbers(#"x = -2 \text{ e } x = 2"#) == [-2, 2])
        #expect(numbers(#"x=-2 \vee x=2"#) == [-2, 2])
    }

    @Test func decimalCommaOrPoint() {
        #expect(numbers("x = 2,5 ou x = -1,5") == [-1.5, 2.5])
        #expect(numbers("x = 2.5 or x = -1.5") == [-1.5, 2.5])
        #expect(numbers("2,5", many: false) == [2.5])
        #expect(numbers("{1,5; 3}") == [1.5, 3])
    }

    @Test func readsTheAnswerSentence() {
        let set = SolutionSet.expected(expression: nil, latex: nil, text: "Os zeros de g são x = −2 e x = 2.")
        #expect(set?.numbers.sorted() == [-2, 2])
        #expect(set?.name == "x")
        let latex = SolutionSet.expected(expression: nil, latex: #"x = -2 \text{ e } x = 2"#, text: "")
        #expect(latex?.numbers.sorted() == [-2, 2])
    }

    @Test func comparesAsASet() throws {
        let expected = try #require(SolutionSet.parse("-2,2"))
        #expect(expected.compare(try #require(SolutionSet.parse("x = 2", expectsMany: true))) == .missing(count: 1))
        #expect(expected.compare(try #require(SolutionSet.parse("x = 2 or x = -2"))) == .matches)
        #expect(expected.compare(try #require(SolutionSet.parse("{2, -2, 2}"))) == .matches)
        #expect(expected.compare(try #require(SolutionSet.parse("x = 4"))) == .wrong(written: "4"))
        #expect(expected.compare(try #require(SolutionSet.parse("x = 2 ou x = 4"))) == .wrong(written: "4"))
    }

    @Test func notASetIsNotRead() {
        #expect(SolutionSet.parse("") == nil)
        #expect(SolutionSet.parse("x + y = 2") == nil)
        #expect(SolutionSet.parse("abc") == nil)
    }
}

@MainActor
struct LetMeTryWithSeveralSolutionsTests {
    private func session(answer: ProblemSolution.Answer, latex: String?) throws -> QuestionSession {
        let json = """
        {"parts":[{"label":"3","asks":"Determine os zeros de g.","steps":["x² = 4"],"answer":{"text":"\(answer.text)"\(answer.expression.map { ",\"expression\":\"\($0)\"" } ?? "")},\(latex.map { "\"answerLatex\":\"\($0)\"," } ?? "")"uses":[]}],"checks":[]}
        """
        let question = ExamQuestion(
            label: "3", group: "3", pageIndex: 0, labelBounds: .zero, bounds: .zero,
            text: "Determine os zeros de g.", groupText: "Determine os zeros de g.", groupLabels: ["3"]
        )
        let session = QuestionSession(question: question)
        #if DEBUG
        session.debugShow(try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8)))
        #endif
        return session
    }

    @Test func showsTheBoxWithoutAnExpression() throws {
        let session = try session(answer: .init(text: "Os zeros de g são x = −2 e x = 2.", expression: nil), latex: nil)
        #expect(session.canTry)
        #expect(session.answerNames == ["x"])
    }

    @Test func saysWhatIsMissingOrWrong() throws {
        let session = try session(answer: .init(text: "x = −2 ou x = 2", expression: "-2,2"), latex: nil)
        session.check(attempt: "x = 2")
        #expect(session.attemptResult == .missingSolution)
        session.check(attempt: "x = 2 or x = 4")
        #expect(session.attemptResult == .notASolution("x = 4"))
        session.check(attempt: "x=2 ∨ x=-2")
        #expect(session.attemptResult == .matches)
        session.check(attempt: "{-2, 2}")
        #expect(session.attemptResult == .matches)
    }
}

@MainActor
struct OrdinaryEquationIsNotADifferentialOneTests {
    private func part(equation: String) throws -> ProblemSolution.Part {
        let json = #"{"parts":[{"label":"3.","asks":"Find all real x satisfying 2x² − 8 = 0.","steps":["x² = 4"],"answer":{"text":"x = 2 or x = −2"},"answerLatex":"x=2 \\text{ or } x=-2","equation":"# + equation + #","uses":[]}],"checks":[]}"#
        return try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8)).parts[0]
    }

    @Test func anOrdinaryEquationIsDroppedAndTheAnswerIsCheckedAsASet() throws {
        // What the model sent for "Solve 2x² − 8 = 0" in English: it made "x = 2 or x = −2" read as wrong.
        let ordinary = try part(equation: #"{"variable":"x","left":"2*x^2 - 8","right":"0","nonZero":false}"#)
        #expect(ordinary.equation == nil)
        let question = ExamQuestion(
            label: "3", group: "3", pageIndex: 0, labelBounds: .zero, bounds: .zero,
            text: "Solve 2x² − 8 = 0.", groupText: "Solve 2x² − 8 = 0.", groupLabels: ["3"]
        )
        let session = QuestionSession(question: question)
        #if DEBUG
        let json = #"{"parts":[{"label":"3.","asks":"Find all real x satisfying 2x² − 8 = 0.","steps":["x² = 4"],"answer":{"text":"x = 2 or x = −2"},"answerLatex":"x=2 \\text{ or } x=-2","equation":{"variable":"x","left":"2*x^2 - 8","right":"0","nonZero":false},"uses":[]}],"checks":[]}"#
        session.debugShow(try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8)))
        #expect(session.canTry)
        #expect(session.answerNames == ["x"])
        session.check(attempt: "x = 2")
        #expect(session.attemptResult == .missingSolution)
        session.check(attempt: "x = 2 or x = -2")
        #expect(session.attemptResult == .matches)
        #endif
    }

    @Test func aDifferentialEquationStays() throws {
        let differential = try part(equation: #"{"variable":"t","left":"y2 + 4*y","right":"0","nonZero":true}"#)
        #expect(differential.equation?.isDifferential == true)
        #expect(try part(equation: #"{"variable":"t","left":"y1","right":"2*y"}"#).equation != nil)
    }
}

struct CaptureAndNotchTests {
    @Test func capturedAreaOpensOnTheScreenWhereItWasDrawn() {
        let laptop = CGRect(x: 0, y: 0, width: 1470, height: 956)
        let monitor = CGRect(x: 1470, y: -200, width: 2560, height: 1440)
        #expect(AnywhereController.screen(containing: CGPoint(x: 700, y: 500), in: [monitor, laptop]) == 1)
        #expect(AnywhereController.screen(containing: CGPoint(x: 2000, y: 300), in: [monitor, laptop]) == 0)
        #expect(AnywhereController.screen(containing: CGPoint(x: -50, y: 300), in: [monitor, laptop]) == nil)
    }

    @Test func escClearsTheExerciseFromTheNotch() {
        final class Session {}
        let shown = Session(), replaced = Session(), reader = Session()
        // The stage's session was replaced after the notch got the first one: Esc still clears it.
        #expect(AnywhereController.clearsIsland(current: shown, closing: replaced, published: shown))
        #expect(AnywhereController.clearsIsland(current: shown, closing: shown, published: nil))
        // An exercise the reader window put there stays.
        #expect(!AnywhereController.clearsIsland(current: reader, closing: shown, published: shown))
        #expect(!AnywhereController.clearsIsland(current: nil, closing: shown, published: shown))
    }
}

struct PictureReadingCleanupTests {
    private typealias Block = QuestionTranscription.Block

    @Test func dropsTheBulletAndJoinsTheWrappedSentence() {
        let blocks = [
            Block(type: "text", text: "•Um bloco de massa 2,0 kg desliza, sem atrito, ao longo de um plano inclinado que faz um"),
            Block(type: "text", text: "ângulo de 30° com a horizontal (figura 1). Determine o módulo da aceleração do bloco."),
            Block(type: "figure", box: [0.1, 0.4, 0.8, 0.5]),
        ]
        let cleaned = QuestionTranscription.cleanedPictureReading(blocks)
        #expect(cleaned.count == 2)
        #expect(cleaned[0].text == "Um bloco de massa 2,0 kg desliza, sem atrito, ao longo de um plano inclinado que faz um ângulo de 30° com a horizontal (figura 1). Determine o módulo da aceleração do bloco.")
        #expect(cleaned[1].type == "figure")
    }

    @Test func keepsSentencesAndPartsApart() {
        let blocks = [
            Block(type: "text", text: "Considere a função f."),
            Block(type: "text", text: "a) Calcule f(0)"),
            Block(type: "text", text: "b) Determine os zeros"),
        ]
        #expect(QuestionTranscription.cleanedPictureReading(blocks).count == 3)
        let plain = QuestionTranscription.fromPlainText("• Um bloco que faz um\nângulo de 30°.")
        #expect(plain.blocks.map(\.text) == ["Um bloco que faz um ângulo de 30°."])
    }
}
