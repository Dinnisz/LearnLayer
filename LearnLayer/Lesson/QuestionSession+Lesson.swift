//
//  QuestionSession+Lesson.swift
//  LearnLayer
//

import AppKit
import Foundation

/// The question the lesson is drawn on: its picture and where things are on it.
struct LessonSource {
    var geometry: LessonGeometry
    var ink: NSImage
    /// The group's statement drawn above the part (its circuit or graph), where a box can point.
    var statementInk: NSImage?
    var statementGeometry: LessonGeometry?

    init(geometry: LessonGeometry, ink: NSImage, statementInk: NSImage? = nil) {
        self.geometry = geometry
        self.ink = ink
        self.statementInk = statementInk
        if let statementInk {
            statementGeometry = LessonGeometry(size: statementInk.size, text: "", quoteRects: { _ in [] })
            statementGeometry?.ink = QuestionInkMap(statementInk)
        }
    }

    /// The question as the stage shows it now: typeset by the app, lifted from a PDF page, or a crop.
    @MainActor
    init(active: ActiveQuestion, fallbackText: String) {
        ink = active.ink
        let size = active.ink.size
        let mask = QuestionInkMap(active.ink)
        if let rendered = active.rendered {
            geometry = .make(rendered: rendered)
        } else if let block = active.block {
            geometry = .make(equation: block, size: size)
        } else {
            geometry = LessonGeometry(size: size, text: fallbackText, quoteRects: { _ in [] })
        }
        geometry.ink = mask
        if let statement = active.statement?.image {
            statementInk = statement
            statementGeometry = LessonGeometry(size: statement.size, text: "", quoteRects: { _ in [] })
            statementGeometry?.ink = QuestionInkMap(statement)
        }
    }
}

extension QuestionSession {
    /// The line of the written solution the lesson is on now (from 0), lit in the solution.
    var lessonStep: Int? { lessonRun?.step }

    /// A lesson is playing, or being fetched.
    var isLessonActive: Bool { lessonLoading || lessonRun?.isPlaying == true }

    /// The written solution is there to teach from (the one already on screen, never solved again).
    var hasSolutionToTeachFrom: Bool { !solutionWording.isEmpty }

    /// Whether the mascot can teach this question on its picture: only once the solution exists,
    /// because the lesson is built from it and costs no solving call of its own.
    var canTeachWithLesson: Bool { hasSolutionToTeachFrom && lessonSource?() != nil }

    /// What the lesson is told about the question and what the student already read.
    func lessonRequest(source: LessonSource, doubt: String?) -> LessonRequest {
        let geometry = source.geometry
        let text = geometry.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? question.groupText : geometry.text
        var seen = Set<String>()
        let counts = Dictionary(geometry.figureLabels.map { ($0.text, 1) }, uniquingKeysWith: +)
        let labels = geometry.figureLabels.map(\.text).filter { seen.insert($0).inserted }.prefix(40)
            .map { counts[$0, default: 1] > 1 ? "\($0) (printed \(counts[$0, default: 1]) times: use a box)" : $0 }
        let work = solution == nil ? nil : VoiceTutorWorkContext.workContext(session: self)
        return LessonRequest(
            doubt: doubt, questionText: text, optionLines: geometry.optionLines, optionLetters: geometry.optionLetters,
            subject: routeSubject, work: work, solutionTexts: solutionWording, figureLabels: labels,
            picture: MascotLessonProvider.picture(of: source.ink),
            statementPicture: source.statementInk.flatMap { MascotLessonProvider.picture(of: $0, grid: true) }, language: .current, needsStrongModel: route == .strong,
            // The answer is written on screen: the lesson may reach it, so nothing is held back.
            correctOption: nil,
            figure3D: figure3DSpec?.lessonDescription
        )
    }

