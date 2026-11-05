//
//  LessonRun.swift
//  LearnLayer
//

import CoreGraphics
import Foundation
import Observation

/// A lesson being played: which beat is being said, what is drawn on the question for it, the
/// arithmetic card and the closing sentence. The view (`LessonLayer`) only reads this.
@Observable
final class LessonRun {
    /// One mark on the question, as shares of its picture.
    struct Mark: Identifiable, Equatable {
        let id = UUID()
        var op: String
        var rect: CGRect
        var note: String?
        /// Drawn on the group's statement picture, not on the question.
        var onStatement = false
        /// A part of a figure, not words: when it is not enlarged it is ringed, never underlined.
        var onFigure = false
        /// The words of the question it marks, when the lesson named them.
        var quote: String? = nil
        /// The quote's own runs (one per line), as shares of the picture: what a `tint` colours.
        var pieces: [CGRect] = []
        /// A point of the app's plotted graph (its own x and y), ringed by the graph itself: then `rect`
        /// means nothing and the question draws nothing for it.
        var graphPoint: CGPoint? = nil

        var onGraph: Bool { graphPoint != nil }
    }

    /// The point of the plotted graph this beat rings, in the graph's own x and y.
    var graphRing: CGPoint? { marks.first(where: \.onGraph)?.graphPoint }

    /// The marks drawn on the question or its statement (a ring on the graph is the graph's to draw).
    var pictureMarks: [Mark] { marks.filter { !$0.onGraph } }

    /// The quotes ringed or enlarged on this beat: each is shown once, so it is underlined nowhere else
    /// (the statement, a step's data) while it is.
    var evidenceQuotes: Set<String> {
        Set(marks.filter { $0.op == "zoom" || $0.op == "circle" }.compactMap { $0.quote.map(StatementQuotes.key) }.filter { !$0.isEmpty })
    }

