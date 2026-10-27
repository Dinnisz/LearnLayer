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
        await OpenQuestionLaunch.waitUntilFinished()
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
        var context = VoiceTutorCapture.context(transcript: transcript, reader: reader)
        if context.questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           context.pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let page = reader.document?.page(at: 0)?.string?.trimmingCharacters(in: .whitespacesAndNewlines),
           !page.isEmpty {
            context.pageText = page
            if let first = reader.document?.page(at: 0) {
                context.focus = .page(exerciseLabels: QuestionDetector.questions(on: first).map(\.label))
            }
            if context.subject?.isEmpty != false { context.subject = StudyStore.shared.currentSubject }
        }
        if context.questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           context.pageText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let planned = VoiceCheckPlan.context(
                transcript: context.transcript,
                question: context.questionText,
                page: context.pageText,
                subject: context.subject,
                knownNeedsStrong: context.knownNeedsStrong,
                useSampleIfEmpty: true
            )
            context = VoiceTutorContext(
                transcript: planned.transcript,
                questionText: planned.questionText,
                pageText: planned.pageText,
                subject: planned.subject,
                questionLabel: context.questionLabel,
                workContext: context.workContext,
                knownNeedsStrong: planned.knownNeedsStrong,
                focus: context.focus
            )
        }
        let reply: VoiceTutorReply
        do {
            reply = try await VoiceTutorProvider.reply(for: context)
        } catch {
            fputs("voiceCheck: \(error)\n", stderr)
            return 1
        }
        print(VoiceCheckPlan.rawSpokenLine(markers: reply.markerCount, text: reply.modelSpoken))
        print(reply.spoken)
        let scheduled = SpeechSync.schedule(spoken: reply.spoken, drawing: reply.drawing, alignment: nil)
        print(VoiceCheckPlan.markersCuedLine(cues: scheduled, markerOffsets: reply.markerOffsets))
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
        let graphs = VoiceGraphSession()
        let latex = reply.presentedFormula(question: question)
        print(VoiceCheckPlan.formulaLine(latex))
        let cues = SpeechSync.schedule(spoken: reply.spoken, drawing: reply.drawing, alignment: nil)
        var said: [Int: Int] = [:]
        // Marks start in the order they are said, not in index order: the model may number
        // a later-spoken mark lower (MatA635 8 says [[7]] before [[3]]).
        var spokenSoFar: Set<Int> = []
        for cue in cues.sorted(by: { $0.startUTF16 < $1.startUTF16 }) {
            spokenSoFar.insert(cue.index)
            let index = cue.index
            let repeatCount = said[index, default: 0]
            said[index] = repeatCount + 1
            let name = repeatCount == 0 ? "highlight-\(index).png" : "highlight-\(index)-\(repeatCount).png"
            if repeatCount == 0 {
                write(
                    orb(phase: .presenting, speaking: true, level: 0.75, focus: index, count: count),
                    to: output.appendingPathComponent("orb-mark-\(index).png")
                )
            }
            let frame = VoiceMascot.frame(
                phase: .presenting, speaking: true, level: 0.75, focus: index, drawingCount: count, reduceMotion: false
            )
            let perched = VoiceCanvasPlan.drawsOnFormula(
                index, drawing: reply.drawing, presented: latex, spoken: reply.spoken, fontSize: 22
            )
            let card = VStack(alignment: .leading, spacing: 12) {
                if !perched, AppPreferences.standard.mascotEnabled { VoiceMascotView(frame: frame) }
                VoiceCanvas(
                    reply: reply,
                    question: question,
                    started: spokenSoFar,
                    active: [index],
                    cues: [cue],
                    graphs: graphs,
                    orb: perched ? frame : nil,
                    traces: false
                )
            }
            .padding(18)
            .frame(width: 420, alignment: .leading)
            .foregroundStyle(.white)
            .background(Color.black)
            write(card, to: output.appendingPathComponent(name))
            for formula in VoiceCanvasPlan.formulas(drawing: reply.drawing, presented: latex, started: spokenSoFar) {
                let marks = VoiceCanvasPlan.marks(
                    on: formula, drawing: reply.drawing, presented: latex, spoken: reply.spoken, active: [index], fontSize: 22
                )
                let atoms = FormulaTerms.atoms(in: formula)
                for group in VoiceCanvasPlan.ringedSymbols(marks) {
                    let symbol = group.map { atoms[$0].base }.joined()
                    guard let glyph = TypesetInk.glyph(atoms: group, in: formula, fontSize: 22) else {
                        let reason = TypesetInk.failure(atoms: group, in: formula, fontSize: 22)
                        print(VoiceCheckPlan.unmeasuredRingLine(frame: name, symbol: symbol, reason: reason))
                        continue
                    }
                    print(VoiceCheckPlan.ringLine(
                        frame: name, symbol: symbol, gap: glyph.gap, aspect: PenRing.aspect(of: glyph.ring),
                        encloses: PenRing.encloses(glyph.ring, ink: glyph.own), spread: glyph.spread, lift: glyph.lift,
                        ringed: glyph.ringed, nearest: glyph.nearest
                    ))
                }
            }
        }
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
        let selection = SpeechVoicePlan.selection(
            locale: languageCode, storedVoice: AISettings.speechVoiceID, model: AISettings.speechModel
        )
        let text = SpokenText.forSpeech(reply.spoken, model: selection.model)
        guard !text.isEmpty else { return }
        let cues = SpeechSync.schedule(spoken: text, drawing: reply.drawing, alignment: nil)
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
            played = await speakPaid(text, selection: selection, logger: logger)
        }
        if !played {
            if wantsPaid {
                print("voiceCheck: paid voice unavailable, using the Mac voice")
            }
            let voice = TutorSpeaker.systemVoice(for: text, locale: languageCode)?.identifier ?? languageCode
            print(VoiceCheckPlan.engineLine(engine: "AVSpeech", model: nil, voice: voice, httpStatus: nil, cost: nil))
            fflush(stdout)
            let speaker = TutorSpeaker()
            await speaker.speakLocally(text, locale: languageCode) { _, _ in
            } onLevel: { _ in
            } onRange: { range in
                Task { @MainActor in logger.noteRange(range) }
            }
        }
        logger.speechEnded()
        fflush(stdout)
    }

    /// True when the paid voice played. A failed request is not billed.
    /// Marks follow character times when the body has them, otherwise the pauses in the decoded audio.
    private static func speakPaid(
        _ text: String, selection: SpeechVoicePlan.Selection, logger: VoiceCheckLogger
    ) async -> Bool {
        guard let hold = VoiceTutorSpend.reserve(text: text, model: selection.model) else {
            print("voiceCheck: the cost cap would be passed by the paid voice, so this Mac is speaking")
            return false
        }
        defer { VoiceTutorSpend.abandon(hold) }
        do {
            let key = KeychainStore.openRouterKey ?? ""
            let synthesis = try await OpenRouterSpeech().synthesize(
                text: text,
                model: selection.model,
                voiceID: selection.voice,
                apiKey: key,
                languageCode: selection.languageCode
            )
            VoiceTutorSpend.record(text: text, model: selection.model, hold: hold)
            let cost = SpeechPrice.estimateDollars(for: text, model: selection.model)
            print(VoiceCheckPlan.engineLine(
                engine: "OpenRouter/ElevenLabs", model: selection.model, voice: selection.voice, httpStatus: 200, cost: cost
            ))
            fflush(stdout)
            let measured = await SpeechFileDuration.measure(synthesis.audio)
            logger.noteAudio(seconds: measured.seconds, trailingSilence: measured.trailingSilence)
            let decoded = measured.seconds
            var alignment = synthesis.alignment.map { SpeechClock.fit($0, to: decoded) }
            if alignment != nil {
                print("timing character alignment from the voice")
            }
            if alignment == nil, let pauses = measured.pauses {
                let anchored = SpeechClock.pauseAlignment(spoken: text, pauses: pauses)
                alignment = anchored?.alignment
                print(VoiceCheckPlan.pausesLine(
                    pauses: pauses.pauses.count, anchors: anchored?.anchors ?? 0, breaks: SpeechClock.timingBreaks(in: text)
                ))
                fflush(stdout)
            }
            logger.reschedule(spoken: text, alignment: alignment)
            let speaker = TutorSpeaker()
            try await speaker.play(
                mp3: synthesis.audio, muted: false, spokenLength: (text as NSString).length, decodedDuration: decoded
            ) { fraction, duration in
                logger.noteClock(fraction: fraction, duration: duration)
            }
            return true
        } catch let OpenRouterSpeech.Failure.http(status, message) {
            print("voiceCheck: OpenRouter/ElevenLabs http \(status) \(message)")
            return false
        } catch {
            print("voiceCheck: paid voice fell back to the Mac (\(error))")
            return false
        }
    }
}

