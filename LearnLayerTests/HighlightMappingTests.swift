import Foundation
import Testing
@testable import LearnLayer

/// From the spoken marker to the box on the formula, and the one style each box gets:
/// a single symbol is tinted and circled, a whole formula is underlined, never both.
@Suite @MainActor
struct HighlightMappingTests {
    private let force = "F = ma"
    private let velocity = "v = v_0 + at"

    @Test func aSingleSymbolMapsToItsOwnBoxAndIsCircledNotUnderlined() throws {
        for term in ["F", "m", "a"] {
            let strokes = SpeechMarkLayout.strokes(for: .circle(term: term), latex: force, text: "a força", fontSize: 22)
            #expect(strokes.count == 1, "\(term)")
            let stroke = try #require(strokes.first)
            let atom = try #require(FormulaTerms.atomIndex(for: term, in: force))
            #expect(stroke.kind == .circle)
            #expect(stroke.atoms == [atom])
            #expect(stroke.onFormula)
            #expect(stroke.rect == FormulaTerms.atoms(in: force, fontSize: 22)[atom].rect)
            #expect(HighlightRules.style(of: stroke) == .circleSymbol)
        }
    }

    @Test func aSubscriptedSymbolIsTheSymbolWithItsSubscript() throws {
        let strokes = SpeechMarkLayout.strokes(for: .circle(term: "v_0"), latex: velocity, text: "", fontSize: 22)
        let stroke = try #require(strokes.first)
        let atom = try #require(FormulaTerms.atomIndex(for: "v_0", in: velocity))
        let plain = try #require(FormulaTerms.atomIndex(for: "v", in: velocity))
        #expect(atom != plain)
        #expect(stroke.atoms == [atom])
    }

    @Test func aWholeFormulaMapsToItsBoundsAndIsUnderlinedNotCircled() throws {
        let strokes = SpeechMarkLayout.strokes(for: .formula(latex: force), latex: force, text: "a força", fontSize: 22)
        #expect(strokes.count == 1)
        let stroke = try #require(strokes.first)
        #expect(stroke.kind == .underline)
        #expect(stroke.atoms.isEmpty)
        #expect(stroke.onFormula)
        #expect(stroke.rect == FormulaTerms.bounds(in: force, fontSize: 22))
        #expect(HighlightRules.style(of: stroke) == .underlineFormula)
    }

    @Test func aPhraseIsAFormulaUnderlineAndNeverARing() throws {
        let command = VoiceDrawingCommand.highlight(term: "força é igual", anchor: "força é igual")
        let strokes = SpeechMarkLayout.strokes(for: command, latex: force, text: "a força é igual", fontSize: 22)
        #expect(!strokes.isEmpty)
        #expect(strokes.allSatisfy { HighlightRules.style(of: $0) == .underlineFormula })
    }

    @Test func noMarkMixesTheTwoStyles() {
        let commands: [VoiceDrawingCommand] = [
            .circle(term: "a"),
            .highlight(term: "a", anchor: nil),
            .highlight(term: "ma"),
            .highlight(term: "força é igual", anchor: "força é igual"),
            .highlight(term: "", segment: 0),
            .formula(latex: force),
            .arrow(from: "F", to: "a", anchor: "força"),
        ]
        for latex in [force, velocity, "x = x_0 + v_0 t"] {
            for command in commands {
                let strokes = SpeechMarkLayout.strokes(for: command, latex: latex, text: "a força", fontSize: 22)
                #expect(HighlightRules.isConsistent(strokes), "\(command.kind) on \(latex)")
            }
        }
    }

    @Test func whenMarksOverlapARingedSymbolWinsAndTheFormulaLineWaits() {
        let drawing: [VoiceDrawingCommand] = [
            .highlight(term: "", segment: 0),
            .circle(term: "a"),
        ]
        let marks = VoiceCanvasPlan.marks(
            on: force, drawing: drawing, presented: force, spoken: "a força", active: [0, 1], fontSize: 22
        )
        #expect(marks.contains { HighlightRules.style(of: $0.stroke) == .underlineFormula })
        #expect(marks.contains { HighlightRules.style(of: $0.stroke) == .circleSymbol })
        let shown = HighlightRules.exclusive(marks)
        #expect(!shown.contains { HighlightRules.style(of: $0.stroke) == .underlineFormula })
        #expect(shown.contains { HighlightRules.style(of: $0.stroke) == .circleSymbol })

        let alone = marks.filter { HighlightRules.style(of: $0.stroke) == .underlineFormula }
        #expect(HighlightRules.exclusive(alone) == alone)
    }

    @Test func operatorsAndNumbersAreFoundByTheNameTheyAreSaidWith() throws {
        let integral = "\\int_0^T v\\,dt"
        let int = try #require(FormulaTerms.atomIndex(for: "integral", in: integral))
        #expect(FormulaTerms.atoms(in: integral)[int].base == "int")
        let circled = SpeechMarkLayout.strokes(for: .circle(term: "integral"), latex: integral, text: "", fontSize: 22)
        #expect(circled.first?.atoms == [int])

        let wave = "y = \\sin x"
        let sine = try #require(FormulaTerms.atomIndex(for: "seno", in: wave))
        #expect(FormulaTerms.atoms(in: wave)[sine].base == "sin")

        let square = "x^2 + 2x"
        let two = try #require(FormulaTerms.atomIndex(for: "dois", in: square))
        #expect(FormulaTerms.atoms(in: square)[two].base == "2")

        #expect(FormulaTerms.atomIndex(for: "integral", in: force) == nil)
    }

