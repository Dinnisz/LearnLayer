import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// Label shapes and the rules that tell a part from an option row, on plain text.
@Suite @MainActor
struct QuestionLabelsTests {
    private func labels(_ expression: NSRegularExpression, in text: String) -> [String] {
        let string = text as NSString
        return expression.matches(in: text, range: NSRange(location: 0, length: string.length)).map {
            string.substring(with: $0.range(at: 1))
        }
    }

    @Test func nestedLabelsMatchAtThreeAndFourLevels() {
        let text = """
        1.2.1. Terceiro nível
        1.2.2 Sem ponto final
          2.3.1.4 Quatro níveis
        1.2. Dois níveis não são aninhados
        3.14 é um número no início de uma linha
        12.03.2019 uma data
        """
        #expect(labels(QuestionLabels.nestedExpression, in: text) == ["1.2.1", "1.2.2", "2.3.1.4"])
    }

    @Test func ordinalLabelsMatchLikeNumbers() {
        let pattern = try! NSRegularExpression(pattern: QuestionLabels.topPattern)
        let text = "1o) Um automóvel\n 12º) Outro texto\n3.º) Mais um\n4o)\nQuanto vale?\n5) Normal\n"
        #expect(labels(pattern, in: text) == ["1o)", "12º)", "3.º)", "4o)", "5)"])
    }

    /// MAP2 23/24 (a TeX paper): the score glued to the label, words glued to each other.
    @Test func aLabelWithItsScoreGluedOnIsFound() {
        let pattern = try! NSRegularExpression(pattern: QuestionLabels.topPattern)
        let text = """
        1)(4.0)EmR4,considereU=L(f(1;0;0; 1);(1; 1;0; 1)g)
        2)(4.0)DetermineafactorizaÁ„oCRdamatriz2
        5) (2.0)SejaA2M3 3(R)talquepA( )=(2 )(3 )2.
        6)(3.0)SejaA2Mn n(R)talque A R, tr(A2)=tr(A3)
        7)(x) não é um rótulo
        3)2 nem isto
        """
        #expect(labels(pattern, in: text) == ["1)", "2)", "5)", "6)"])
    }

    @Test func aSecondColumnOrdinalAfterTextOnTheSameLineIsFound() {
        let text = "1o) texto da primeira coluna   2o) texto da segunda coluna"
        #expect(labels(QuestionLabels.midLineOrdinalExpression, in: text) == ["2o)"])
    }

    @Test func aFormulaIsAPartHoweverShort() {
        #expect(QuestionLabels.isSubItem(body: "g(x)\n", instructions: "8. Considere f e g.", numbered: true))
        #expect(QuestionLabels.isSubItem(body: " f'(x) = 2x\n", instructions: "", numbered: true))
        #expect(QuestionLabels.isSubItem(body: "(x+1)² − 4\n", instructions: "", numbered: true))
        #expect(QuestionLabels.isSubItem(body: "3\n", instructions: "", numbered: true))
    }

    @Test func wordsOnANumberedPageArePartsUnlessTheyAreOptionRows() {
        let ask = "2. Considere a função f representada no referencial."
        #expect(QuestionLabels.isSubItem(body: "Indique o domínio da função.\n", instructions: ask, numbered: true))
        #expect(!QuestionLabels.isSubItem(body: "Basalto\n", instructions: "3. Associe as colunas.", numbered: true))
        #expect(!QuestionLabels.isSubItem(body: "Indique o domínio.\n", instructions: "3. Complete os espaços com as palavras.", numbered: true))
        #expect(!QuestionLabels.isSubItem(body: "Basalto\n", instructions: "3. Para cada letra, indique o número da opção.", numbered: true))
    }

    @Test func headerRowsAndGapsAreNotParts() {
        #expect(!QuestionLabels.isSubItem(body: "(b) (c) (d)\n", instructions: "", numbered: false))
        #expect(!QuestionLabels.isSubItem(body: ", originando o composto\n", instructions: "", numbered: false))
        #expect(!QuestionLabels.isSubItem(body: "   \n", instructions: "", numbered: false))
    }

    @Test func aWrappedWordIsJoinedAndAStrayFullStopGoesBack() {
        #expect(TextNormalizer.joiningBrokenLines("Um automó-\nvel parte") == "Um automóvel parte")
        #expect(TextNormalizer.joiningBrokenLines("a aceleração é 2 m/s2\n.") == "a aceleração é 2 m/s2.")
        #expect(TextNormalizer.joiningBrokenLines("x -\ny") == "x -\ny")
        #expect(TextNormalizer.joiningBrokenLines("- primeiro\n- segundo") == "- primeiro\n- segundo")
        #expect(TextNormalizer.normalize("Um automó-\nvel") == "Um automóvel")
    }

    @Test func twoColumnsAreFoundFromTheirLines() throws {
        func lines(x: Double, count: Int) -> [CGRect] {
            (0..<count).map { CGRect(x: x, y: 700 - Double($0) * 20, width: 230, height: 11) }
        }
        let layout = PDFColumns.layout(lines: lines(x: 40, count: 10) + lines(x: 320, count: 10), pageWidth: 595)
        let found = try #require(layout)
        #expect(found.gutter > 270 && found.gutter < 320)
        #expect(found.column(of: 100) == 0 && found.column(of: 400) == 1)
        #expect(found.leftBottom == 520 && found.rightBottom == 520)
        // One column of text, or lines that cross the middle, is not two columns.
        #expect(PDFColumns.layout(lines: lines(x: 40, count: 20), pageWidth: 595) == nil)
        let wide = (0..<20).map { CGRect(x: 40, y: 700 - Double($0) * 20, width: 500, height: 11) }
        #expect(PDFColumns.layout(lines: wide, pageWidth: 595) == nil)
    }

    @Test func columnsReadLeftToRightThenTopToBottom() {
        let layout = PDFColumns.Layout(gutter: 300, left: 40...270, right: 330...560, leftBottom: 100, rightBottom: 100)
        let points: [(String, CGPoint)] = [
            ("r1", CGPoint(x: 350, y: 700)), ("l2", CGPoint(x: 60, y: 500)),
            ("l1", CGPoint(x: 60, y: 700)), ("r2", CGPoint(x: 350, y: 400)),
        ]
        let ordered = PDFColumns.readingOrder(points, in: layout) { $0.1 }.map { $0.0 }
        #expect(ordered == ["l1", "l2", "r1", "r2"])
    }
}