/// Buffers range and highlight times, then prints them fitted to the audio length.
@MainActor
private final class VoiceCheckLogger {
    var cues: [SpeechCue] = []
    private let drawing: [VoiceDrawingCommand]
    private let spokenLength: Int
    /// Where each reported mention starts, so a mark said twice is reported twice.
    private var started: Set<Int> = []
    private var origin = Date()
    private var cursor = 0
    private var audioEnd = 0.0
    private var trailing = 0.0
    private var events: [LoggedSpeech] = []

    init(drawing: [VoiceDrawingCommand], spokenLength: Int) {
        self.drawing = drawing
        self.spokenLength = spokenLength
    }

    func reschedule(spoken: String, alignment: SpeechAlignment?) {
        cues = SpeechSync.schedule(spoken: spoken, drawing: drawing, alignment: alignment)
    }

    /// File length, including the quiet tail. The printed ranges are fitted to this.
    func noteAudio(seconds: Double, trailingSilence: Double) {
        if seconds.isFinite, seconds > audioEnd { audioEnd = seconds }
        if trailingSilence.isFinite, trailingSilence > trailing { trailing = trailingSilence }
    }

    func speechStarted() {
        origin = Date()
        print(VoiceCheckPlan.speechStartLine())
        fflush(stdout)
    }