    /// The quotes marked on the question on this beat (coloured, ringed, enlarged...), as keys, in order:
    /// a step's card lists only these, in these words.
    var questionQuotes: [String] {
        var seen: Set<String> = []
        return pictureMarks.compactMap { $0.quote.map(StatementQuotes.key) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// A datum from the question that flies into the calculation.
    struct Flight: Identifiable, Equatable {
        let id = UUID()
        var text: String
        var from: CGRect
    }

    struct PendingCheck: Equatable {
        var ask: String
        var options: [String]
    }

    private(set) var beat = -1
    private(set) var marks: [Mark] = []
    private(set) var calcLines: [String] = []
    private(set) var flight: Flight?
    private(set) var check: PendingCheck?
    private(set) var closing: MascotLesson.Summary?
    /// Where the closing sentence's key words are written in the question, when they are.
    private(set) var closingKeyRect: CGRect?
    private(set) var isPlaying = false
    /// The line of the written solution the beat is about (from 0), lit on the stage; nil for none.
    private(set) var step: Int?
    /// What the beat being said asks of the 3D figure beside the solution; nil sends it back to its place.
    private(set) var figure3D: LessonFigure3D?
    /// What the 3D figure shows for a beat on a step of the solution (from 0), worked out by the app
    /// from the steps; nil leaves it to the beat's own shows.
    @ObservationIgnored var figureForBeat: ((MascotLesson.Beat, Int?) -> LessonFigureBeat?)?
    /// The figure a beat ends on, shown once the voice is this far into it (or its reading time is).
    @ObservationIgnored private var figureLater: (beat: Int, figure: LessonFigure3D)?
    static let figureJoinFraction = 0.4
    /// The words being said now, for the view's accessibility label.
    private(set) var saying = ""
    /// The lesson's «Watch out» tag, once its beat has arrived: folded on its step until its beat is said.
    private(set) var pitfall: LessonPitfall?
    /// The tag is open now: its beat is being said.
    private(set) var pitfallIsActive = false

    /// The written solution's formula moving from the line the lesson was on to the one it moves to.
    struct Morph: Equatable {
        let id = UUID()
        /// Lines of the written solution, from 0.
        var from: Int
        var to: Int
        /// The beat that moved the lesson to the new line.
        var beat: Int
        var started: Date
        /// One row's seconds.
        var duration: Double
        /// When each row plays, from `started`: kept in step with the beat's voice.
        var pacing: EquationMorph.Pacing? = nil
        /// Snapshots only (`-lessonSnapFrames`): the share of the animation drawn, held still.
        var frozen: Double? = nil

        var total: Double { pacing?.total ?? duration }

        func progress(at date: Date) -> Double {
            if let frozen { return min(max(frozen, 0), 1) }
            guard total > 0 else { return 1 }
            return min(max(date.timeIntervalSince(started) / total, 0), 1)
        }
    }
    private(set) var morph: Morph?

    /// How long a formula takes to become the next line: part of the beat that moves to it, so it
    /// has settled well before the voice moves on.
    static func morphSeconds(_ text: String) -> Double { min(2.4, max(0.9, readingSeconds(text) * 0.4)) }

    /// Rows of a block worked out from line `from` to line `to` (1 for a single line). Set by the
    /// session, which has the lines; the rows are paced across the beat's voice.
    @ObservationIgnored var morphStages: (_ from: Int, _ to: Int) -> Int = { _, _ in 1 }
    /// Seconds the voice of a line will take, when known before it is said (a clip already
    /// measured); nil falls back to the speaking rate.
    @ObservationIgnored var voiceSeconds: (String) -> Double? = { _ in nil }
    @ObservationIgnored var clock: () -> Date = Date.init
    @ObservationIgnored private var pacer: MorphPacer?
    /// The voice is on: a move waits for it to be heard (at most `MorphPacer.voiceWait`).
    @ObservationIgnored var voiceIsOn = false
    /// The move made by the beat being said has not heard its voice yet, and was asked for then.
    @ObservationIgnored private var awaitingVoice: Date?

    /// The written solution's line the final answer is worked out on (its last); nil for none.
    @ObservationIgnored var answerStep: Int?
    /// The lesson has been on the answer's line and moved on from it.
    private(set) var answerReached = false
    /// While a lesson plays, the answer card waits for the lesson to work the answer out: until
    /// its line has come in (its move landed), or the closing.
    var hidesAnswer: Bool {
        guard isPlaying, closing == nil, !answerReached, let answerStep else { return false }
        guard step == answerStep else { return true }
        guard let morph, morph.to == answerStep else { return false }
        return morph.progress(at: clock()) < 1
    }

    /// The narrator's progress through the beat being said: `fraction` of its text spoken,
    /// `elapsed` seconds since the voice began (from the audio clock or the Mac voice's word
    /// callbacks). Rows not yet begun move to when the voice reaches them.
    func voiceProgressed(fraction: Double, elapsed: Double) {
        // The figure's join lands as the voice gets to it.
        if let pending = figureLater, pending.beat == beat, fraction >= Self.figureJoinFraction {
            figure3D = pending.figure
            figureLater = nil
        }
        guard var pacer, var morph, morph.frozen == nil else { return }
        // The move waited for the voice: it starts as the voice is first heard, unless its wait ran out.
        if let asked = awaitingVoice {
            awaitingVoice = nil
            if clock() < morph.started { morph.started = max(asked, clock().addingTimeInterval(-max(0, elapsed))) }
        }
        let now = clock().timeIntervalSince(morph.started)
        pacer.heard(fraction: fraction, elapsed: elapsed, at: now)
        let pacing = pacer.pacing(now: now)
        self.pacer = pacer
        if pacing != morph.pacing || morph != self.morph { morph.pacing = pacing; self.morph = morph }
    }

    /// How many marks could not be placed (their words were not on the question).
    private(set) var droppedMarks = 0
    /// The beat each mark was shown on, for the debug report and the tests.
    private(set) var history: [(beat: Int, ops: [String])] = []

    /// Set by `stop()`: the lesson ends at the next step, as a cancelled task would.
    @ObservationIgnored private var stopped = false
    /// Scales every wait; tests make it tiny.
    @ObservationIgnored var pace = 1.0
    private var cancelled: Bool { Task.isCancelled || stopped }

    @ObservationIgnored private var checkWaiter: CheckedContinuation<Int?, Never>?
    /// The lesson being played, woken by `stop()` when the run waits for its next beat.
    @ObservationIgnored private var feed: LessonFeed?

    /// The mark that enlarges something now, if any.
    var zoom: Mark? { pictureMarks.first { $0.op == "zoom" } }
    /// Where the mascot stands: the first thing this beat talks about on the question or its statement.
    var primary: CGRect? { pictureMarks.first?.rect }
    var primaryOnStatement: Bool { pictureMarks.first?.onStatement == true }

    /// Seconds a line stays up when the voice is off (or fails to start): the time to read it.
    static func readingSeconds(_ text: String) -> Double { max(1.6, 0.9 + Double(text.count) * 0.055) }

    /// Plays the lesson from its first beat to its last, and returns when it is over or the task is
    /// cancelled. `narrate` speaks one line and returns when it has been said; `prepare` asks for
    /// the next line's voice ahead of time.
    @MainActor
    func play(
        _ lesson: MascotLesson, geometry: LessonGeometry?, statement: LessonGeometry? = nil, voiceIsOn: Bool,
        narrate: @escaping @MainActor (String) async -> Void, prepare: @escaping @MainActor (String) -> Void
    ) async {
        await play(LessonFeed(lesson), geometry: geometry, statement: statement, voiceIsOn: voiceIsOn, narrate: narrate, prepare: prepare)
    }

    /// The same, for a lesson still arriving: each beat is played as soon as it is in the feed, and
    /// the run waits for the next one when it is not there yet.
    @MainActor
    func play(
        _ feed: LessonFeed, geometry: LessonGeometry?, statement: LessonGeometry? = nil, voiceIsOn: Bool,
        narrate: @escaping @MainActor (String) async -> Void, prepare: @escaping @MainActor (String) -> Void
    ) async {
        isPlaying = true
        self.voiceIsOn = voiceIsOn
        self.feed = feed
        // The beat being said, and the last one whose voice was asked for (`feed.beats.count` = the closing).
        var current = 0, prepared = 0
        func prepareAhead() {
            let next = current + 1
            guard next > prepared else { return }
            if next < feed.beats.count {
                prepared = next
                prepare(feed.beats[next].say)
            } else if feed.isFinished, let closing = feed.summary {
                prepared = next
                prepare(closing.say)
            }
        }
        // A beat that arrives while the one before it is being said gets its voice ready at once.
        let watch = feed.observe { prepareAhead() }
        defer {
            feed.stopObserving(watch)
            self.feed = nil
            finish()
        }
        var index = 0
        while let beat = await nextBeat(index, of: feed) {
            let planned = figureForBeat?(beat, Self.steps(of: beat.show).first ?? step)
                ?? LessonFigure3D(shows: beat.show).map { LessonFigureBeat(start: $0) }
            figure3D = planned?.start
            figureLater = planned?.end.map { (index, $0) }
            if let later = figureLater {
                // Without a voice to follow (or one that never reports), the join comes at its share of the reading time.
                let wait = (voiceSeconds(beat.say) ?? MorphPacer.speakingSeconds(beat.say)) * Self.figureJoinFraction * pace
                    + (voiceIsOn ? 0.8 * pace : 0)
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .seconds(wait))
                    guard let self, let pending = self.figureLater, pending.beat == later.beat else { return }
                    self.figure3D = pending.figure
                    self.figureLater = nil
                }
            }
            let placed = resolve(beat.show.filter { !$0.isOnFigure3D }, geometry: geometry, statement: statement)
            learnPitfall(from: feed.beats)
            begin(beat: index, say: beat.say, marks: placed, steps: Self.steps(of: beat.show), calc: beat.calc, geometry: geometry, pitfall: Self.pitfall(of: beat.show))
            if let morph, morph.beat == index {
                // Once it has played, the line is drawn as it is (nothing ticks for a finished morph).
                // The voice can move its rows later, so the end is looked up again after each wait.
                let id = morph.id
                Task { @MainActor [weak self] in
                    while let self, let morph = self.morph, morph.id == id {
                        let left = morph.started.timeIntervalSince(self.clock()) + morph.total
                        if left <= 0 { self.morph = nil; break }
                        try? await Task.sleep(for: .seconds(left + 0.1))
                    }
                }
            }
            current = index
            prepareAhead()
            await say(beat.say, narrate: narrate, voiceIsOn: voiceIsOn)
            if cancelled { return }
            // A block's last row may still be coming in as the voice ends: the beat waits for it.
            await settleMorph(of: index)
            if cancelled { return }
            if let asked = beat.check {
                await ask(asked, voiceIsOn: voiceIsOn, narrate: narrate)
                if cancelled { return }
            }
            // A beat is never over the instant its words are: the picture needs a moment to be read.
            try? await Task.sleep(for: .seconds(0.6 * pace))
            index += 1
        }
        if let closing = feed.summary, !cancelled {
            beginClosing(closing, geometry: geometry)
            await say(closing.say, narrate: narrate, voiceIsOn: voiceIsOn)
            if !cancelled { try? await Task.sleep(for: .seconds(1.6 * pace)) }
        }
    }

