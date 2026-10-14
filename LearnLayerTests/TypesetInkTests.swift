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