    func speechEnded() {
        if audioEnd > 0.05 {
            print(VoiceCheckPlan.audioLine(seconds: audioEnd))
            print(VoiceCheckPlan.trailingSilenceLine(seconds: trailing))
        }
        let rangeTimes = events.compactMap { event -> Double? in
            event.isRange ? event.seconds : nil
        }
        let fitted = SpeechClock.scale(rangeTimes, to: audioEnd)
        let factor: Double
        if let raw = rangeTimes.max(), let done = fitted.max(), raw > 0.05 {
            factor = done / raw
        } else {
            factor = 1
        }
        var lastRange = 0.0
        var sawRange = false
        for event in events {
            let seconds = event.seconds * factor
            print(event.line(seconds))
            if event.isRange {
                lastRange = max(lastRange, seconds)
                sawRange = true
            }
        }
        if sawRange, audioEnd > 0.05 {
            print(VoiceCheckPlan.rangeEndLine(seconds: lastRange, audio: audioEnd, trailingSilence: trailing))
        }
        print(VoiceCheckPlan.speechEndLine(seconds: Date().timeIntervalSince(origin)))
        fflush(stdout)
    }

    func noteRange(_ range: NSRange) {
        let seconds = Date().timeIntervalSince(origin)
        events.append(LoggedSpeech(
            isRange: true,
            seconds: seconds,
            line: { VoiceCheckPlan.rangeLine(location: range.location, length: range.length, seconds: $0) }
        ))
        recordHighlights(fraction: 0, duration: 0, throughUTF16: NSMaxRange(range), seconds: seconds)
    }

    func noteClock(fraction: Double, duration: Double) {
        if duration.isFinite, duration > audioEnd { audioEnd = duration }
        let seconds = max(0, fraction) * max(duration, 0)
        let range = SpeechClock.range(spokenLength: spokenLength, fraction: fraction, previous: cursor)
        if range.length > 0 {
            cursor = NSMaxRange(range)
            events.append(LoggedSpeech(
                isRange: true,
                seconds: seconds,
                line: { VoiceCheckPlan.rangeLine(location: range.location, length: range.length, seconds: $0) }
            ))
        }
        recordHighlights(fraction: fraction, duration: duration, throughUTF16: nil, seconds: seconds)
    }

    private func recordHighlights(fraction: Double, duration: Double, throughUTF16: Int?, seconds: Double) {
        let fresh = VoiceCheckPlan.newlyStartedCues(
            cues: cues, spokenLength: spokenLength, fraction: fraction, duration: duration,
            throughUTF16: throughUTF16, already: started
        )
        for cue in fresh {
            started.insert(cue.startUTF16)
            let index = cue.index
            let command = drawing.indices.contains(index) ? drawing[index] : nil
            let term = VoiceCheckPlan.highlightLabel(term: command?.term, anchor: command?.anchor, index: index)
            events.append(LoggedSpeech(
                isRange: false,
                seconds: seconds,
                line: { VoiceCheckPlan.highlightLine(index: index, term: term, seconds: $0) }
            ))
        }
    }
}

/// One range or highlight, printed after its time is fitted to the audio.
private struct LoggedSpeech {
    var isRange: Bool
    var seconds: Double
    var line: (Double) -> String
}
#endif