    /// Beat `index` once it has arrived; nil when the lesson ended before it or the run was stopped.
    @MainActor
    private func nextBeat(_ index: Int, of feed: LessonFeed) async -> MascotLesson.Beat? {
        while !cancelled {
            if index < feed.beats.count { return feed.beats[index] }
            if feed.isFinished { return nil }
            await feed.changed()
        }
        return nil
    }

    /// Returns once beat `index`'s formula move has played, waiting at most `MorphPacer.maximumOverrun`.
    @MainActor
    private func settleMorph(of index: Int) async {
        guard !cancelled, let morph, morph.beat == index, morph.frozen == nil else { return }
        let left = morph.started.timeIntervalSince(clock()) + morph.total
        if left > 0 { try? await Task.sleep(for: .seconds(min(left, MorphPacer.maximumOverrun * pace))) }
    }

    @MainActor
    private func say(_ text: String, narrate: @MainActor (String) async -> Void, voiceIsOn: Bool) async {
        let started = Date()
        await narrate(text)
        guard !cancelled else { return }
        // A voice that is off, or that stopped early, must not make the picture flash by: the
        // line stays up for the time it takes to say and read it.
        let reading = Self.readingSeconds(text) * pace
        let elapsed = Date().timeIntervalSince(started)
        let target = voiceIsOn && elapsed >= reading * 0.5 ? 0.3 * pace : reading
        if target > elapsed { try? await Task.sleep(for: .seconds(target - elapsed)) }
    }

