import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct FigureTopicTests {
    @Test func complexFromTheQuestionWords() {
        #expect(FigureTopic.detect(in: "Determine o afixo do número complexo z.") == .complex)
        #expect(FigureTopic.detect(in: "Represente z no plano complexo.") == .complex)
    }

    @Test func spaceFromAnOxyzFrame() {
        #expect(FigureTopic.detect(in: "No referencial o.n. Oxyz, considere o plano.") == .space)
        #expect(FigureTopic.detect(in: "A reta r passa por (1, 0, −2) e (0, 1, 3).") == .space)
    }

    @Test func monotonyAndContinuity() {
        #expect(FigureTopic.detect(in: "Estude a monotonia e os extremos relativos de f.") == .monotony)
        #expect(FigureTopic.detect(in: "Mostre que f é contínua em x = 3.") == .continuity)
    }

    @Test func noMatchIsNil() {
        #expect(FigureTopic.detect(in: "Calcule o valor de 2 + 2.") == nil)
    }
}
