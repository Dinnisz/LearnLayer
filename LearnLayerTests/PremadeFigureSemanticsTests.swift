import Foundation
import Testing
@testable import LearnLayer

@Suite struct PremadeFigureSemanticsTests {
    @Test func ruffiniDividesCubicByLinear() {
        let result = PremadeFigure.ruffiniDivide(coefficients: [1, -6, 11, -6], root: 1)
        #expect(result.bottom == [1, -5, 6])
        #expect(abs(result.remainder) < 1e-9)
    }

    @Test func orbital2p4UsesHundArrows() throws {
        let shells = PremadeFigure.parseElectronConfig("1s2 2s2 2p4")
        #expect(shells.count == 3)
        try #require(shells.count >= 3)
        let p = shells[2]
        #expect(p.electrons == 4)
        #expect(PremadeFigure.orbitalArrows(in: p, box: 0) == "↑↓")
        #expect(PremadeFigure.orbitalArrows(in: p, box: 1) == "↑")
        #expect(PremadeFigure.orbitalArrows(in: p, box: 2) == "↑")
    }

    @Test func histogramBarsGrowUpFromAxis() {
        let figure = PremadeFigure(type: "statsChart", params: ["bins": .array([.number(2), .number(5), .number(3)])])
        let scene = figure.compile(title: "t", language: "Portuguese (Portugal)")
        let bars = scene?.elements.filter { $0.kind == .rect } ?? []
        #expect(!bars.isEmpty)
        for bar in bars {
            guard let y = Double(bar.y ?? ""), let h = Double(bar.h ?? "") else { continue }
            #expect(h > 0)
            #expect(y >= 0.9)
        }
    }

    @Test func electronConfigParsesSpacedSubshells() {
        let shells = PremadeFigure.parseElectronConfig("1s2 2s2 2p4")
        #expect(shells.map { ($0.n, $0.kind, $0.electrons) } == [(1, "s", 2), (2, "s", 2), (2, "p", 4)])
    }

    @Test func ruffiniProductsAlignUnderTrailingCoefficients() throws {
        let figure = PremadeFigure(
            type: "ruffini",
            params: ["coefficients": .array([.number(1), .number(-6), .number(11), .number(-6)]), "root": .number(1)]
        )
        let scene = try #require(figure.compile(title: "t", language: "Portuguese (Portugal)"))
        let minusSixX = try #require(scene.elements.first { $0.text == "−6" }.flatMap { Double($0.x ?? "") })
        let productOneX = try #require(scene.elements.first { $0.text == "1" && $0.color == "muted" }.flatMap { Double($0.x ?? "") })
        #expect(abs(productOneX - minusSixX) < 1e-9)
    }

    @Test func electricFieldKeepsOppositeCharges() {
        let figure = PremadeFigure(
            type: "electricField",
            params: ["charges": .array([
                .object(["x": .number(3), "y": .number(3), "q": .number(1)]),
                .object(["x": .number(7), "y": .number(3), "q": .number(-1)]),
            ])]
        )
        let scene = figure.compile(title: "t", language: "English")
        let charges = scene?.elements.filter { $0.kind == .charge } ?? []
        #expect(charges.count == 2)
        let signs = charges.compactMap { Double($0.q ?? "") }
        #expect(signs.contains(where: { $0 > 0 }))
        #expect(signs.contains(where: { $0 < 0 }))
    }
}