    fileprivate func begin(beat index: Int, say text: String, marks placed: [Mark], steps: [Int] = [], calc: MascotLesson.Calc?, geometry: LessonGeometry?, pitfall: LessonPitfall? = nil) {
        beat = index
        saying = text
        marks = placed
        // A beat that names no line stays on the line before it: the voice goes on about the same step.
        let previous = step
        step = steps.first ?? step
        if let previous, previous == answerStep, step != previous { answerReached = true }
        if let previous, let step, step != previous {
            var pacer = MorphPacer(
                stages: morphStages(previous, step), stageLength: Self.morphSeconds(text) * pace,
                voice: (voiceSeconds(text) ?? MorphPacer.speakingSeconds(text)) * pace
            )
            let pacing = pacer.pacing(now: 0)
            self.pacer = pacer
            // With the voice on, the first row waits until the voice is heard (or its wait runs out).
            let asked = clock()
            awaitingVoice = voiceIsOn ? asked : nil
            morph = Morph(
                from: previous, to: step, beat: index, started: asked.addingTimeInterval(voiceIsOn ? MorphPacer.voiceWait * pace : 0),
                duration: pacer.stageLength, pacing: pacing
            )
        } else {
            pacer = nil
            awaitingVoice = nil
        }
        pitfallIsActive = pitfall != nil && pitfall == self.pitfall
        closing = nil
        closingKeyRect = nil
        check = nil
        history.append((index, placed.map(\.op)))
        if let calc {
            calcLines.append(calc.line)
            if let fly = calc.fly,
               let rect = geometry?.region(for: MascotLesson.Show(op: "point", quote: fly)) {
                flight = Flight(text: fly, from: rect)
            } else {
                flight = nil
            }
        } else {
            flight = nil
        }
    }