    /// "(B) 2,4" -> "B"; nil when the answer is not a lettered option.
    static func optionLetter(in answer: String?) -> String? {
        guard let answer, let match = answer.range(of: #"^\s*\(?([A-Ea-e])\)"#, options: .regularExpression) else { return nil }
        return answer[match].filter(\.isLetter).uppercased()
    }

    /// The words of the written solution, to keep the mascot from saying them again.
    var solutionWording: [String] {
        guard let part else { return [] }
        var texts: [String] = []
        for card in part.cards ?? [] { texts += [card.title, card.note ?? "", card.say ?? ""] }
        texts += part.steps
        texts.append(part.answer.text)
        return texts.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// One lesson, bought once: the same request is served from memory, and a request already on
    /// its way is joined instead of asked again.
    func lesson(for request: LessonRequest) async throws -> MascotLesson {
        try await lessonFeed(for: request).whole()
    }

    /// The same, as it arrives: beats are in the feed as soon as the model has written them. The call
    /// runs to its end even when the student stops the lesson, so what was paid for is kept.
    func lessonFeed(for request: LessonRequest) -> LessonFeed {
        let key = request.key
        if let saved = lessonCache[key] { return LessonFeed(saved) }
        if let flying = lessonFlights[key] { return flying }
        let feed = LessonFeed()
        lessonFlights[key] = feed
        Task { [weak self] in
            do {
                try await MascotLessonProvider.stream(request, into: feed)
            } catch {
                feed.end(failure: error)
            }
            // A lesson that broke off is not kept: the next tap asks again.
            if let lesson = feed.lesson { self?.lessonCache[key] = lesson }
            self?.lessonFlights[key] = nil
        }
        return feed
    }

    /// Teaches: fetches the lesson (listen first: the student's doubt, or none for «Explica-me») and
    /// plays it on the question with the voice. Returns false when it could not teach, so the caller
    /// can fall back; true when it taught or was stopped.
    func teach(doubt: String?, voice: VoiceTutorSession?) async -> Bool {
        guard hasSolutionToTeachFrom, let source = lessonSource?() else {
            lessonLoading = false
            return false
        }
        lessonLoading = true
        // A circuit or a solid is taught on its 3D figure too when it is already on its way: waited
        // for 2 s at most, never asked for here (the lesson is still useful without it).
        if FigureTopic.wants3D(question.figureTopicText), mode == .solution {
            for _ in 0..<10 where illustrationState == .loading && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(200)) }
        }
        let request = lessonRequest(source: source, doubt: doubt)
        // The lesson starts with its first beat; the rest is still being written while it is said.
        let feed = lessonFeed(for: request)
        while feed.beats.isEmpty, !feed.isFinished, !Task.isCancelled { await feed.changed() }
        guard !Task.isCancelled else {
            lessonLoading = false
            return true
        }
        guard !feed.beats.isEmpty else {
            #if DEBUG
            LessonDebugLog.write("FAILED \(feed.failure.map { "\($0)" } ?? "no beats")")
            #endif
            lessonLoading = false
            return false
        }
        lessonLoading = false
        let run = LessonRun()
        lessonRun = run
        lessonVoice = voice
        let lines = (part?.cards ?? []).map(\.latex)
        run.morphStages = { from, to in
            lines.indices.contains(from) && lines.indices.contains(to) ? EquationMorph.stages(from: lines[from], to: lines[to]) : 1
        }
        run.answerStep = lines.isEmpty ? nil : lines.count - 1
        // The 3D figure follows the solution's steps: a beat on a step that reduces the circuit (or works
        // with a part of the solid) raises it with that done; a beat naming the figure's parts by id
        // (without saying "figure3d") shows them too.
        let plan = figureStepPlan
        let partIDs: Set<String> = {
            guard let spec = figure3DSpec else { return [] }
            switch spec.shape {
            case .circuit(let circuit): return Set(circuit.components.map(\.id))
            case .generic(let solid): return Set(GenericSolidBuilder.build(solid)?.order ?? [])
            case .space(let figure): return Set(Space3DScene(figure)?.parts ?? [])
            default: return []
            }
        }()
        // The figure rises only where it adds something: a step whose figure differs from the step before,
        // or a part not shown yet. Each part rises once; every other beat teaches on the question and the steps.
        let picker = LessonFigurePicker(plan: plan, partIDs: partIDs)
        run.figureForBeat = { beat, step in picker.figure(for: beat, step: step) }
        await run.play(
            feed, geometry: source.geometry, statement: source.statementGeometry, voiceIsOn: !(voice?.muted ?? true),
            narrate: { [weak run] text in await voice?.narrate(text) { run?.voiceProgressed(fraction: $0, elapsed: $1) } }, prepare: { voice?.prepareNarration($0) }
        )
        #if DEBUG
        LessonDebugLog.write("LESSON doubt=\(doubt ?? "-") options=\(source.geometry.optionLetters) labels=\(source.geometry.figureLabels.map(\.text)) text=\(source.geometry.text.debugDescription) model=\(request.modelID)\n"
            + String(decoding: (try? JSONEncoder().encode(MascotLesson(beats: feed.beats, summary: feed.summary))) ?? Data(), as: UTF8.self))
        LessonDebugLog.write("PLAYED history=\(run.history.map { "\($0.beat):\($0.ops.joined(separator: "+"))" }) dropped=\(run.droppedMarks)")
        #endif
        if lessonRun === run { lessonRun = nil }
        return true
    }

