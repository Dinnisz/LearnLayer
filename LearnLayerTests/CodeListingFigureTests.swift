//
//  CodeListingFigureTests.swift
//  LearnLayerTests
//

import CoreGraphics
import Testing
@testable import LearnLayer

/// A printed program is set as code (editor colours, indents kept), not redrawn as a picture of the page.
@Suite @MainActor
struct CodeListingFigureTests {
    private func figure(_ lines: [(String, CGFloat)]) -> VectorFigure {
        let char: CGFloat = 6
        let runs = lines.enumerated().map { index, line in
            VectorFigure.Run(text: line.0, rect: CGRect(x: 100 + line.1 * char, y: 500 - CGFloat(index) * 14, width: CGFloat(line.0.count) * char, height: 10))
        }
        return VectorFigure(shapes: [], labels: runs, region: CGRect(x: 90, y: 440, width: 200, height: 80), rasterShare: 0, unreadableWords: 0)
    }

    @Test func pythonListingKeepsItsIndent() {
        let listing = RenderedQuestion.codeListing(figure([
            ("total = 0", 0), ("for i in range(5):", 0), ("total += i * i", 4), ("print(total)", 0),
        ]))
        #expect(listing == "total = 0\nfor i in range(5):\n    total += i * i\nprint(total)")
    }

    @Test func graphLabelsAreNotCode() {
        #expect(RenderedQuestion.codeListing(figure([("y", 0), ("x", 20), ("O", 0)])) == nil)
    }
}
