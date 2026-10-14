import AppKit
import SwiftUI
import Testing
@testable import LearnLayer

/// The ring on a symbol is placed on the formula as it is typeset, not on a guess
/// from the LaTeX, so the `a` of `F = ma` is circled without touching the `m`.
@Suite @MainActor
struct TypesetInkTests {
    @Test func theRingOnAStaysOffTheM() throws {
        let latex = "F = ma"
        let a = try #require(FormulaTerms.atomIndex(for: "a", in: latex))
        let m = try #require(FormulaTerms.atomIndex(for: "m", in: latex))
        let glyph = try #require(TypesetInk.glyph(atom: a, in: latex, fontSize: 22))
        let size = try #require(TypesetInk.size(of: latex, fontSize: 22))
        #expect(glyph.size == size)
        #expect(glyph.ink.width > 3 && glyph.ink.height > 3)
        #expect(glyph.ink.x > size.width / 2)

        let letterM = try #require(TypesetInk.glyph(atom: m, in: latex, fontSize: 22))
        #expect(letterM.ink.x + letterM.ink.width <= glyph.ink.x + 0.5)

        try expectRoundRing(glyph, atom: a, in: latex)
        #expect(glyph.spread.left > 0, "the m moves aside")
        #expect(glyph.spread.right == 0)
        let toM = PenRing.gap(of: glyph.ring, to: glyph.left, within: letterM.ink, offsetX: -glyph.spread.left)
        #expect(toM >= 1, "the ring is \(toM) pt from the m")

        #expect(TypesetInk.tint(atom: a, in: latex, fontSize: 22, color: MathView.accentHex)?.size == size)
        #expect(TypesetInk.marked(atom: a, in: latex, color: "#FF0000") == "F = m\\textcolor{#FF0000}{a}")
        #expect(TypesetInk.glyph(atom: 9, in: latex, fontSize: 22) == nil)
    }

    @Test func theRingOnTheAOfHalfATSquaredIsRoundAndTheNeighboursMoveAside() throws {
        let latex = "x(t) = x_{0} + v_{0} t + \\frac{1}{2} a t^{2}"
        let a = try #require(FormulaTerms.atomIndex(for: "a", in: latex))
        let glyph = try #require(TypesetInk.glyph(atom: a, in: latex, fontSize: 22))
        try expectRoundRing(glyph, atom: a, in: latex)
        #expect(glyph.spread.right > 0, "the t moves aside")
    }