    fileprivate func beginClosing(_ summary: MascotLesson.Summary, geometry: LessonGeometry?) {
        beat = Int.max
        saying = summary.say
        step = nil
        morph = nil
        pitfallIsActive = false
        marks = []
        flight = nil
        check = nil
        closing = summary
        if let key = summary.key, let geometry {
            closingKeyRect = geometry.region(for: MascotLesson.Show(op: "underline", quote: key))
            if let rect = closingKeyRect { marks = [Mark(op: "underline", rect: rect, note: nil, quote: key, pieces: geometry.quotePieces(key))] }
        }
    }

    /// The «Watch out» tag a beat opens, if it has one.
    static func pitfall(of shows: [MascotLesson.Show]) -> LessonPitfall? {
        shows.lazy.compactMap(\.pitfall).first
    }

    /// The lesson's tag, from the beats arrived so far: the first one (the guards keep one at most).
    fileprivate func learnPitfall(from beats: [MascotLesson.Beat]) {
        guard pitfall == nil else { return }
        pitfall = beats.lazy.compactMap { Self.pitfall(of: $0.show) }.first
    }

    /// The lines of the written solution a beat points at, from 0.
    static func steps(of shows: [MascotLesson.Show]) -> [Int] {
        shows.compactMap { show in show.step.flatMap { $0 > 0 ? $0 - 1 : nil } }
    }

    fileprivate func resolve(_ shows: [MascotLesson.Show], geometry: LessonGeometry?, statement: LessonGeometry? = nil) -> [Mark] {
        guard let geometry else {
            droppedMarks += shows.count
            return []
        }
        var placed: [Mark] = []
        for show in shows {
            if show.isStepOnly { continue }
            if show.isOnGraph, let point = show.point {
                // A point of the plotted graph: ringed there by the graph, whatever the verb (nothing is struck out on it).
                if show.op == "crossOut" {
                    droppedMarks += 1
                } else {
                    placed.append(Mark(
                        op: "circle", rect: .zero, note: show.note?.trimmingCharacters(in: .whitespacesAndNewlines),
                        graphPoint: CGPoint(x: point.x, y: point.y)
                    ))
                }
                continue
            }
            if show.isOnStatement {
                // A box on the statement's figure: snapped to its ink, ringed or underlined (never enlarged, no note chip: it would land on the part's own drawing).
                if let statement, show.op != "zoom", show.op != "crossOut",
                   let rect = statement.region(for: MascotLesson.Show(op: show.op, box: show.box)) {
                    placed.append(Mark(op: show.op == "arrow" ? "circle" : show.op, rect: rect, note: nil, onStatement: true))
                } else {
                    droppedMarks += 1
                }
                continue
            }
            if let rect = geometry.region(for: show) {
                // An enlarged formula is shown whole: the box the model drew only says which part of it.
                let boxOnly = show.box != nil && show.quote == nil && show.label == nil && show.option == nil
                let drawn = show.op == "zoom" && boxOnly
                    ? geometry.lineAround(rect) : (show.op == "zoom" ? geometry.figureContext(rect, namedAsLabel: show.label != nil) : rect)
                // Widened to its figure's neighbourhood, or a box that `lineAround` keeps as it is (it lies on a figure).
                let onFigure = show.op == "zoom" && (show.label != nil || (boxOnly ? drawn == rect && geometry.ink != nil : drawn != rect))
                let quote = show.quote?.trimmingCharacters(in: .whitespacesAndNewlines)
                // The words' own runs, when the mark was found by them (not by an option or a figure's label).
                let byWords = show.option == nil && show.label == nil && quote?.isEmpty == false
                placed.append(Mark(
                    op: show.op, rect: drawn, note: show.note?.trimmingCharacters(in: .whitespacesAndNewlines), onFigure: onFigure,
                    quote: quote?.isEmpty == false ? quote : nil,
                    pieces: byWords ? geometry.quotePieces(quote ?? "") : []
                ))
            } else {
                droppedMarks += 1
            }
        }
        // A quote ringed or enlarged on this beat is not underlined or highlighted on it as well.
        let evidence = Set(placed.filter { $0.op == "zoom" || $0.op == "circle" }.compactMap { $0.quote.map(StatementQuotes.key) })
        placed.removeAll { mark in
            (mark.op == "underline" || mark.op == "highlight") && mark.quote.map { StatementQuotes.isEvidence($0, evidence) } == true
        }
        // One thing is enlarged at a time.
        if let first = placed.firstIndex(where: { $0.op == "zoom" }) {
            placed = placed.enumerated().filter { $0.element.op != "zoom" || $0.offset == first }.map(\.element)
        }
        return placed
    }

