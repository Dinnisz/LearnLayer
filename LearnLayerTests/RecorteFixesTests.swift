//
//  RecorteFixesTests.swift
//  LearnLayerTests
//

import Foundation
import CoreGraphics
import Testing
@testable import LearnLayer

/// A captured area that leaves out the sheet's "Considere g = 10 m s⁻²" still gets it. No network.
@Suite
struct PageGivensTests {
    let page = """
    Ficha de Física 11.º ano
    Considere g = 10 m s⁻²
    2. Um bloco de massa 2,0 kg desliza num plano inclinado (Figura 1).
    Determine a aceleração do bloco.
    """

    @Test func theHeaderConstantComesWithACaptureThatLeftItOut() {
        let lines = PageGivens.lines(in: page, question: "2. Um bloco de massa 2,0 kg desliza num plano inclinado (Figura 1).\nDetermine a aceleração do bloco.")
        #expect(lines == ["Considere g = 10 m s⁻²"])
    }

    @Test func aConstantAlreadyInTheCaptureIsNotRepeated() {
        #expect(PageGivens.lines(in: page, question: page).isEmpty)
    }

    @Test func givenLinesAreToldFromTheQuestionsOwnNumbers() {
        #expect(PageGivens.isGiven("Use g = 9,8 m/s²"))
        #expect(PageGivens.isGiven("Take g = 10 N/kg"))
        #expect(PageGivens.isGiven("Dados: c = 3,0 × 10⁸ m/s"))
        #expect(!PageGivens.isGiven("Determine a aceleração do bloco."))
        #expect(!PageGivens.isGiven("2. Um bloco de massa 2,0 kg"))
    }

    @Test func theRequestCarriesThePageGivens() {
        let screen = ScreenQuestion(text: "Determine a aceleração.", frame: .zero, appName: "Screen", bundleID: nil, hasImage: true, method: "capture")
        let session = QuestionSession(question: ExamQuestion(screen: screen), isPicture: true, pageGivens: ["Considere g = 10 m s⁻²"])
        #expect(session.requestText.contains("Considere g = 10 m s⁻²"))
        #expect(session.requestText.contains("not textbook defaults"))
        let plain = QuestionSession(question: ExamQuestion(screen: screen), isPicture: true)
        #expect(!plain.requestText.contains("same page"))
    }
}

/// Portuguese answers write sen and tg, as in Portugal.
@Suite
struct PortugueseFunctionNamesTests {
    @Test func latexFunctionsTakeThePortugueseNames() {
        #expect(LatexText.portugueseFunctionNames(#"a = g\sin 30^\circ"#) == #"a = g\sen 30^\circ"#)
        #expect(LatexText.portugueseFunctionNames(#"\tan x + \arcsin y"#) == #"\tg x + \arcsen y"#)
        #expect(LatexText.portugueseFunctionNames(#"\operatorname{sin}(x)"#) == #"\sen(x)"#)
        #expect(LatexText.portugueseFunctionNames(#"\sinh x"#) == #"\sinh x"#)
    }

    @Test func proseFunctionsTakeThePortugueseNames() {
        #expect(LatexText.portugueseFunctionWords("a = g sin(30°)") == "a = g sen(30°)")
        #expect(LatexText.portugueseFunctionWords("o single") == "o single")
    }

    @Test func thePortuguesePromptAsksForSen() {
        #expect(ProblemPrompt.languageRule("Portuguese (Portugal)").contains(#"\sen"#))
        #expect(!ProblemPrompt.languageRule("English").contains("sen"))
    }
}