    /// «Explica-me»: one lesson, started by the student's tap. `fallback` reads the steps the old
    /// way when the lesson could not be made (no key, offline).
    func explainWithLesson(voice: VoiceTutorSession?, fallback: @escaping @MainActor () -> Void) {
        stopLesson()
        // The button and the mascot answer the tap at once, while the lesson is being fetched.
        lessonLoading = true
        lessonTask = Task { [weak self] in
            guard let self else { return }
            let taught = await self.teach(doubt: nil, voice: voice)
            if !taught, !Task.isCancelled { fallback() }
        }
    }

    func stopLesson() {
        lessonTask?.cancel()
        lessonTask = nil
        let playing = lessonRun?.isPlaying == true
        lessonRun?.stop()
        lessonRun = nil
        lessonLoading = false
        if playing { lessonVoice?.skip() }
    }
}

#if DEBUG
/// Debug builds append every lesson and what was drawn for it to /tmp/ll-lessons.log.
enum LessonDebugLog {
    static func write(_ text: String) {
        let line = "[\(Date())] \(text)\n"
        if let handle = FileHandle(forWritingAtPath: "/tmp/ll-lessons.log") {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? line.write(toFile: "/tmp/ll-lessons.log", atomically: true, encoding: .utf8)
        }
    }
}
#endif

/// When the lesson raises the 3D figure: only where it shows something new. A step that changes the
/// figure (the app's reading of the solution) comes first; then a part the model names, once each.
/// A beat that would show again what the figure already showed leaves it in its place.
final class LessonFigurePicker {
    let plan: [String?]
    let partIDs: Set<String>
    private var steps: Set<Int> = []
    private var shown: Set<String> = []

    init(plan: [String?], partIDs: Set<String>) {
        self.plan = plan
        self.partIDs = partIDs
    }

    func figure(for beat: MascotLesson.Beat, step: Int?) -> LessonFigureBeat? {
        // The step's own reduction first: it starts from the step before (its block still joined,
        // the new parts lit) and joins as it is said.
        if let step, plan.indices.contains(step), let highlight = plan[step] {
            let before = step > 0 && plan.indices.contains(step - 1) ? plan[step - 1] : nil
            guard before != highlight, steps.insert(step).inserted, isNew(highlight) else { return nil }
            return LessonFigureBeat(start: LessonFigure3D(highlight: highlight, join: before ?? ""), end: LessonFigure3D(highlight: highlight))
        }
        if let explicit = LessonFigure3D(shows: beat.show) {
            return isNew(explicit.highlight) ? LessonFigureBeat(start: explicit) : nil
        }
        if let named = beat.show.lazy.compactMap(\.label).first(where: { label in
            let ids = CircuitMerge.ids(in: label)
            return !ids.isEmpty && ids.allSatisfy(self.partIDs.contains)
        }) {
            return isNew(named) ? LessonFigureBeat(start: LessonFigure3D(highlight: named)) : nil
        }
        return nil
    }

    /// The same parts in any order are the same view; the whole figure (no part) counts once too.
    private func isNew(_ highlight: String?) -> Bool {
        let parts = (highlight ?? "").split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
            .filter { !$0.isEmpty }
            .sorted()
        return shown.insert(parts.isEmpty ? "*" : parts.joined(separator: ",")).inserted
    }
}