    @Test func everySymbolIsRingedClearOfAllOtherInkOrOnlyTinted() throws {
        let cases: [(latex: String, term: String, what: String)] = [
            ("\\omega = \\frac{2\\pi}{T}", "π", "a fraction numerator"),
            ("\\omega = \\frac{2\\pi}{T}", "T", "a fraction denominator"),
            ("\\omega = \\frac{2\\pi}{T}", "ω", "a Greek letter"),
            ("v = \\frac{\\Delta x}{\\Delta t}", "Δ", "a Greek letter over a fraction bar"),
            ("v = \\frac{\\Delta x}{\\Delta t}", "t", "a denominator next to a Greek letter"),
            ("d = \\sqrt{x^{2} + y^{2}}", "y", "a symbol under a radical"),
            ("x(t) = x_{0} + v_{0} t", "x", "a symbol next to a parenthesis"),
            ("v = v_{0} + a t", "v_0", "a subscript"),
            ("x(t) = x_{0} + v_{0} t + \\frac{1}{2} a t^{2}", "x_0", "a subscript after a parenthesis"),
        ]
        for item in cases {
            let label = "\(item.what), \(item.term) in \(item.latex)"
            let atom = try #require(FormulaTerms.atomIndex(for: item.term, in: item.latex), "\(label): no atom")
            guard let glyph = TypesetInk.glyph(atom: atom, in: item.latex, fontSize: 22) else {
                let reason = TypesetInk.failure(atom: atom, in: item.latex, fontSize: 22) ?? "unknown"
                Issue.record("\(label) is not measured: \(reason)")
                continue
            }
            expectCleanRingOrTintOnly(glyph, atoms: [atom], in: item.latex, label: label)
        }

        let fraction = "\\omega = \\frac{2\\pi}{T}"
        let denominator = try #require(FormulaTerms.atomIndex(for: "T", in: fraction))
        let lowered = try #require(TypesetInk.glyph(atom: denominator, in: fraction, fontSize: 22))
        #expect(lowered.ringed, "a lone denominator moves down off its bar to be ringed")
        #expect(lowered.lift > 0 && lowered.lift <= PenRing.maximumLift, "lift \(lowered.lift)")
        #expect(TypesetInk.layers(atom: denominator, in: fraction, fontSize: 22)?.own != nil)
        let radical = "d = \\sqrt{x^{2} + y^{2}}"
        let y = try #require(FormulaTerms.atomIndex(for: "y", in: radical))
        let underTheRule = TypesetInk.glyph(atom: y, in: radical, fontSize: 22)
        #expect(underTheRule?.keepsScript == false, "the base and the superscript are coloured apart under a radical")
        #expect(TypesetInk.marked(atom: y, in: radical, color: "#FF0000", keepingScript: false)
            == "d = \\sqrt{x^{2} + \\textcolor{#FF0000}{y}^{\\textcolor{#FF0000}{2}}}")
        if let underTheRule {
            let xAtom = try #require(FormulaTerms.atomIndex(for: "x", in: radical))
            let x = try #require(TypesetInk.glyph(atom: xAtom, in: radical, fontSize: 22))
            #expect(underTheRule.ink.height > x.ink.height * 0.9, "the y is measured with its square")
        }
        #expect(TypesetInk.marked(atom: 0, in: radical, color: "#FF0000", keepingScript: false) == nil)
    }

    /// Either a round ring round all of the symbol, `PenRing.clearance` clear of every
    /// other glyph, bar, and bracket once the neighbours have moved; or no ring and no
    /// spread, only the tint.
    private func expectCleanRingOrTintOnly(_ glyph: TypesetInk.Glyph, atoms: [Int], in latex: String, label: String) {
        let aspect = PenRing.aspect(of: glyph.ring)
        let encloses = PenRing.encloses(glyph.ring, ink: glyph.own, margin: 1)
        print(VoiceCheckPlan.ringLine(
            frame: "test", symbol: label, gap: glyph.gap, aspect: aspect, encloses: encloses, spread: glyph.spread,
            lift: glyph.lift, ringed: glyph.ringed, nearest: glyph.nearest
        ))
        #expect(glyph.own.bits.contains(true), "\(label): no ink")
        #expect(TypesetInk.tint(atoms: atoms, in: latex, fontSize: 22, color: MathView.accentHex) != nil, "\(label): no tint")
        guard glyph.ringed else {
            #expect(glyph.spread.isNone, "\(label): a tint alone moves nothing")
            #expect(glyph.drawnRing == nil)
            #expect(TypesetInk.layers(atoms: atoms, in: latex, fontSize: 22) == nil)
            return
        }
        #expect(glyph.drawnRing == glyph.liftedRing)
        #expect(encloses, "\(label): the ring cuts the glyph")
        #expect(aspect <= PenRing.maximumAspect, "\(label): aspect \(aspect)")
        #expect(glyph.gap >= PenRing.clearance, "\(label): the ring is \(glyph.gap) pt from other ink")
        #expect(glyph.spread.left <= PenRing.maximumSpread && glyph.spread.right <= PenRing.maximumSpread)
        expectWholeGlyphsMoveApart(own: glyph.own, parts: glyph.parts, spread: glyph.spread)
        let standing = PenRing.inkGap(glyph.own, to: glyph.others, upTo: 3)
        let moved = PenRing.inkGap(glyph.own, offsetY: glyph.lift, to: glyph.others, upTo: 3)
        #expect(moved >= min(PenRing.glyphGap, standing), "\(label): the lifted symbol is \(moved) pt from other ink")
        if glyph.moves {
            #expect(TypesetInk.layers(atoms: atoms, in: latex, fontSize: 22) != nil, "\(label): no layers to move")
        }
    }

    @Test func aSymbolOfTwoGlyphsIsMeasuredAndRingedAsOne() throws {
        let latex = "v = \\frac{\\Delta x}{\\Delta t}"
        let run = try #require(FormulaTerms.symbolAtoms(for: "Δt", in: latex))
        #expect(run == [3, 4])
        #expect(TypesetInk.marked(atoms: run, in: latex, color: "#FF0000")
            == "v = \\frac{\\Delta x}{\\textcolor{#FF0000}{\\Delta t}}")
        #expect(TypesetInk.marked(atoms: [2, 4], in: latex, color: "#FF0000") == nil, "only atoms written together")
        guard let glyph = TypesetInk.glyph(atoms: run, in: latex, fontSize: 22) else {
            Issue.record("Δt is not measured: \(TypesetInk.failure(atoms: run, in: latex, fontSize: 22) ?? "unknown")")
            return
        }
        let delta = try #require(TypesetInk.glyph(atom: 3, in: latex, fontSize: 22))
        let t = try #require(TypesetInk.glyph(atom: 4, in: latex, fontSize: 22))
        let numerator = try #require(TypesetInk.glyph(atom: 1, in: latex, fontSize: 22))
        #expect(glyph.ink.x <= delta.ink.x + 0.01 && glyph.ink.x + glyph.ink.width >= t.ink.x + t.ink.width - 0.01)
        #expect(glyph.ink.y > numerator.ink.y + numerator.ink.height, "the denominator's Δ, under the bar")
        expectCleanRingOrTintOnly(glyph, atoms: run, in: latex, label: "Δt in \(latex)")
    }

    /// A round ring around every ink pixel of the glyph, clear of the rest of the
    /// formula once the neighbours have moved aside, and masks to move them.
    private func expectRoundRing(_ glyph: TypesetInk.Glyph, atom: Int, in latex: String) throws {
        #expect(glyph.own.bits.contains(true))
        #expect(PenRing.encloses(glyph.ring, ink: glyph.own, margin: 1), "the ring cuts the glyph")
        let aspect = PenRing.aspect(of: glyph.ring)
        #expect(aspect <= PenRing.maximumAspect, "the ring is \(aspect) times wider than tall, or taller than wide")
        #expect(glyph.gap >= PenRing.clearance, "the ring is \(glyph.gap) pt from other ink")
        #expect(!glyph.spread.isNone)
        #expect(glyph.spread.left <= PenRing.maximumSpread && glyph.spread.right <= PenRing.maximumSpread)
        let leftOrMiddle: [Bool] = zip(glyph.left.bits, glyph.middle.bits).map { $0 || $1 }
        let covered: [Bool] = zip(leftOrMiddle, glyph.right.bits).map { $0 || $1 }
        #expect(covered == glyph.others.bits)
        #expect(glyph.parts.leftCut != nil || glyph.spread.left == 0)
        #expect(glyph.parts.rightCut != nil || glyph.spread.right == 0)
        expectWholeGlyphsMoveApart(own: glyph.own, parts: glyph.parts, spread: glyph.spread)
        let gaps = PenRing.glyphGaps(own: glyph.own, parts: glyph.parts, spread: glyph.spread)
        let closest: Double = gaps.map(\.after).min() ?? .infinity
        #expect(closest >= PenRing.glyphGap, "after the spread two glyphs are \(closest) pt apart")
        #expect(TypesetInk.layers(atom: atom, in: latex, fontSize: 22) != nil)
    }

    @Test func theCanvasDrawsOnlyTheMarkBeingSaid() throws {
        let reply = try VoiceTutorReply.decode(from: """
        {"spoken":"A força é o [[0]]F, e a aceleração é o [[1]]a.","drawing":[
          {"op":"formula","term":null,"from":null,"to":null,"latex":"F = ma","expression":null,"variable":null,"xMin":null,"xMax":null,"segment":0,"anchor":null,"point":null},
          {"op":"circle","term":"a","from":null,"to":null,"latex":null,"expression":null,"variable":null,"xMin":null,"xMax":null,"segment":null,"anchor":null,"point":null}
        ]}
        """)
        func blue(active: [Int]) throws -> Int {
            let canvas = VoiceCanvas(
                reply: reply, started: [0, 1], active: active, cues: [], graphs: VoiceGraphSession(), band: 0, traces: false
            )
            .padding(10)
            .frame(width: 300, alignment: .leading)
            .background(Color.black)
            let renderer = ImageRenderer(content: canvas)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            var count = 0
            for x in 0..<bitmap.pixelsWide {
                for y in 0..<bitmap.pixelsHigh {
                    guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                    if color.blueComponent > 0.45, color.blueComponent > color.redComponent + 0.25 { count += 1 }
                }
            }
            return count
        }
        #expect(try blue(active: []) == 0)
        #expect(try blue(active: [1]) > 20)
    }
}
