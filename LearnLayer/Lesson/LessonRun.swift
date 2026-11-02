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
    /// The words being said now, for the view's accessibility label.
    private(set) var saying = ""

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
    var zoom: Mark? { marks.first { $0.op == "zoom" } }
    /// Where the mascot stands: the first thing this beat talks about.
    var primary: CGRect? { marks.first?.rect }
    var primaryOnStatement: Bool { marks.first?.onStatement == true }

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
            let placed = resolve(beat.show, geometry: geometry, statement: statement)
            begin(beat: index, say: beat.say, marks: placed, steps: Self.steps(of: beat.show), calc: beat.calc, geometry: geometry)
            current = index
            prepareAhead()
            await say(beat.say, narrate: narrate, voiceIsOn: voiceIsOn)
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

    fileprivate func begin(beat index: Int, say text: String, marks placed: [Mark], steps: [Int] = [], calc: MascotLesson.Calc?, geometry: LessonGeometry?) {
        beat = index
        saying = text
        marks = placed
        // A beat that names no line stays on the line before it: the voice goes on about the same step.
        step = steps.first ?? step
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
        marks = []
        flight = nil
        check = nil
        closing = summary
        if let key = summary.key, let geometry {
            closingKeyRect = geometry.region(for: MascotLesson.Show(op: "underline", quote: key))
            if let rect = closingKeyRect { marks = [Mark(op: "underline", rect: rect, note: nil)] }
        }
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
                let drawn = show.op == "zoom" && show.box != nil && show.quote == nil && show.label == nil && show.option == nil
                    ? geometry.lineAround(rect) : (show.op == "zoom" ? geometry.figureContext(rect, namedAsLabel: show.label != nil) : rect)
                placed.append(Mark(op: show.op, rect: drawn, note: show.note?.trimmingCharacters(in: .whitespacesAndNewlines)))
            } else {
                droppedMarks += 1
            }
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
        step = nil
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
        calcLines = []
        history = []
        for index in 0..<min(target + 1, lesson.beats.count) {
            let beat = lesson.beats[index]
            begin(beat: index, say: beat.say, marks: resolve(beat.show, geometry: geometry, statement: statement), steps: Self.steps(of: beat.show), calc: beat.calc, geometry: geometry)
            if index == target, let asked = beat.check {
                marks = []
                check = PendingCheck(ask: asked.ask, options: asked.options)
            }
        }
        if target >= lesson.beats.count, let closing = lesson.summary { beginClosing(closing, geometry: geometry) }
    }
}
#endif
