//
//  VoiceCheck.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import PDFKit
import SwiftUI

/// Headless voice turn. Launch with `-voiceCheck "transcript"`. The microphone
/// stays off. The open question is the context, or a sample formula when none
/// is open. The model call respects `-costCap`. Speech is ElevenLabs through
/// OpenRouter when that key is saved, unless `-voiceEngine mac` asks for the
/// Mac voice. Orb and highlight frames go to `-voiceCheckDir` or the temporary
/// VoiceCheck folder.
enum VoiceCheck {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-voiceCheck") }

    static func runIfRequested(reader: ReaderModel) async {
        guard isRequested else { return }
        let code = await run(reader: reader)
        if code != 0 { exit(code) }
        DebugExit.finish()
    }

    private static func run(reader: ReaderModel) async -> Int32 {
        let arguments = ProcessInfo.processInfo.arguments
        guard let transcript = VoiceCheckPlan.transcript(arguments: arguments) else {
            fputs("voiceCheck: pass the transcript after -voiceCheck.\n", stderr)
            return 1
        }
        if let index = arguments.firstIndex(of: "-costCap"), index + 1 < arguments.count {
            OpenRouterClient.costCap = Double(arguments[index + 1])
        }
        let engine = VoiceCheckPlan.voiceEngine(arguments: arguments)
        if engine == .openRouter || (engine == .automatic && KeychainStore.hasOpenRouterKey) {
            Task { await SpeechPrice.refresh() }
        }
        if !reader.hasDocument, let name = StudyStore.shared.lastDocumentName, let url = StudyStore.shared.documentURL(named: name) {
            reader.open(url)
        }
        var captured = VoiceTutorCapture.context(transcript: transcript, reader: reader)
        if captured.questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           captured.pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let page = reader.document?.page(at: 0)?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
           !page.isEmpty {
            captured.pageText = page
            if captured.subject?.isEmpty != false { captured.subject = StudyStore.shared.currentSubject }
        }
        let planned = VoiceCheckPlan.context(
            transcript: captured.transcript,
            question: captured.questionText,
            page: captured.pageText,
            subject: captured.subject,
            knownNeedsStrong: captured.knownNeedsStrong,
            useSampleIfEmpty: true
        )
        let context = VoiceTutorContext(
            transcript: planned.transcript,
            questionText: planned.questionText,
            pageText: planned.pageText,
            subject: planned.subject,
            knownNeedsStrong: planned.knownNeedsStrong
        )
        let reply: VoiceTutorReply
        do {
            reply = try await VoiceTutorProvider.reply(for: context)
        } catch {
            fputs("voiceCheck: \(error)\n", stderr)
            return 1
        }
        print(reply.spoken)
        fflush(stdout)

        let output = URL(fileURLWithPath: VoiceCheckPlan.outputDirectory(
            arguments: arguments, temporaryDirectory: NSTemporaryDirectory()
        ))
        try? FileManager.default.removeItem(at: output)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        saveFrames(reply: reply, question: context.questionText, to: output)
        print("frames: \(output.path)")
        fflush(stdout)

        await speak(reply, languageCode: VoiceTutorProvider.localeIdentifier(for: context))
        return 0
    }

    private static func saveFrames(reply: VoiceTutorReply, question: String, to output: URL) {
        let count = reply.drawing.count
        write(orb(phase: .idle, speaking: false, level: 0, focus: nil, count: count), to: output.appendingPathComponent("orb-idle.png"))
        write(orb(phase: .listening, speaking: false, level: 0.8, focus: nil, count: count), to: output.appendingPathComponent("orb-listening.png"))
        write(orb(phase: .thinking, speaking: false, level: 0, focus: nil, count: count), to: output.appendingPathComponent("orb-thinking.png"))
        write(orb(phase: .presenting, speaking: true, level: 0.75, focus: nil, count: count), to: output.appendingPathComponent("orb-speaking.png"))
        let formulas = reply.drawing.compactMap { command -> String? in
            if case .formula(let latex) = command.kind { return latex }
            return nil
        }
        let latex = VoiceCheckPlan.backdropLatex(question: question, formulas: formulas)
        let graphs = VoiceGraphSession()
        for (index, command) in reply.drawing.enumerated() {
            write(
                orb(phase: .presenting, speaking: true, level: 0.75, focus: index, count: count),
                to: output.appendingPathComponent("orb-mark-\(index).png")
            )
            let card = VStack(alignment: .leading, spacing: 12) {
                VoiceMascotView(frame: VoiceMascot.frame(
                    phase: .presenting, speaking: true, level: 0.75, focus: index, drawingCount: count, reduceMotion: false
                ))
                VoiceDrawingRow(command: command, graphs: graphs, hot: true, hotTerm: command.term)
                backdrop(question: question, command: command, latex: latex)
            }
            .padding(18)
            .frame(width: 420, alignment: .leading)
            .background(Color.black)
            write(card, to: output.appendingPathComponent("highlight-\(index).png"))
        }
    }

