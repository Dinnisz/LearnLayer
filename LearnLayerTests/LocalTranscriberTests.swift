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

    @Test func kiloOhmAndSubscriptsAreRepairedInACircuitQuestion() {
        let context = LocalTranscriber.Context(text: "No circuito, a resistência R1 = 4 kQ")
        let fixed = Repair.apply("R1 = 4 kQ", context: context, isOption: false)
        #expect(fixed.contains("\\Omega") || fixed.contains("kΩ"))
        #expect(fixed.contains("R_{1}"))
    }
}
