//
//  LessonSnap.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit

/// Debug-only: the real question stage with the mascot's lesson frozen at each beat, drawn off
/// screen (no reader window) as PNGs. `-lessonSnap <paper.pdf> <label> <lesson.json> <outDir>`
/// writes `beat-N.png` (and `closing.png`); the lesson file is the recorded JSON a live run logged.
@MainActor
enum LessonSnap {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-lessonSnap") }

    static func run() {
        Task { await play() }
    }

    /// `-solutionFixture <solution.json>`: the recorded written solution, as it is on screen.
    private static func showFixture(on session: QuestionSession) {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-solutionFixture"), index + 1 < arguments.count,
              let data = FileManager.default.contents(atPath: arguments[index + 1]),
              let solution = try? JSONDecoder().decode(ProblemSolution.self, from: data) else { return }
        session.debugShow(solution)
    }

    private static func play() async {
        StageCheck.isRunning = true
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-lessonSnap"), index + 4 < arguments.count else {
            DebugExit.finish("lessonSnap: pass -lessonSnap <paper.pdf> <label> <lesson.json> <outDir>")
        }
        let (path, label, lessonPath, outPath) = (arguments[index + 1], arguments[index + 2], arguments[index + 3], arguments[index + 4])
        guard let document = PDFDocument(url: URL(fileURLWithPath: path)) else { DebugExit.finish("lessonSnap: can't read the PDF") }
        var found: (ExamQuestion, PDFPage)?
        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            if let question = QuestionDetector.questions(on: page).first(where: { $0.label == label }) { found = (question, page); break }
        }
        guard let (question, page) = found else { DebugExit.finish("lessonSnap: label \(label) not found") }
        print("lessonSnap: bounds \(question.bounds) label \(question.labelBounds) page \(question.pageIndex) statement \(String(describing: question.statementBounds))")
        let output = URL(fileURLWithPath: outPath)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var size = CGSize(width: 1440, height: 900)
        // `-snapSize 1280x640`: a short window.
        if let at = arguments.firstIndex(of: "-snapSize"), at + 1 < arguments.count {
            let parts = arguments[at + 1].split(separator: "x").compactMap { Double($0) }
            if parts.count == 2 { size = CGSize(width: parts[0], height: parts[1]) }
        }
        var lesson: MascotLesson
        if lessonPath == "live" {
            // One paid call (Haiku unless -lessonModel says otherwise), asked exactly as the app asks it.
            var request: LessonRequest?
            let probe = QuestionSession(question: question)
            probe.debugSetMode(.solution)
            Self.showFixture(on: probe)
            StageCheck.snapshot(
                session: probe, question: question.groupText, exam: question, page: page, size: size,
                to: output.appendingPathComponent("probe.png"),
                pose: { request = probe.lessonRequest(source: $0, doubt: nil) }, viaRenderer: true
            )
            try? FileManager.default.removeItem(at: output.appendingPathComponent("probe.png"))
            guard let request, let fetched = try? await MascotLessonProvider.fetch(request) else { DebugExit.finish("lessonSnap: live lesson failed") }
            lesson = fetched
            try? JSONEncoder().encode(lesson).write(to: output.appendingPathComponent("lesson.json"))
            print("lessonSnap: live lesson with \(request.modelID)")
        } else {
            guard let data = FileManager.default.contents(atPath: lessonPath),
                  let recorded = try? MascotLesson.decode(from: String(decoding: data, as: UTF8.self)) else {
                DebugExit.finish("lessonSnap: can't read the lesson")
            }
            lesson = recorded
        }
        for beat in lesson.beats { print("  \(beat.kind): \(beat.say) | \(beat.show.map { "\($0.op) \($0.quote ?? $0.option ?? $0.label ?? "")" })") }
        if let closing = lesson.summary { print("  closing: \(closing.say)") }
        for target in 0...lesson.beats.count {
            let session = QuestionSession(question: question)
            let run = LessonRun()
            session.debugSetMode(.solution)
            // `-solutionFixture <solution.json>`: the recorded written solution, as on screen.
            Self.showFixture(on: session)
            session.lessonRun = run
            let name = target == lesson.beats.count ? "closing" : "beat-\(target + 1)"
            StageCheck.snapshot(
                session: session, question: question.groupText, exam: question, page: page, size: size,
                to: output.appendingPathComponent(name + ".png"),
                pose: { source in
                    if target == 0 { print("  part: \(session.part?.label ?? "nil") state: \(session.state) label: \(question.label)") }
                    if target == 0 { print("  options: \(source.geometry.optionLetters) lines=\(source.geometry.optionLines) rects=\(source.geometry.optionRects.keys.sorted()) text=\(source.geometry.text.debugDescription)") }
                    if target == 0 { print("  figure labels: \(source.geometry.figureLabels.map { $0.text.unicodeScalars.map { String($0.value, radix: 16) }.joined(separator: ".") + "=" + $0.text })") }
                    run.pose(lesson, beat: target, geometry: source.geometry, statement: source.statementGeometry)
                }, settlePasses: 20, viaRenderer: !arguments.contains("-viaWindow")
            )
            print("lessonSnap: \(name) marks=\(run.marks.map(\.op)) dropped=\(run.droppedMarks)")
        }
        DebugExit.finish("lessonSnap: \(output.path)")
    }
}
#endif