    // MARK: The check halfway

    @MainActor
    private func ask(_ asked: MascotLesson.Check, voiceIsOn: Bool, narrate: @MainActor (String) async -> Void) async {
        marks = []
        flight = nil
        await narrate(asked.ask)
        guard !cancelled else { return }
        check = PendingCheck(ask: asked.ask, options: asked.options)
        // The student taps; if they do not, the lesson goes on after a while.
        let timeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(20 * pace))
            self?.answerCheck(nil)
        }
        let tapped: Int? = await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Int?, Never>) in
                checkWaiter = continuation
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.answerCheck(nil) }
        }
        timeout.cancel()
        check = nil
        guard !cancelled, let tapped else { return }
        await say(tapped == asked.correct ? asked.right : asked.wrong, narrate: narrate, voiceIsOn: voiceIsOn)
    }

    /// The student stopped the mascot (a tap on it, Esc, a new action).
    @MainActor
    func stop() {
        stopped = true
        answerCheck(nil)
        feed?.wake()
    }

    /// The student tapped answer `index` (or nothing came: nil). Said only once.
    @MainActor
    func answerCheck(_ index: Int?) {
        guard let waiter = checkWaiter else { return }
        checkWaiter = nil
        waiter.resume(returning: index)
    }

    @MainActor
    private func finish() {
        answerCheck(nil)
        isPlaying = false
        figure3D = nil
        figureLater = nil
        answerReached = false
        awaitingVoice = nil
        step = nil
        morph = nil
        pitfall = nil
        pitfallIsActive = false
        marks = []
        flight = nil
        check = nil
        closing = nil
        closingKeyRect = nil
        calcLines = []
        saying = ""
        beat = -1
    }
}

/// A lesson as it arrives: its beats in order, then its closing sentence. Every reader (the run
/// playing it, a second tap joining the same call) reads it by index, so none misses a beat.
final class LessonFeed {
    private(set) var beats: [MascotLesson.Beat] = []
    private(set) var summary: MascotLesson.Summary?
    private(set) var isFinished = false
    /// The whole lesson, once the reply was read to its end; nil while it arrives or when it broke off.
    private(set) var lesson: MascotLesson?
    private(set) var failure: Error?

    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var observers: [UUID: () -> Void] = [:]

    init() {}

    /// A lesson that is already whole (the cache, a recorded one).
    init(_ lesson: MascotLesson) { finish(lesson) }

    func append(_ beat: MascotLesson.Beat) {
        guard !isFinished else { return }
        beats.append(beat)
        notify()
    }

