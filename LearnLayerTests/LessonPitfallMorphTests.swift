//
//  LessonPitfallMorphTests.swift
//  LearnLayerTests
//

import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The «Watch out» tag a lesson hangs on a step, and a solution line turning into the next one
/// (the token diff, and when it gives way to a crossfade). No network.
@Suite(.serialized) @MainActor
struct LessonPitfallMorphTests {
    private let geometry = LessonGeometry(size: CGSize(width: 100, height: 50), text: "q", quoteRects: { _ in [] })

    // MARK: Tokens

    @Test func aLineIsCutIntoPiecesWithTheirScripts() {
        let pieces = EquationMorph.tokens(#"C_{n}=C_{0}\,(1+r)^{n}"#).map(\.latex)
        #expect(pieces == ["C_{n}", "=", "C_{0}", "(", "1", "+", "r", ")^{n}"])
    }

    @Test func aNumberWithDecimalCommaAndThinSpacesIsOnePiece() {
        let pieces = EquationMorph.tokens(#"1{,}05^{10}\approx 1{,}628\,894\,6"#)
        #expect(pieces.map(\.latex) == ["1{,}05^{10}", "\\approx", "1{,}628\\,894\\,6"])
        #expect(pieces.last?.key == "1,6288946")
    }

    @Test func aFractionIsOnePieceAndSpacingCommandsAreDropped() {
        let pieces = EquationMorph.tokens(#"\dfrac{a}{b} \quad + \left( x \right)"#).map(\.latex)
        #expect(pieces == ["\\dfrac{a}{b}", "+", "(", "x", ")"])
        #expect(EquationMorph.key("\\dfrac{a}{b}") == EquationMorph.key("\\frac{a}{b}"))
    }

    @Test func theLastRowOfAnAlignedBlockIsTheLineItEndsOn() {
        let block = #"\begin{aligned} 3x^2 - 6x - 9 &= 0 \\ 3(x - 3)(x + 1) &= 0 \end{aligned}"#
        #expect(EquationMorph.isMultiline(block))
        #expect(EquationMorph.lastRow(block) == "3(x - 3)(x + 1) = 0")
        #expect(EquationMorph.lastRow("x = 1") == "x = 1")
    }

    // MARK: Diff

    @Test func substitutingDataKeepsTheFormulasShapeAndMergesTheLetters() {
        let before = EquationMorph.tokens(#"C_{n}=C_{0}\,(1+r)^{n}"#)
        let after = EquationMorph.tokens(#"C_{10}=1000\,(1+0{,}05)^{10}"#)
        let changes = EquationMorph.diff(before, after)
        #expect(changes == [
            .merge(from: [0], into: 0), .keep(from: 1, to: 1),
            .merge(from: [2], into: 2), .keep(from: 3, to: 3), .keep(from: 4, to: 4), .keep(from: 5, to: 5),
            .merge(from: [6, 7], into: 6), .appear(to: 7),
        ])
        #expect(EquationMorph.matchRatio(changes, before.count, after.count) == 0.5)
        guard case .morph = EquationMorph.plan(from: #"C_{n}=C_{0}\,(1+r)^{n}"#, to: #"C_{10}=1000\,(1+0{,}05)^{10}"#) else {
            Issue.record("a substitution should morph"); return
        }
    }

    @Test func aTermThatGoesIsCancelledAndANewOneAppears() {
        let gone = EquationMorph.diff(EquationMorph.tokens("x+0"), EquationMorph.tokens("x"))
        #expect(gone == [.keep(from: 0, to: 0), .cancel(from: 1), .cancel(from: 2)])
        let new = EquationMorph.diff(EquationMorph.tokens("3x"), EquationMorph.tokens("3x+1"))
        #expect(new == [.keep(from: 0, to: 0), .keep(from: 1, to: 1), .appear(to: 2), .appear(to: 3)])
    }

    @Test func aPieceFoundOutOfOrderMoves() {
        let changes = EquationMorph.diff(EquationMorph.tokens("a+b"), EquationMorph.tokens("b+a"))
        // One piece stays in order; the two others are found again elsewhere: nothing is struck out or new.
        #expect(changes.filter { if case .keep = $0 { true } else { false } }.count == 1)
        #expect(changes.filter { if case .move = $0 { true } else { false } }.count == 2)
        #expect(EquationMorph.matchRatio(changes, 3, 3) == 1)
    }

    @Test func everyPieceOfBothLinesIsAccountedForOnce() {
        let before = EquationMorph.tokens(#"f(-1) = (-1)^3 - 3(-1)^2 - 9(-1) + 5"#)
        let after = EquationMorph.tokens(#"f(-1) = -1 - 3 + 9 + 5"#)
        var from: [Int] = [], to: [Int] = []
        for change in EquationMorph.diff(before, after) {
            switch change {
            case .keep(let a, let b), .move(let a, let b): from.append(a); to.append(b)
            case .cancel(let a): from.append(a)
            case .merge(let a, let b): from += a; to.append(b)
            case .appear(let b): to.append(b)
            case .gather, .combine, .substitute: Issue.record("the raw diff only keeps, moves, cancels, merges and appears")
            }
        }
        #expect(from.sorted() == Array(before.indices))
        // A merge stands for the first new piece of its gap; the others appear: every new piece once.
        #expect(to.sorted() == Array(after.indices))
    }

    // MARK: Fallback

    @Test func unreliableAlignmentsCrossfade() {
        // A block that is not an aligned one (a table) can't be laid out as rows; an aligned block
        // with nothing in common with the old line has no row to grow out of it.
        #expect(EquationMorph.plan(from: "a+b", to: #"\begin{array}{c|c} x & 1 \\ y & 2 \end{array}"#) == .crossfade(.multiline))
        #expect(EquationMorph.plan(from: "a+b", to: #"\begin{aligned} x &= 1 \\ y &= 2 \end{aligned}"#) == .crossfade(.lowMatch))
        #expect(EquationMorph.plan(from: "", to: "x = 1") == .crossfade(.empty))
        #expect(EquationMorph.plan(from: "a+b+c", to: #"\sqrt{y}\approx 7"#) == .crossfade(.lowMatch))
        let long = (1...45).map { "x_{\($0)}" }.joined(separator: "+")
        #expect(EquationMorph.plan(from: long, to: long) == .crossfade(.tooLong))
        // An aligned block as the old line is read by its last row.
        guard case .morph = EquationMorph.plan(from: #"\begin{aligned} y &= 2 \\ x &= 1 \end{aligned}"#, to: "x = 1 + 0") else {
            Issue.record("the last row of the old block should morph"); return
        }
    }

    @Test func piecesThatWouldNotLookLikeTheTypesetLineCrossfade() {
        #expect(EquationMorph.layoutAgrees(parts: 90, whole: 100))
        #expect(EquationMorph.layoutAgrees(parts: 100, whole: 100))
        #expect(!EquationMorph.layoutAgrees(parts: 120, whole: 100))
        #expect(!EquationMorph.layoutAgrees(parts: 50, whole: 100))
        #expect(!EquationMorph.layoutAgrees(parts: 0, whole: 0))
    }

    @Test func theSpareWidthGoesMostlyAroundRelations() {
        #expect(EquationMorph.positions(widths: [10, 10], weights: [0.5, 0.5], whole: 30) == [0, 20])
        let tokens = EquationMorph.tokens("a=b")
        let weights = tokens.indices.map { EquationMorph.spaceWeight(tokens, at: $0) }
        #expect(weights == [0.5, 5, 0.5])
        #expect(EquationMorph.positions(widths: [10, 10, 10], weights: weights, whole: 52) == [0, 21, 42])
        // A leading minus is the number's own sign, not a gap between terms.
        let signed = EquationMorph.tokens("-1+2")
        #expect(EquationMorph.spaceWeight(signed, at: 0) == 0.5 && EquationMorph.spaceWeight(signed, at: 2) == 4)
    }

    // MARK: Timing

    @Test func whatGoesIsGoneBeforeWhatReplacesItShows() {
        typealias Timing = EquationMorph.Timing
        #expect(Timing.outgoing(0) == 1 && Timing.incoming(0) == 0)
        #expect(Timing.outgoing(1) == 0 && Timing.incoming(1) == 1)
        // Never both on screen: no overprinting of an old piece and the one in its place.
        for step in 0...200 {
            let t = Double(step) / 200
            #expect(Timing.outgoing(t) == 0 || Timing.incoming(t) == 0, "both visible at t=\(t)")
        }
        #expect(Timing.outgoing(Timing.outEnd) == 0)
        #expect(Timing.outEnd < Timing.inStart)
        // The strike is drawn while the piece is still there.
        #expect(Timing.strike(Timing.outEnd * 0.5) == 1 && Timing.outgoing(Timing.outEnd * 0.5) > 0.4)
    }

    @Test func whatStaysWaitsForTheOthersToGoThenSlidesBeforeTheNewComeIn() {
        typealias Timing = EquationMorph.Timing
        #expect(Timing.travel(0.2) == 0)
        #expect(Timing.travel(1) == 1)
        // While anything new is half there, what stays has nearly arrived.
        let half = (Timing.inStart + 1) / 2
        #expect(Timing.travel(half) == 1)
        // Leaving lifts up, arriving rises into place.
        #expect(Timing.lift(Timing.outEnd) < 0 && Timing.rise(1) == 0 && Timing.rise(Timing.inStart) > 0)
    }

    @Test func thePitfallsWhyIsTheQuieterLine() {
        #expect(PitfallTag.whySize(13) < 13)
        #expect(PitfallTag.lineSpacing > 0)
    }

    // MARK: The lesson moves the formula

    private func walk(pitfallOn step: Int? = nil) -> MascotLesson {
        var second = MascotLesson.Beat(say: "Now we put the data in.", show: [.init(op: "highlight", step: 2)])
        if let step {
            second.show.append(.init(op: "pitfall", step: step, mistake: "Using 1 + r = 0,05", why: "The one keeps the money you already have."))
        }
        return MascotLesson(beats: [
            .init(say: "The formula first.", show: [.init(op: "highlight", step: 1)]),
            second,
            .init(say: "Still on the same line.", show: []),
            .init(say: "Then the power.", show: [.init(op: "highlight", step: 3)]),
        ])
    }

    @Test func aBeatThatMovesToAnotherLineMorphsFromTheOneBefore() {
        let run = LessonRun()
        run.pose(walk(), beat: 0, geometry: geometry)
        #expect(run.morph == nil)
        run.pose(walk(), beat: 1, geometry: geometry)
        #expect(run.morph?.from == 0 && run.morph?.to == 1)
        // A still picture holds the formula where the beat leaves it; a frame holds it mid-way.
        #expect(run.morph?.frozen == 1)
        run.holdMorph(at: 0.4)
        #expect(run.morph?.progress(at: .distantFuture) == 0.4)
        // A beat that stays on its line has no morph of its own.
        run.pose(walk(), beat: 2, geometry: geometry)
        #expect(run.morph == nil && run.step == 1)
        run.pose(walk(), beat: 3, geometry: geometry)
        #expect(run.morph?.from == 1 && run.morph?.to == 2)
        // A beat that names the line it is already on does not move it again.
        let again = MascotLesson(beats: walk().beats + [.init(say: "Same power.", show: [.init(op: "highlight", step: 3)])])
        run.pose(again, beat: 4, geometry: geometry)
        #expect(run.morph == nil)
    }

    @Test func theMorphTakesPartOfTheBeatsSpokenTime() {
        #expect(LessonRun.morphSeconds("Hi.") == 0.9)
        #expect(LessonRun.morphSeconds(String(repeating: "word ", count: 80)) == 2.4)
        let morph = LessonRun.Morph(from: 0, to: 1, beat: 1, started: Date(timeIntervalSince1970: 0), duration: 2)
        #expect(morph.progress(at: Date(timeIntervalSince1970: 1)) == 0.5)
        #expect(morph.progress(at: Date(timeIntervalSince1970: 5)) == 1)
    }

    // MARK: Pacing to the voice

    @Test func rowsArePacedAcrossTheVoice() {
        // 3 rows over 6 s of voice: the last has come in at 80% of it (4.8 s), the middle one
        // starts halfway to the last one's start.
        var pacer = MorphPacer(stages: 3, stageLength: 2.4, voice: 6)
        let pacing = pacer.pacing(now: 0)
        #expect(pacing.starts[0] == 0 && zip(pacing.lengths, [1.6, 1.28, 1.28]).allSatisfy { abs($0 - $1) < 1e-9 })
        #expect(abs(pacing.starts[1] - 1.76) < 1e-9 && abs(pacing.starts[2] - 3.52) < 1e-9)
        #expect(abs(pacing.total - 6 * MorphPacer.spread) < 1e-9)
        // A row never starts before the one above has played, however quick the voice.
        var quick = MorphPacer(stages: 3, stageLength: 2.4, voice: 0.2)
        let rushed = quick.pacing(now: 0)
        #expect(rushed.lengths[0] == MorphPacer.shortestRow)
        #expect(rushed.starts[1] >= rushed.starts[0] + rushed.lengths[0] && rushed.starts[2] >= rushed.starts[1] + rushed.lengths[1])
        // One line: the move is the beat's own length, not stretched to the voice.
        var single = MorphPacer(stages: 1, stageLength: 1.2, voice: 9)
        #expect(single.pacing(now: 0) == EquationMorph.Pacing(starts: [0], lengths: [1.2]))
    }

    @Test func theHeardVoiceMovesRowsNotYetBegun() {
        var pacer = MorphPacer(stages: 3, stageLength: 2.4, voice: 6)
        let planned = pacer.pacing(now: 0)
        // The voice began 0.5 s in and has said 20% after 2 s: 10 s long, not 6.
        pacer.heard(fraction: 0.2, elapsed: 2, at: 2.5)
        let heard = pacer.pacing(now: 2.5)
        #expect(heard.starts[0] == planned.starts[0] && heard.lengths[0] == planned.lengths[0])
        // Row 2 had begun at 1.76 s: it stays. Row 3 moves to end at 0.5 + 10 × 0.8.
        #expect(heard.starts[1] == planned.starts[1])
        #expect(abs(heard.starts[2] + heard.lengths[2] - (0.5 + 10 * 0.8)) < 1e-9)
        // Too little said to tell the length by: only the start is learned.
        var early = MorphPacer(stages: 2, stageLength: 2, voice: 4)
        _ = early.pacing(now: 0)
        early.heard(fraction: 0.01, elapsed: 0.1, at: 0.4)
        #expect(abs(early.pacing(now: 0.4).starts[1] - (0.3 + 4 * 0.8 - 1.28)) < 1e-9)
        // A row whose moment has passed starts now, never in the past.
        var late = MorphPacer(stages: 2, stageLength: 0.6, voice: 4)
        #expect(abs(late.pacing(now: 0).starts[1] - 2.72) < 1e-9)
        late.heard(fraction: 0.6, elapsed: 0.4, at: 1)
        #expect(late.pacing(now: 1).starts[1] == 1)
    }

    @Test func theVoiceLengthFallsBackToTheSpeakingRate() {
        let line = String(repeating: "a", count: 145)
        #expect(abs(MorphPacer.speakingSeconds(line) - 10) < 1e-9)
        #expect(MorphPacer.speakingSeconds("Sim.") == MorphPacer.voiceRange.lowerBound)
        #expect(MorphPacer.speakingSeconds(String(repeating: "palavra ", count: 200)) == MorphPacer.voiceRange.upperBound)
    }

    @Test func theRunPacesItsMorphByTheKnownVoiceThenTheHeardOne() throws {
        let lesson = MascotLesson(beats: [
            .init(say: "First line.", show: [.init(op: "highlight", step: 1)]),
            .init(say: "Now work the block out row by row.", show: [.init(op: "highlight", step: 2)]),
        ])
        var now = Date(timeIntervalSince1970: 100)
        let run = LessonRun()
        run.clock = { now }
        run.morphStages = { _, _ in 3 }
        // A voice length known before it plays wins over the speaking rate.
        run.voiceSeconds = { $0.hasPrefix("Now") ? 9 : nil }
        run.pose(lesson, beat: 1, geometry: geometry)
        run.holdMorph(at: 0.5)
        let known = try #require(run.morph?.pacing)
        #expect(known.starts.count == 3 && abs(known.total - 9 * 0.8) < 1e-9)
        // A held frame is not moved by the voice.
        run.voiceProgressed(fraction: 0.5, elapsed: 1)
        #expect(run.morph?.pacing == known)
        // Playing, the heard voice moves the rows not yet begun.
        let live = LessonRun()
        live.clock = { now }
        live.morphStages = { _, _ in 3 }
        live.pose(lesson, beat: 1, geometry: geometry)
        live.holdMorph(at: nil)
        now = now.addingTimeInterval(1)
        live.voiceProgressed(fraction: 0.25, elapsed: 1)
        #expect(abs((live.morph?.pacing?.total ?? 0) - 4 * 0.8) < 1e-9)
    }

    @Test func aMoveWaitsForItsVoiceToBeHeard() {
        let lesson = MascotLesson(beats: [
            .init(say: "First line.", show: [.init(op: "highlight", step: 1)]),
            .init(say: "Now work the block out row by row.", show: [.init(op: "highlight", step: 2)]),
        ])
        let start = Date(timeIntervalSince1970: 100)
        var now = start
        let run = LessonRun()
        run.clock = { now }
        run.morphStages = { _, _ in 3 }
        run.voiceIsOn = true
        run.pose(lesson, beat: 1, geometry: geometry)
        run.holdMorph(at: nil)
        // Nothing moves until the voice is heard, and not longer than its wait.
        #expect(run.morph?.started == start.addingTimeInterval(MorphPacer.voiceWait))
        #expect(run.morph?.progress(at: start.addingTimeInterval(1)) == 0)
        // Heard 1.2 s in, 0.2 s into its audio: the first row starts with the audio.
        now = start.addingTimeInterval(1.2)
        run.voiceProgressed(fraction: 0.02, elapsed: 0.2)
        #expect(run.morph?.started == start.addingTimeInterval(1))
        #expect(run.morph?.pacing?.starts.first == 0)
        // A voice heard after the wait ran out: the move has begun and stays as it is.
        let late = LessonRun()
        now = start
        late.clock = { now }
        late.voiceIsOn = true
        late.pose(lesson, beat: 1, geometry: geometry)
        late.holdMorph(at: nil)
        now = start.addingTimeInterval(MorphPacer.voiceWait + 1)
        late.voiceProgressed(fraction: 0.02, elapsed: 0.1)
        #expect(late.morph?.started == start.addingTimeInterval(MorphPacer.voiceWait))
        // The voice off: it starts at once.
        let silent = LessonRun()
        silent.clock = { start }
        silent.pose(lesson, beat: 1, geometry: geometry)
        silent.holdMorph(at: nil)
        #expect(silent.morph?.started == start)
    }

    @Test func theAnswerWaitsForTheLessonToWorkItOut() {
        let lesson = MascotLesson(
            beats: [
                .init(say: "The rule.", show: [.init(op: "highlight", step: 1)]),
                .init(say: "Put the numbers in.", show: [.init(op: "highlight", step: 2)]),
                .init(say: "Back to the rule.", show: [.init(op: "highlight", step: 1)]),
            ],
            summary: .init(say: "Start speed plus acceleration times time.")
        )
        let run = LessonRun()
        run.answerStep = 1
        // Not playing: the answer is shown, as in the solution without a lesson.
        #expect(!run.hidesAnswer)
        run.pose(lesson, beat: 0, geometry: geometry)
        #expect(run.hidesAnswer)
        // On the answer's line: hidden while its rows come in, shown once the last has landed.
        run.pose(lesson, beat: 1, geometry: geometry)
        run.holdMorph(at: 0.6)
        #expect(run.hidesAnswer)
        run.holdMorph(at: 1)
        #expect(!run.hidesAnswer)
        // Moving on from it keeps it shown, and so does the closing.
        run.pose(lesson, beat: 2, geometry: geometry)
        #expect(!run.hidesAnswer)
        run.pose(lesson, beat: 3, geometry: geometry)
        #expect(!run.hidesAnswer)
        // A solution with no lines has nothing to wait for.
        let none = LessonRun()
        none.pose(lesson, beat: 0, geometry: geometry)
        #expect(!none.hidesAnswer)
    }

    // MARK: Watch out

    @Test func aPitfallShowDecodesOntoItsStep() throws {
        let json = #"{"beats":[{"kind":"explain","say":"Heights come from f.","show":[{"op":"highlight","step":5},{"op":"pitfall","step":5,"mistake":"Putting the critical points into f′ instead of f","why":"f′ is zero there by construction."}]}],"summary":null}"#
        let lesson = try MascotLesson.decode(from: json).sanitized()
        let show = try #require(lesson.beats.first?.show.last)
        #expect(show.op == "pitfall" && show.isStepOnly)
        #expect(show.pitfall == LessonPitfall(step: 4, mistake: "Putting the critical points into f′ instead of f", why: "f′ is zero there by construction."))
    }

    @Test func aLessonKeepsOneCompletePitfall() {
        let pitfall = { (step: Int?, why: String?) in MascotLesson.Show(op: "pitfall", step: step, mistake: "A mistake", why: why) }
        let lesson = MascotLesson(beats: [
            .init(say: "One.", show: [pitfall(2, nil)]),
            .init(say: "Two.", show: [pitfall(nil, "Why.")]),
            .init(say: "Three.", show: [pitfall(3, "Why.")]),
            .init(say: "Four.", show: [pitfall(4, "Another why.")]),
        ]).sanitized()
        let kept = lesson.beats.flatMap(\.show).compactMap(\.pitfall)
        #expect(kept == [LessonPitfall(step: 2, mistake: "A mistake", why: "Why.")])
        // The streaming guards keep the same one.
        var stream = MascotLesson.Stream()
        let streamed = [lesson.beats, MascotLesson(beats: [.init(say: "Five.", show: [pitfall(1, "Why.")])]).beats].flatMap { $0 }
            .flatMap { stream.add($0) } + stream.finish()
        #expect(streamed.flatMap(\.show).compactMap(\.pitfall).count == 1)
    }

    @Test func thePitfallIsFoldedOnItsStepAndOpenOnlyWhileItsBeatIsSaid() {
        let run = LessonRun()
        let lesson = walk(pitfallOn: 2)
        run.pose(lesson, beat: 0, geometry: geometry)
        // Known from the start, on the second line, folded.
        #expect(run.pitfall?.step == 1 && !run.pitfallIsActive)
        run.pose(lesson, beat: 1, geometry: geometry)
        #expect(run.pitfallIsActive)
        // It marks nothing on the question.
        #expect(run.marks.isEmpty && run.droppedMarks == 0)
        run.pose(lesson, beat: 2, geometry: geometry)
        #expect(run.pitfall?.step == 1 && !run.pitfallIsActive)
        run.pose(lesson, beat: lesson.beats.count, geometry: geometry)
        #expect(!run.pitfallIsActive)
    }
}
