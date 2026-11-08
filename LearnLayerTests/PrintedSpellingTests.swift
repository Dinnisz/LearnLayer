import Foundation
import Testing
@testable import LearnLayer

/// A reading of the picture keeps the page's own spelling (pt-PT), never the model's (pt-BR).
@Suite
struct PrintedSpellingTests {
    /// MAP2 Q5 as Preview gives it: words glued, accents read through the wrong code page.
    let map2 = "5) (2.0)SejaA2M3 3(R)talquepA( )=(2 )(3 )2. EscrevaA 1 comocombinaÁ„olineardas matrizesA2;AeI,ecalculeopolinÛmiocaracterÌsticodeA 1"

    @Test func codePageIsRepaired() {
        #expect(PrintedSpelling.repairedCodePage(map2).contains("combinaçãolineardas"))
        #expect(PrintedSpelling.repairedCodePage(map2).contains("polinómiocaracterístico"))
        #expect(PrintedSpelling.repairedCodePage("polinómio característico") == "polinómio característico")
    }

    @Test func brazilianSpellingTakesThePagesAccents() {
        let read = "e calcule o polinômio característico de $A^{-1}$."
        #expect(PrintedSpelling.keeping(read, printed: map2) == "e calcule o polinómio característico de $A^{-1}$.")
        #expect(PrintedSpelling.keeping("o polinômio de $A$", printed: "calcule o polinómio de A") == "o polinómio de $A$")
    }

    @Test func wordsAsPrintedOrNotOnThePageAreLeftAlone() {
        #expect(PrintedSpelling.keeping("o polinômio", printed: "o polinômio") == "o polinômio")
        #expect(PrintedSpelling.keeping("o polinômio", printed: "o polinOmio") == "o polinômio")
        #expect(PrintedSpelling.keeping("está bem", printed: "o estado") == "está bem")
        #expect(PrintedSpelling.keeping("$\\text{polinômio}$", printed: "polinómio") == "$\\text{polinômio}$")
    }

    @Test func onlyProseBlocksChange() {
        let found = QuestionTranscription(blocks: [
            .init(type: "text", text: "Calcule o polinômio característico."),
            .init(type: "formula", text: "p_A(\\lambda)"),
        ])
        let kept = found.keepingSpelling(of: map2)
        #expect(kept.blocks[0].text == "Calcule o polinómio característico.")
        #expect(kept.blocks[1] == found.blocks[1])
        #expect(kept.keepingSpelling(of: map2) == kept)
    }
}
