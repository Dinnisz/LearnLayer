import AppKit
import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The Mac's own reading of a question crop (no model): layout rules, with Vision's words given by hand.
@Suite
struct LocalTranscriberTests {
    private func word(_ text: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double = 0.05) -> LocalTranscriber.Word {
        .init(text: text, rect: CGRect(x: x, y: y, width: w, height: h), confidence: 1)
    }

    private func line(_ words: [LocalTranscriber.Word]) -> LocalTranscriber.Line {
        let rect = words.dropFirst().reduce(words[0].rect) { $0.union($1.rect) }
        return .init(text: words.map(\.text).joined(separator: " "), rect: rect, words: words)
    }

    private func blank() -> CGImage {
        let context = CGContext(data: nil, width: 800, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 800, height: 400))
        return context.makeImage()!
    }

    @Test func optionsInAGridShareRowsLeftToRight() {
        let lines = [
            line([word("Qual", 0.05, 0.05, 0.08), word("ponto?", 0.15, 0.05, 0.1)]),
            // Vision reads each column of a grid as its own line.
            line([word("(A)", 0.05, 0.4, 0.05), word("Ponto", 0.12, 0.4, 0.08)]), line([word("(B)", 0.5, 0.4, 0.05), word("Ponto", 0.57, 0.4, 0.08)]),
            line([word("(C)", 0.05, 0.6, 0.05), word("Ponto", 0.12, 0.6, 0.08)]), line([word("(D)", 0.5, 0.6, 0.05), word("Ponto", 0.57, 0.6, 0.08)]),
        ]
        let blocks = LocalTranscriber.transcribe(blank(), lines: lines).blocks
        #expect(blocks.dropFirst().map(\.text) == ["(A) Ponto", "(B) Ponto", "(C) Ponto", "(D) Ponto"])
    }

    @Test func aWideGapInOneLineOfTextIsNotAGrid() {
        let lines = [line([word("Calcule", 0.05, 0.1, 0.1), word("a", 0.5, 0.1, 0.03), word("corrente", 0.55, 0.1, 0.12)])]
        let blocks = LocalTranscriber.transcribe(blank(), lines: lines).blocks
        #expect(blocks.count == 1)
    }

    /// Words laid left to right on one row, from `x`, each `width` wide with a small space between.
    private func row(_ texts: [String], from x: Double, y: Double = 0.1, width: Double = 0.04) -> LocalTranscriber.Line {
        line(texts.enumerated().map { word($1, x + Double($0) * (width + 0.006), y, width) })
    }

    private let size = CGSize(width: 800, height: 400)

    /// teste1a 1(i): a whole part read as one formula looped for 16 s. Only its maths goes to the formula reader.
    @Test func proseAroundTheMathsIsLeftToVision() {
        let part = row(["i)", "Mostre", "que", "A∪B", "=", "]−√2,", "√2[", "∪", "{2}.", "Verifique", "se", "os", "conjuntos", "A,", "B,", "são"], from: 0.02, width: 0.05)
        let regions = LocalQuestionReader.mathRegions([part], size: size)
        #expect(regions.map(\.text) == ["A∪B = ]−√2, √2[ ∪ {2}."])
        #expect(regions[0].rect.minX > part.words[2].rect.maxX)
        // One prose word inside the maths stays with it (a branch's "se"), and a line with no prose is read whole.
        let branch = row(["xe-x,", "se", "x", "≤", "0."], from: 0.3)
        #expect(LocalQuestionReader.mathRegions([branch], size: size).map(\.rect) == [branch.rect])
    }

    /// teste1a: Vision split "A = {x ∈ R : (fraction) ≥ 0}" in two lines; each half alone was unsure.
    @Test func piecesOfOneFormulaOnOneRowAreReadTogether() {
        let left = row(["A", "=", "{x", "∈", "R", ":"], from: 0.05)
        let right = row(["≥", "0}"], from: left.rect.maxX + 0.06)
        let regions = LocalQuestionReader.mathRegions([left, right], size: size)
        #expect(regions.count == 1)
        #expect(regions.first?.text == "A = {x ∈ R : ≥ 0}")
        #expect(regions.first?.rect == left.rect.union(right.rect))
    }

    /// teste1a 4(ii): the "f" Vision read apart from "(x) = {" was left out of the crop.
    @Test func aNameReadApartJoinsItsFormula() {
        let name = line([word("f", 0.1, 0.1, 0.02)])
        let rest = row(["(x)", "=", "{"], from: 0.125)
        let regions = LocalQuestionReader.mathRegions([name, rest], size: size)
        #expect(regions.map(\.text) == ["f (x) = {"])
    }

    /// teste1a 4, 4(i): "g(x) =" was read apart from its brace's rows and, ending on "=", was never whole.
    @Test func aStartEndingOnARelationJoinsTheFormulaItIntroduces() {
        let start = row(["g(x)", "="], from: 0.05, y: 0.2)
        let first = row(["xe1-x2,", "se", "x", "≤", "0."], from: start.rect.maxX + 0.03, y: 0.15)
        let second = row(["sen(arccos(x)),", "se", "0<x<1;"], from: start.rect.maxX + 0.03, y: 0.25)
        let regions = LocalQuestionReader.mathRegions([start, first, second], size: size)
        #expect(regions.count == 1)
        #expect(regions.first?.rect == start.rect.union(first.rect).union(second.rect))
        #expect(regions.first?.text == "xe1-x2, se x ≤ 0. g(x) = sen(arccos(x)), se 0<x<1;")

        // On the next line, under it.
        let above = row(["f(x)", "="], from: 0.05, y: 0.1)
        let under = row(["x2", "+", "1"], from: 0.08, y: 0.16)
        #expect(LocalQuestionReader.mathRegions([above, under], size: size).map(\.text) == ["f(x) = x2 + 1"])
        // A whole formula is not joined to the next one.
        let whole = row(["f(x)", "=", "1"], from: 0.05, y: 0.1)
        #expect(LocalQuestionReader.mathRegions([whole, under], size: size).count == 2)
    }

    @Test func theOptionsOfAMultipleChoiceAreNotJoined() {
        let a = row(["(A)", "x", "=", "2"], from: 0.05), b = row(["(B)", "x", "=", "3"], from: a.rect.maxX + 0.05)
        #expect(LocalQuestionReader.mathRegions([a, b], size: size).count == 2)
    }

    /// A white picture with a black stroke from `top` to `bottom` (points, top-left origin) at x = 150.
    private func stroke(top: CGFloat, bottom: CGFloat) -> CGImage {
        let context = CGContext(data: nil, width: 800, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 800, height: 400))
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 150, y: 400 - bottom, width: 3, height: bottom - top))
        return context.makeImage()!
    }

    /// A crop grows over the ink its edge cuts (a numerator, a brace), as far as its reach, and not over prose.
    @Test func aCropGrowsOverTheInkItCuts() {
        let rect = CGRect(x: 100, y: 75, width: 200, height: 20), size = CGSize(width: 800, height: 400)
        let plain = LocalQuestionReader.crop(rect, lineHeight: 20, size: size, ink: InkMap(blank(), size: size), stops: [], padding: 4, reach: 1.6)
        #expect(plain.crop == rect.insetBy(dx: -4, dy: -4) && !plain.cut)

        let numerator = InkMap(stroke(top: 55, bottom: 80), size: size)
        let grown = LocalQuestionReader.crop(rect, lineHeight: 20, size: size, ink: numerator, stops: [], padding: 4, reach: 1.6)
        #expect(grown.grown.minY == 55 && grown.crop.minY == 51 && !grown.cut)
        let short = LocalQuestionReader.crop(rect, lineHeight: 20, size: size, ink: numerator, stops: [], padding: 4, reach: 0.5)
        #expect(short.grown.minY == 65 && short.cut)

        // Prose above stops it: the ink there is the sentence's, not the formula's.
        let tall = InkMap(stroke(top: 30, bottom: 80), size: size)
        let stopped = LocalQuestionReader.crop(rect, lineHeight: 20, size: size, ink: tall, stops: [CGRect(x: 120, y: 40, width: 60, height: 10)], padding: 4, reach: 1.6)
        #expect(stopped.grown.minY == 55 && !stopped.cut)
    }

    /// teste1a 2: a ∑ Vision did not read, just left of the formula and taller than its line (its limits). Read again
    /// for its lost sign, the crop grows left over it and then up and down over its limits; never over a label.
    @Test func aCropReadAgainForItsSignGrowsSidewaysOverIt() {
        let rect = CGRect(x: 100, y: 75, width: 200, height: 20), size = CGSize(width: 800, height: 400)
        let context = CGContext(data: nil, width: 800, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 800, height: 400))
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 80, y: 400 - 110, width: 12, height: 50))
        let sigma = InkMap(context.makeImage()!, size: size)

        let first = LocalQuestionReader.crop(rect, lineHeight: 20, size: size, ink: sigma, stops: [], padding: 4, reach: 2.6)
        #expect(first.grown.minX == 100 && first.grown.minY == 75)
        let wide = LocalQuestionReader.crop(rect, lineHeight: 20, size: size, ink: sigma, stops: [], padding: 4, reach: 2.6, sideStops: [])
        #expect(wide.grown.minX == 80 && wide.grown.minY <= 61 && wide.grown.maxY >= 109 && wide.grown.maxX == 300)
        let label = LocalQuestionReader.crop(rect, lineHeight: 20, size: size, ink: sigma, stops: [], padding: 4, reach: 2.6, sideStops: [CGRect(x: 78, y: 70, width: 16, height: 30)])
        #expect(label.grown.minX == 100)
    }

    /// One question's reading on the Mac stops at the first formula rejected for good, or at its clock ("local timeout"):
    /// the first reason given is the one kept.
    @Test func aQuestionsLocalReadingIsGivenUpOnceForTheFirstReason() {
        let budget = LocalQuestionReader.Budget(seconds: 60)
        #expect(budget.givenUp == nil && !budget.isOver)
        #expect(budget.giveUp("local confidence: x"))
        #expect(!budget.giveUp("local: a formula failed to read"))
        #expect(budget.givenUp == "local confidence: x")

        let late = LocalQuestionReader.Budget(seconds: 0)
        #expect(late.givenUp == "local timeout")
        #expect(!late.giveUp("local confidence: x"))
        #expect(LocalQuestionReader.timeLimit <= 15)
    }

    /// teste1a 3 and 4: Vision read the map in the statement as words («f: R | {0} → R», «g :100, 1|→ R»), wrong.
    /// The map goes to the formula reader; the sentence around it, article and all, stays with Vision.
    @Test func aMapInTheStatementIsReadAsMaths() {
        let three = row(["3.", "Considere", "a", "função", "f:", "R", "|", "{0}", "→", "R", "definida", "por"], from: 0.02)
        #expect(LocalQuestionReader.mathRegions([three], size: size).map(\.text) == ["f: R | {0} → R"])
        let four = row(["4.", "Considere", "a", "função", "g", ":100,", "1|→", "R", "definida", "por"], from: 0.02)
        #expect(LocalQuestionReader.mathRegions([four], size: size).map(\.text) == ["g :100, 1|→ R"])
        // A "?" Vision put in a word for an exponent is maths; a question's own is not.
        #expect(LocalQuestionReader.isMath(row(["xel-x?", "se", "x"], from: 0.1)))
        #expect(LocalQuestionReader.hasMathMarks("(A∪B) \\Q."))
        #expect(!LocalQuestionReader.hasMathMarks("A função g é diferenciável em x= 0? Justifique."))
        #expect(!LocalQuestionReader.hasMathMarks("Pode-se? Qual é o valor?"))
        // An item's label in brackets is not maths; an article next to maths may be a variable.
        #expect(!LocalQuestionReader.isMath(row(["[A]", "Ponto", "médio"], from: 0.1)))
        #expect(LocalQuestionReader.mathSegments(row(["se", "a", ">", "0"], from: 0.1)).map { $0.map(\.text) } == [["se", "a", ">", "0"]])
    }

    /// teste1a 4, 4(i): what Vision kept beside the formulas must fit them, or the question is not shown.
    @Test func wordsThatDoNotFitTheFormulasAreNotShown() {
        func formula(_ rect: CGRect, _ latex: String) -> LocalTranscriber.Formula { .init(rect: rect, latex: latex, isDisplay: false) }
        // Maths left to Vision: «g :100, 1|→ R» with no formula over it, and «xel-x?» beside the brace.
        let stem = row(["Considere", "a", "função", "g", ":100,", "1|→", "R"], from: 0.02)
        #expect(LocalQuestionReader.conflict(lines: [stem], formulas: []) != nil)
        #expect(LocalQuestionReader.conflict(lines: [row(["xel-x?", "se", "x", "≤", "0."], from: 0.3)], formulas: []) != nil)
        // The same with the map read as a formula: nothing left over.
        let map = stem.words[3...].dropFirst().reduce(stem.words[3].rect) { $0.union($1.rect) }
        #expect(LocalQuestionReader.conflict(lines: [stem], formulas: [formula(map, "g : ] - \\infty , 1 [ \\to \\mathbb { R }")]) == nil)

        // 4(i): the brace's crop took «sen» and half of «(arccos(x)),», which Vision kept.
        let branch = row(["sen", "(arccos(x)),"], from: 0.3, y: 0.3, width: 0.08)
        let cut = CGRect(x: 0.29, y: 0.29, width: 0.125, height: 0.07)
        let cases = "g ( x ) = \\begin{cases}x e ^ { 1 - x ^ { 2 } } \\\\ & \\text{sen ( ard )}\\end{cases}"
        #expect(LocalQuestionReader.conflict(lines: [branch], formulas: [formula(cut, cases)])?.contains("under a formula") == true)
        // A word of the formula's text that Vision also kept on its row.
        let said = row(["definida"], from: 0.55, y: 0.3, width: 0.08)
        #expect(LocalQuestionReader.conflict(lines: [said], formulas: [formula(cut, "x \\leq 0 \\text{ definida }")])?.contains("read twice") == true)
        // Two formulas half over each other; one inside the other is not a conflict (`deduplicated` keeps the whole one).
        let left = formula(CGRect(x: 0.1, y: 0.1, width: 0.3, height: 0.1), "a"), right = formula(CGRect(x: 0.3, y: 0.1, width: 0.3, height: 0.1), "b")
        #expect(LocalQuestionReader.conflict(lines: [], formulas: [left, right])?.contains("overlap") == true)
        let reading = FormulaReader.Reading(raw: "", minLogprob: -0.1, meanLogprob: -0.1, seconds: 0)
        let whole = LocalQuestionReader.Read.Found(formula: formula(CGRect(x: 0.1, y: 0.1, width: 0.6, height: 0.2), "whole"), reading: reading, lineText: "", verdict: .sure)
        let piece = LocalQuestionReader.Read.Found(formula: formula(CGRect(x: 0.4, y: 0.15, width: 0.25, height: 0.1), "piece"), reading: reading, lineText: "", verdict: .sure)
        #expect(LocalQuestionReader.deduplicated([piece, whole]).map(\.formula.latex) == ["whole"])
    }

    /// teste1a 4(iii): the text layer drew 4/5 as «4 5»; the part is read from its picture.
    @Test func aFractionFlattenedInTheTextLayerIsGarbled() {
        let part = "(iii) Escreva a equação da reta tangente ao gráfico de g no ponto de coordenadas (4 5 ,g(4 5 )) . Indique o valor da derivada da função inversa da função g restrita a ]0,1[ no ponto g(4 5 )."
        #expect(TextLayerMath.looksGarbled(part))
        #expect(PDFQuestionRead.needsPicture(part))
        #expect(TextLayerMath.looksGarbled("no ponto g(4 5 )."))
        #expect(!TextLayerMath.looksGarbled("no ponto de coordenadas (1, 2) e g(3)."))
    }

    @Test func kiloOhmAndSubscriptsAreRepairedInACircuitQuestion() {
        let context = LocalTranscriber.Context(text: "No circuito, a resistência R1 = 4 kQ")
        let fixed = Repair.apply("R1 = 4 kQ", context: context, isOption: false)
        #expect(fixed.contains("\\Omega") || fixed.contains("kΩ"))
        #expect(fixed.contains("R_{1}"))
    }
}