    @Test func aStrokeTakesAsLongAsItsWordsButNeverLessThanCanBeSeen() {
        #expect(HighlightTiming.drawSeconds(style: .circleSymbol, spoken: 0.1) == 0.55)
        #expect(HighlightTiming.drawSeconds(style: .circleSymbol, spoken: 0.8) == 0.8)
        #expect(HighlightTiming.drawSeconds(style: .circleSymbol, spoken: 9) == 1.1)
        #expect(HighlightTiming.drawSeconds(style: .underlineFormula, spoken: 2) == 2)
        #expect(HighlightTiming.drawSeconds(style: .underlineFormula, spoken: 0.2) == 0.8)
        #expect(HighlightTiming.drawSeconds(style: .underlineFormula, spoken: 30) == 3.2)
        #expect(HighlightTiming.drawSeconds(style: .underlineFormula, spoken: nil) == 1.1)
        #expect(HighlightTiming.drawSeconds(style: .circleSymbol, spoken: .nan) == 0.7)
        #expect(HighlightTiming.drawSeconds(style: .circleSymbol, spoken: -1) == 0.7)
    }

    @Test func theSecondsAMarkIsSaidForComeFromTheClockOrTheCharacters() {
        let timed = SpeechCue(index: 1, startUTF16: 0, endUTF16: 3, startTime: 1.0, endTime: 1.5)
        let plain = SpeechCue(index: 2, startUTF16: 10, endUTF16: 15, startTime: nil, endTime: nil)
        let spans = HighlightTiming.spans(of: [timed, plain], duration: 10, spokenLength: 100)
        #expect(abs((spans[1] ?? 0) - 0.5) < 1e-9)
        #expect(abs((spans[2] ?? 0) - 0.5) < 1e-9)
        let withoutClock = HighlightTiming.spans(of: [plain], duration: 0, spokenLength: 100)
        #expect(abs((withoutClock[2] ?? 0) - 5 * HighlightTiming.secondsPerCharacter) < 1e-9)
    }

    @Test func thePenFollowsTheLineItDraws() throws {
        let box = MarkRect(x: 10, y: 20, width: 30, height: 40)
        let ring = OrbAim.plan(kind: .circle, placed: box, ink: nil, spot: MarkRect(x: 0, y: 0, width: 42, height: 42))
        #expect(ring.shape == .pen)
        #expect(ring.path.count == PenRing.points(in: MarkRect(x: 0, y: 0, width: 30, height: 40)).count)
        let first = try #require(PenRing.points(in: MarkRect(x: 0, y: 0, width: 30, height: 40)).first)
        #expect(ring.path.first == MascotPoint(x: 10 + first.x, y: 20 + first.y))

        let line = OrbAim.plan(kind: .underline, placed: box, ink: nil, spot: MarkRect(x: 0, y: 0, width: 42, height: 42))
        #expect(line.shape == .pen)
        #expect(line.path.count == 2)
        #expect(line.path[0].x == 7)
        #expect(line.path[1].x == 44)
        #expect(line.path[0].y > 20 + 40, "the nib is on the underline, below the formula")

        let shaft = OrbAim.plan(kind: .arrow, placed: box, ink: nil, spot: MarkRect(x: 0, y: 0, width: 42, height: 42))
        #expect(shaft.shape == .arrow)

        let glyph = MarkRect(x: 50, y: 10, width: 8, height: 12)
        let pointed = OrbAim.plan(kind: .circle, placed: nil, ink: glyph, spot: MarkRect(x: 0, y: 0, width: 42, height: 42))
        #expect(pointed.shape == .arrow)
        #expect(pointed.path == [MascotPoint(x: 54, y: 8)])

        let nothing = OrbAim.plan(kind: .circle, placed: nil, ink: nil, spot: MarkRect(x: 4, y: 6, width: 42, height: 42))
        #expect(nothing.shape == .orb)
        #expect(nothing.center == MascotPoint(x: 25, y: 27))

        let target = MascotTarget(shape: .pen, center: line.center, path: line.path, startedAt: 100, duration: 2)
        var last = -Double.infinity
        for step in 0...20 {
            let x = target.tip(at: 100 + Double(step) / 10).x
            #expect(x >= last, "left to right")
            last = x
        }
        #expect(target.tip(at: 99).x == 7)
        #expect(target.tip(at: 103).x == 44)
    }

    @Test func aFormulaIsWrittenAlongItsBaselineLeftToRight() {
        let path = OrbAim.writingPath(width: 120, height: 30)
        #expect(path.count == 2)
        #expect(path[0].x == 0 && path[1].x == 120)
        #expect(path[0].y == path[1].y)
        #expect(OrbAim.writingSeconds(width: 40) < OrbAim.writingSeconds(width: 400))
        #expect(OrbAim.writingSeconds(width: 100_000) <= 2.4)
    }

    @Test func thereIsAlwaysAFillerToSay() {
        #expect(ThinkingFiller.phrase(at: 0) == "Deixa-me ver…")
        #expect(ThinkingFiller.phrase(at: ThinkingFiller.phrases.count) == ThinkingFiller.phrase(at: 0))
        #expect(!ThinkingFiller.phrase(at: -3).isEmpty)
        #expect(ThinkingFiller.locale == "pt-PT")
        #expect(ThinkingFiller.phrases.allSatisfy { !$0.isEmpty })
    }
}
