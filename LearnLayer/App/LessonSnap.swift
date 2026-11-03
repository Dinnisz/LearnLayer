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
/// `-lessonSnapFrames`: a beat that moves the solution to another line also writes `beat-N-f1…f4.png`,
/// its formula held at four moments of the move (or of the crossfade that stands in for it).
@MainActor
enum LessonSnap {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-lessonSnap") }

    /// Where in the move the frames of `-lessonSnapFrames` are taken: four, or `-lessonSnapFrames
    /// <n>` evenly from start to end (for a video of the move).
    static var frameMoments: [Double] {
        let arguments = ProcessInfo.processInfo.arguments
        guard let at = arguments.firstIndex(of: "-lessonSnapFrames"), at + 1 < arguments.count,
              let count = Int(arguments[at + 1]), count > 1 else { return [0.15, 0.4, 0.65, 0.9] }
        return (0..<count).map { Double($0) / Double(count - 1) }
    }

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
        // The UI's strings follow AppleLanguages, read at launch; `appLanguage` alone (a `defaults write`)
        // only changes the tutor's language. Pass `-AppleLanguages "(en)"` for an English run.
        let setting = UserDefaults.standard.string(forKey: AppPreferences.languageKey) ?? ""
        let shown = Bundle.main.preferredLocalizations.first ?? ""
        if !setting.isEmpty, !shown.hasPrefix(String(setting.prefix(2))) {
            print("lessonSnap: warning: appLanguage \(setting) but the UI is in \(shown); launch with -AppleLanguages \"(\(setting))\"")
        }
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
            // The rows of a block are paced across the beat's voice, as in the app.
            let lines = (session.part?.cards ?? []).map(\.latex)
            run.morphStages = { from, to in
                lines.indices.contains(from) && lines.indices.contains(to) ? EquationMorph.stages(from: lines[from], to: lines[to]) : 1
            }
            run.answerStep = lines.isEmpty ? nil : lines.count - 1
            // `-lessonVoice <seconds.json>`: each beat's voice length (an array, the closing last),
            // measured from the audio the video is made with.
            if let at = arguments.firstIndex(of: "-lessonVoice"), at + 1 < arguments.count,
               let data = FileManager.default.contents(atPath: arguments[at + 1]),
               let seconds = try? JSONDecoder().decode([Double].self, from: data) {
                let says = lesson.beats.map(\.say)
                run.voiceSeconds = { text in says.firstIndex(of: text).flatMap { seconds.indices.contains($0) ? seconds[$0] : nil } }
            }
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
            guard arguments.contains("-lessonSnapFrames"), let morph = run.morph else { continue }
            print("lessonSnap: \(name) morph step \(morph.from + 1) → \(morph.to + 1) over \(String(format: "%.1f", morph.total))s"
                  + " rows at \((morph.pacing?.starts ?? [0]).map { String(format: "%.2f", $0) })")
            // `-lessonSnapFPS <n>`: a frame every 1/n s of the move instead (for a video in real time).
            var moments = Self.frameMoments
            if let at = arguments.firstIndex(of: "-lessonSnapFPS"), at + 1 < arguments.count, let fps = Double(arguments[at + 1]), fps > 0, morph.total > 0 {
                moments = stride(from: 0.0, through: morph.total, by: 1 / fps).map { $0 / morph.total }
            }
            for (frame, progress) in moments.enumerated() {
                StageCheck.snapshot(
                    session: session, question: question.groupText, exam: question, page: page, size: size,
                    to: output.appendingPathComponent("\(name)-f\(frame + 1).png"),
                    pose: { source in
                        run.pose(lesson, beat: target, geometry: source.geometry, statement: source.statementGeometry)
                        run.holdMorph(at: progress)
                    }, settlePasses: 20, viaRenderer: !arguments.contains("-viaWindow")
                )
            }
        }
        DebugExit.finish("lessonSnap: \(output.path)")
    }
}
#endif