    /// The reply is in. `lesson.beats` starts with the beats already here.
    func finish(_ lesson: MascotLesson) {
        guard !isFinished else { return }
        beats = lesson.beats
        summary = lesson.summary
        self.lesson = lesson
        isFinished = true
        notify()
    }

    /// The reply broke off: what arrived is played, without a closing.
    func end(failure: Error) {
        guard !isFinished else { return }
        self.failure = failure
        isFinished = true
        notify()
    }

    /// The whole lesson, waited for; throws when it could not be made.
    func whole() async throws -> MascotLesson {
        while !isFinished { await changed() }
        if let lesson { return lesson }
        throw failure ?? MascotLesson.LessonFailure.unreadable
    }

    /// Returns at the next change (a beat, the end), at `wake()`, or when the task is cancelled.
    func changed() async {
        guard !isFinished else { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                waiters.append(continuation)
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.wake() }
        }
    }

    func wake() {
        let woken = waiters
        waiters = []
        woken.forEach { $0.resume() }
    }

    func observe(_ action: @escaping () -> Void) -> UUID {
        let id = UUID()
        observers[id] = action
        return id
    }

    func stopObserving(_ id: UUID) { observers[id] = nil }

    private func notify() {
        wake()
        observers.values.forEach { $0() }
    }
}

#if DEBUG
extension LessonRun {
    /// Freezes the run at one beat (`lesson.beats.count` = the closing sentence), with the
    /// arithmetic lines of the beats before it, for the offscreen snapshots (`-lessonSnap`).
    @MainActor
    func pose(_ lesson: MascotLesson, beat target: Int, geometry: LessonGeometry, statement: LessonGeometry? = nil) {
        isPlaying = true
        answerReached = false
        calcLines = []
        history = []
        step = nil
        morph = nil
        learnPitfall(from: lesson.beats)
        for index in 0..<min(target + 1, lesson.beats.count) {
            let beat = lesson.beats[index]
            begin(beat: index, say: beat.say, marks: resolve(beat.show, geometry: geometry, statement: statement), steps: Self.steps(of: beat.show), calc: beat.calc, geometry: geometry, pitfall: Self.pitfall(of: beat.show))
            if index == target, let asked = beat.check {
                marks = []
                check = PendingCheck(ask: asked.ask, options: asked.options)
            }
        }
        if target >= lesson.beats.count, let closing = lesson.summary { beginClosing(closing, geometry: geometry) }
        // A still picture shows the formula where the beat leaves it, unless a frame is asked for.
        if var held = morph, held.beat == target { held.frozen = 1; morph = held } else { morph = nil }
    }

    /// The posed beat's formula held at `progress` (0...1) of its move, for a frame of `-lessonSnapFrames`;
    /// nil lets it play.
    @MainActor
    func holdMorph(at progress: Double?) {
        morph?.frozen = progress
    }
}
#endif

