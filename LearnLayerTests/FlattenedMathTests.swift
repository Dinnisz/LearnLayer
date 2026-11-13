import Foundation
import Testing
@testable import LearnLayer

/// Maths that lost its layout in the PDF's text is read from the picture by the model instead.
@Suite
struct FlattenedMathTests {
    @Test(arguments: [
        "n k=1 k 2 = n(n + 1) 4",
        "arcsen x 1+x2",
        "1 (cosh x) x",
        "Mostre que ∑ k3 = n(n+1)",
        "f(x) = ⎧ x2",
    ])
    func flattenedFormulasAreSpotted(_ text: String) {
        #expect(FlattenedMath.looksFlattened(text))
    }

    @Test func fractionPartsOnLinesOfTheirOwnAreSpotted() {
        #expect(FlattenedMath.looksFlattened("Calcule\n1\nx\n2\n= 3"))
    }

    /// PDFKit's text of teste1a CDI-I: each piece of a display formula on a line of its own.
    @Test(arguments: [
        "2. Usando o princípio de indução matemática, demonstre a seguinte afirmação:\nn\nk=1\nk\n2\n=\nn(n + 1)\n4 , n ∈N.",
        "3. Considere a função f : R \\{0}→R definida por\nf (x) = arcsen x\n1+x2 , se x < 0,\n1\n(cosh x)\nx, se x > 0.\n(ii) A função f é diferenciável em R\\{0}? Justifique.",
    ])
    func displayFormulaSplitIntoLinesIsSpotted(_ text: String) {
        #expect(FlattenedMath.looksFlattened(text))
    }

    @Test(arguments: [
        "Qual é a resistência equivalente?\nA) 12 V\nB) 24 V\nC) 36 V",
        "Resolva a equação\nx = 2y + 3\ny = 1",
    ])
    func optionsAndPlainEquationsOnLinesOfTheirOwnAreLeftAlone(_ text: String) {
        #expect(!FlattenedMath.looksFlattened(text))
    }

    /// PDFKit's text of CDI3 tests: exponents glued between letters and dy/dt on two lines. The 2025/26
    /// question went to the model as this text, without its picture, and was answered wrong (8 Nov 2026).
    @Test(arguments: [
        "(2) A equação seguinte é exacta.\nα2ye2t\n−y2et + eαt\n−2yet dy\ndt = 0.\n(a) (5,0 val.) Determine a sua solução particular y(t) que verifica y(0) = 1.",
        "(1) (6,0 val.) Determine a solução geral da equação\ny\n−\nt sen (ty) + 1\nt−sen (ty) dy\ndt = 0 (para t > 0).",
    ])
    func gluedExponentsAndAFlatDerivativeAreSpotted(_ text: String) {
        #expect(FlattenedMath.looksFlattened(text))
    }

    @Test(arguments: [
        "Resolva dy/dt = 2y com y(0) = 1.",
        "A reação produz CO2 e H2O.",
        "Considere a matriz A2 e o vetor v.",
    ])
    func derivativesWithASlashAndChemistryAreLeftAlone(_ text: String) {
        #expect(!FlattenedMath.looksFlattened(text))
    }

    @Test(arguments: [
        "Determine o valor de x quando t = 2 s.",
        "Um carro parte do repouso e acelera a 3 m/s durante 4 s.",
        "2.1. Calcule o limite da função no ponto a.",
        "x = 2y + 3",
        "A) 12 V\nB) 24 V\nC) 36 V",
    ])
    func plainProseAndSimpleEquationsAreLeftAlone(_ text: String) {
        #expect(!FlattenedMath.looksFlattened(text))
    }

    @Test func modelFiguresAreReplacedByTheOnesFromThePDF() {
        let model = QuestionTranscription(blocks: [
            .init(type: "text", text: "Seja $\\sum_{k=1}^{n} k^2$:"),
            .init(type: "figure", box: [0, 0.1, 1, 0.2]),
            .init(type: "text", text: "A) 1\nB) 2"),
        ])
        let pdfFigure = QuestionTranscription.Block(type: "figure", box: [0.2, 0.3, 0.4, 0.4])
        let merged = model.replacingFigures(with: [pdfFigure, .init(type: "figure", box: [0, 0.8, 0.5, 0.1])])
        #expect(merged.blocks.map(\.type) == ["text", "figure", "figure", "text"])
        #expect(merged.blocks[1].box == [0.2, 0.3, 0.4, 0.4])
        #expect(model.replacingFigures(with: []).blocks.map(\.type) == ["text", "text"])
    }

    @Test func theTranscribingPromptsAskForLatexLayout() {
        for prompt in [QuestionTranscription.instruction, FastTranscription.system] {
            #expect(prompt.contains("\\sum_{k=1}^{n}"))
            #expect(prompt.contains("\\begin{cases}"))
            #expect(prompt.contains("\\frac"))
        }
    }

    @Test func oneGateCatchesCharactersPlainTextCantCarry() {
        // A phasor's combining overline, a Symbol-font Private Use µ as stored: unsafe.
        #expect(!TextNormalizer.unsafeCharacters(in: "V\u{0305}a").isEmpty)
        #expect(!TextNormalizer.unsafeCharacters(in: "\u{F06D}").isEmpty)
        // Normalized, the Symbol code is its letter and the T1 ligature code is spelled: safe.
        #expect(TextNormalizer.normalize("\u{F06D}") == "μ")
        #expect(TextNormalizer.unsafeCharacters(in: TextNormalizer.normalize("\u{F06D}")).isEmpty)
        #expect(TextNormalizer.normalize("Justi\u{1C}que") == "Justifique")
        #expect(TextNormalizer.unsafeCharacters(in: TextNormalizer.normalize("\u{1C}")).isEmpty)
        // Portuguese accents and ordinary maths signs are safe, before and after normalizing.
        #expect(TextNormalizer.unsafeCharacters(in: "Duração ±2 µF −3 kΩ").isEmpty)
        #expect(TextNormalizer.unsafeCharacters(in: TextNormalizer.normalize("Duração ±2 µF −3 kΩ")).isEmpty)
        // Invisible characters go.
        #expect(TextNormalizer.normalize("a\u{200B}b\u{FEFF}c\u{00AD}d") == "abcd")
    }
}