    /// The formula or the question, under the stroke, so a highlight is not ink on an empty black card.
    @ViewBuilder
    private static func backdrop(question: String, command: VoiceDrawingCommand, latex: String?) -> some View {
        let rowIsFormula = isFormula(command)
        if let latex, !rowIsFormula {
            MathView(latex: latex, fontSize: 22)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        if !question.isEmpty, !rowIsFormula || latex == nil {
            Text(verbatim: question)
                .font(.system(size: 17))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static func isFormula(_ command: VoiceDrawingCommand) -> Bool {
        if case .formula = command.kind { return true }
        return false
    }

    private static func orb(phase: VoiceTutorPhase, speaking: Bool, level: Double, focus: Int?, count: Int) -> some View {
        VoiceMascotView(frame: VoiceMascot.frame(
            phase: phase, speaking: speaking, level: level, focus: focus, drawingCount: count, reduceMotion: false
        ))
        .padding(18)
        .background(Color.black)
    }

    private static func write(_ view: some View, to url: URL) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.cgImage,
              let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            print("voiceCheck: no image \(url.lastPathComponent)")
            return
        }
        try? data.write(to: url)
    }

    private static func speak(_ reply: VoiceTutorReply, languageCode: String) async {
        let model = AISettings.speechModel
        let text = SpokenText.forSpeech(reply.spoken, model: model)
        guard !text.isEmpty else { return }
        let cues = SpeechSync.schedule(spoken: text, marks: reply.drawing.map { ($0.segment, $0.anchor) }, alignment: nil)
        let logger = VoiceCheckLogger(drawing: reply.drawing, spokenLength: (text as NSString).length)
        logger.cues = cues
        let choice = VoiceCheckPlan.voiceEngine(arguments: ProcessInfo.processInfo.arguments)
        let hasKey = KeychainStore.hasOpenRouterKey
        let wantsPaid: Bool
        switch choice {
        case .mac:
            wantsPaid = false
        case .openRouter:
            wantsPaid = true
        case .automatic:
            wantsPaid = SpeechPlaybackPlan.engine(hasAPIKey: hasKey, attemptFailed: false) == .openRouter
        }
        logger.speechStarted()
        var played = false
        if wantsPaid {
            played = await speakPaid(
                text, model: model, voiceID: AISettings.speechVoiceID, languageCode: languageCode, logger: logger
            )
        }
        if !played {
            if wantsPaid {
                print("voiceCheck: paid voice unavailable, using the Mac voice")
            }
            let speaker = TutorSpeaker()
            await speaker.speakLocally(text) { _, _ in
            } onLevel: { _ in
            } onRange: { range in
                Task { @MainActor in logger.noteRange(range) }
            }
        }
        logger.speechEnded()
        fflush(stdout)
    }

    /// True when the paid voice played. A failed request is not billed.
    /// Marks follow playback time, because the audio has no timestamps.
    private static func speakPaid(
        _ text: String, model: String, voiceID: String, languageCode: String, logger: VoiceCheckLogger
    ) async -> Bool {
        guard let hold = VoiceTutorSpend.reserve(text: text, model: model) else {
            print("voiceCheck: the cost cap would be passed by the paid voice, so this Mac is speaking")
            return false
        }
        defer { VoiceTutorSpend.abandon(hold) }
        do {
            let key = KeychainStore.openRouterKey ?? ""
            let audio = try await OpenRouterSpeech().synthesize(
                text: text, model: model, voiceID: voiceID, apiKey: key, languageCode: languageCode
            )
            VoiceTutorSpend.record(text: text, model: model, hold: hold)
            let speaker = TutorSpeaker()
            try await speaker.play(mp3: audio, muted: false) { fraction, duration in
                Task { @MainActor in logger.noteClock(fraction: fraction, duration: duration) }
            }
            return true
        } catch {
            print("voiceCheck: paid voice fell back to the Mac (\(error))")
            return false
        }
    }
}

/// Prints when speech starts, when each range is about to be said, and when a mark lights up.
@MainActor
private final class VoiceCheckLogger {
    var cues: [SpeechCue] = []
    private let drawing: [VoiceDrawingCommand]
    private let spokenLength: Int
    private var started: Set<Int> = []
    private var origin = Date()

    init(drawing: [VoiceDrawingCommand], spokenLength: Int) {
        self.drawing = drawing
        self.spokenLength = spokenLength
    }

    func speechStarted() {
        origin = Date()
        print(VoiceCheckPlan.speechStartLine())
        fflush(stdout)
    }

    func speechEnded() {
        print(VoiceCheckPlan.speechEndLine(seconds: Date().timeIntervalSince(origin)))
        fflush(stdout)
    }

    func noteRange(_ range: NSRange) {
        let seconds = Date().timeIntervalSince(origin)
        print(VoiceCheckPlan.rangeLine(location: range.location, length: range.length, seconds: seconds))
        reportNewlyStarted(fraction: 0, duration: 0, throughUTF16: NSMaxRange(range), seconds: seconds)
    }

    func noteClock(fraction: Double, duration: Double) {
        reportNewlyStarted(fraction: fraction, duration: duration, throughUTF16: nil, seconds: Date().timeIntervalSince(origin))
    }

    private func reportNewlyStarted(fraction: Double, duration: Double, throughUTF16: Int?, seconds: Double) {
        let fresh = VoiceCheckPlan.newlyStarted(
            cues: cues, spokenLength: spokenLength, fraction: fraction, duration: duration,
            throughUTF16: throughUTF16, already: started
        )
        for index in fresh {
            started.insert(index)
            let command = drawing.indices.contains(index) ? drawing[index] : nil
            let term = VoiceCheckPlan.highlightLabel(term: command?.term, anchor: command?.anchor, index: index)
            print(VoiceCheckPlan.highlightLine(index: index, term: term, seconds: seconds))
        }
        fflush(stdout)
    }
}
#endif