/// Paces the rows of a block across the voice of the beat that works it out: the first row
/// starts with the beat, the last has come in as the voice reaches `spread` of the line (where
/// it usually says the result), and the rows between are spread evenly. What sets the voice's length, first to last:
/// the narrator's progress through the actual audio (`heard`), a length known before it plays
/// (`voice` from `LessonRun.voiceSeconds`), or the speaking rate (`speakingSeconds`).
nonisolated struct MorphPacer: Sendable {
    /// pt-PT read aloud, in characters a second (the Mac's and Joana's voices both say about 14–15).
    static let charactersPerSecond = 14.5
    /// The rows are spread over this share of the voice: the last has settled before it ends.
    static let spread = 0.8
    /// A row's move never takes less than this, however quick the voice.
    static let shortestRow = 0.6
    /// The voice's length is believed within these bounds.
    static let voiceRange = 0.8...40.0
    /// The beat waits this long at most for its last row after the voice ends.
    static let maximumOverrun = 3.0
    /// A move waits this long at most for its voice to be heard before it starts without it.
    static let voiceWait = 2.0

    var stages: Int
    /// One row's move, in seconds.
    var stageLength: Double
    /// Seconds the voice takes, best known so far.
    var voice: Double
    /// When the voice began, in seconds from the start of the morph (0 until it is heard).
    var voiceStart = 0.0
    /// The rows' timing last given: rows it had begun by now keep their start and length.
    private var planned: [(start: Double, length: Double)] = []

    init(stages: Int, stageLength: Double, voice: Double) {
        self.stages = max(1, stages)
        self.stageLength = stageLength
        self.voice = min(max(voice, Self.voiceRange.lowerBound), Self.voiceRange.upperBound)
    }

    /// Seconds to say `text` at the pt-PT speaking rate.
    static func speakingSeconds(_ text: String) -> Double {
        let spoken = text.filter { !$0.isWhitespace || $0 == " " }.count
        return min(max(Double(spoken) / charactersPerSecond, voiceRange.lowerBound), voiceRange.upperBound)
    }

    /// The narrator has said `fraction` of the line `elapsed` seconds after it began, `now`
    /// seconds into the morph. Early on the share is too small to tell the length by.
    mutating func heard(fraction: Double, elapsed: Double, at now: Double) {
        guard fraction.isFinite, elapsed.isFinite, elapsed >= 0 else { return }
        voiceStart = max(0, now - elapsed)
        if fraction >= 0.08 {
            voice = min(max(elapsed / min(fraction, 1), Self.voiceRange.lowerBound), Self.voiceRange.upperBound)
        }
    }

    /// The rows' timing as known `now` seconds into the morph: rows already begun stay where they
    /// are, the others start when the voice reaches them, never before `now` and never before the
    /// row above has played.
    mutating func pacing(now: Double) -> EquationMorph.Pacing {
        let first = stages > 1 ? min(stageLength, max(Self.shortestRow, voice * Self.spread / Double(stages))) : stageLength
        let fixed = planned.prefix { $0.start <= now }
        var starts: [Double] = [], lengths: [Double] = []
        for row in 0..<stages {
            if row < fixed.count { starts.append(fixed[row].start); lengths.append(fixed[row].length); continue }
            let length = row == 0 ? first : first * EquationMorph.stageShare
            let lastStart = voice * Self.spread - first * EquationMorph.stageShare
            let reached = row == 0 ? 0 : voiceStart + lastStart * Double(row) / Double(stages - 1)
            let afterAbove = row == 0 ? 0 : starts[row - 1] + lengths[row - 1]
            starts.append(max(reached, afterAbove, row == 0 ? 0 : now))
            lengths.append(length)
        }
        planned = zip(starts, lengths).map { (start: $0.0, length: $0.1) }
        return EquationMorph.Pacing(starts: starts, lengths: lengths)
    }
}

/// A lesson beat's request to the 3D figure: it rises to the middle while the beat is said, turned
/// to `yaw`, with `highlight` standing out and the first `assemble` parts shown.
struct LessonFigure3D: Equatable {
    var highlight: String?
    var assemble: Int?
    var yaw: Double?
    /// The highlighted resistors joined so far ("" none, nil all): the join itself waits for the voice.
    var join: String?

    /// From the beat's shows on the figure; nil when it has none (the figure stays in its place).
    init?(shows: [MascotLesson.Show]) {
        let onFigure = shows.filter(\.isOnFigure3D)
        guard !onFigure.isEmpty else { return nil }
        highlight = onFigure.lazy.compactMap { $0.label?.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        assemble = onFigure.lazy.compactMap(\.assemble).first { $0 > 0 }
        yaw = onFigure.lazy.compactMap(\.yaw).first { $0.isFinite }
    }

    init(highlight: String? = nil, assemble: Int? = nil, yaw: Double? = nil, join: String? = nil) {
        self.highlight = highlight
        self.assemble = assemble
        self.yaw = yaw
        self.join = join
    }
}

/// A beat's figure: shown as the beat starts, then (when it joins parts) what it ends on.
struct LessonFigureBeat: Equatable {
    var start: LessonFigure3D
    var end: LessonFigure3D?
}
