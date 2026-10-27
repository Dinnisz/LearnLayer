//
//  VoiceTutorSession.swift
//  LearnLayer
//

import Foundation
import Observation
import PDFKit
import SwiftUI

extension EnvironmentValues {
    @Entry var voiceTutor: VoiceTutorSession? = nil
}

/// One spoken turn: listen, ask the routed model for words and marks, draw the
/// marks as the words are spoken. Esc or Close returns to silence.
@MainActor
@Observable
final class VoiceTutorSession {
    weak var reader: ReaderModel?
    /// The stage over another app has no reader: it hands its open question here, so
    /// Talk works there without a PDF.
    @ObservationIgnored var standaloneQuestion: (() -> QuestionSession?)?
    /// A PDF is open, or a question is open on the stage over another app.
    var hasWork: Bool { reader?.hasDocument == true || standaloneQuestion?() != nil }

    private(set) var phase: VoiceTutorPhase = .idle {
        didSet {
            if (oldValue == .listening) != (phase == .listening) { ListeningActivity.shared.setListening(phase == .listening) }
        }
    }
    private(set) var partial = ""
    private(set) var reply: VoiceTutorReply?
    /// The question the turn was about. Its equation is drawn when the reply writes none.
    private(set) var question = ""
    private(set) var revealed = 0
    /// Marks whose phrase has already started. A faded mark stays here.
    private(set) var startedMarks: Set<Int> = []
    /// Marks lit right now, while their phrase is being said.
    private(set) var activeMarks: [Int] = []
    /// The mentions being said right now: each lit mark and the words of `reply.spoken` it is said on.
    private(set) var activeCues: [SpeechCue] = []
    /// Seconds the words of each lit mark take, so its stroke is drawn over that time.
    private(set) var markSpans: [Int: Double] = [:]
    /// The sentence being said now, so the data it names is underlined in the statement.
    private(set) var spokenSentence: String?
    /// The mark the orb is pointing at.
    private(set) var focusMark: Int?
    /// Starts muted when Settings has the voice off; the orb's mute button still toggles it.
    private(set) var muted = !AppPreferences.standard.voiceEnabled
    private(set) var notice: String?
    private(set) var errorMessage: String?
    private(set) var holdingTalk = false
    /// True after the student taps the mascot until they tap again or close the exercise.
    private(set) var conversationActive = false
    private(set) var speaking = false
    /// 0...1. The microphone while listening, the voice while speaking.
    private(set) var level: Double = 0

    @ObservationIgnored private let listener = OnDeviceListener()
    @ObservationIgnored private let speaker = TutorSpeaker()
    @ObservationIgnored private let voices = OpenRouterSpeech()
    @ObservationIgnored private var turn: Task<Void, Never>?
    /// Bumps when a new listen starts, so a cancelled utterance cannot clear the next one.
    @ObservationIgnored private var speechGeneration = 0
    @ObservationIgnored private var cues: [SpeechCue] = []
    @ObservationIgnored private var spokenLength = 0
    @ObservationIgnored private var spokenText = ""
    @ObservationIgnored private var silenceWatch: Task<Void, Never>?
    @ObservationIgnored private var lastPartialAt = Date.distantPast
    @ObservationIgnored private var lastPartialText = ""
    /// The few words said while the reply is being worked out.
    @ObservationIgnored private var filler: Task<Void, Never>?
    @ObservationIgnored private var fillerCount = 0
    /// The question whose one step the reply is expanding, released when the turn ends.
    @ObservationIgnored private var expandedQuestion: QuestionSession?

    var isSpeaking: Bool { phase == .presenting && speaker.isPlaying }

    /// True from the first word of a reply until its last mark is drawn: the body stays near
    /// the content for all of it instead of going back to its corner between points.
    var isExplaining: Bool {
        guard phase == .presenting, let reply else { return false }
        return speaking || revealed < reply.drawing.count
    }

    /// When the current reply started to be spoken (`Date.timeIntervalSinceReferenceDate`).
    @ObservationIgnored private(set) var explanationStartedAt = 0.0

    /// True when the orb should sit on the formula being explained, not in the corner.
    func mascotPerchesOnCanvas(fontSize: Double, reduceMotion: Bool) -> Bool {
        let mascot = VoiceMascot.frame(
            phase: phase,
            speaking: speaking,
            level: level,
            focus: focusMark,
            drawingCount: reply?.drawing.count ?? 0,
            reduceMotion: reduceMotion
        )
        guard VoiceMascot.travels(mascot), let reply, let lit = activeMarks.last else { return false }
        let presented = reply.presentedFormula(question: question)
        return VoiceCanvasPlan.drawsOnFormula(
            lit, drawing: reply.drawing, presented: presented, spoken: reply.spoken, fontSize: fontSize
        )
    }

    /// Tap the mascot on the exercise screen: open or close continuous Talk.
    func mascotTapped() {
        if conversationActive { endConversation() } else { startConversation() }
    }

    func toggleFromButton() { mascotTapped() }

    func startConversation() {
        guard hasWork else { return }
        conversationActive = true
        errorMessage = nil
        beginListening()
    }

    func endConversation() {
        conversationActive = false
        dismiss()
    }

    /// Hold the key from Settings. A repeat does nothing. Releasing sends.
    /// Returns the decision so the key monitor can leave unrelated keys alone.
    func handleTalk(_ event: TalkKeyEvent, textInput: Bool) -> PushToTalk.Decision {
        guard hasWork else { return .ignore }
        let decision = PushToTalk.decision(
            key: AISettings.talkKey,
            event: event,
            holding: holdingTalk,
            listening: phase == .listening,
            textInput: textInput
        )
        switch decision {
        case .begin:
            holdingTalk = true
            beginListening()
        case .adopt:
            holdingTalk = true
        case .end:
            holdingTalk = false
            endListeningAndRespond()
        case .sustain, .ignore, .pass:
            break
        }
        return decision
    }

    /// Control + Option (global talk key): hold to talk, release to send.
    func chordTalk(held: Bool) {
        guard hasWork else { return }
        if held, !holdingTalk {
            holdingTalk = true
            if phase != .listening { beginListening() }
        } else if !held, holdingTalk {
            holdingTalk = false
            endListeningAndRespond()
        }
    }

    /// A question asked without speaking (a selection's "Ask"): one turn, as if
    /// the student had said it. In a conversation, listening resumes after the reply.
    func ask(typed transcript: String) {
        guard hasWork else { return }
        speechGeneration += 1
        silenceWatch?.cancel()
        silenceWatch = nil
        filler?.cancel()
        filler = nil
        turn?.cancel()
        speaker.stop()
        speaking = false
        listener.invalidate()
        partial = ""
        reply = nil
        revealed = 0
        startedMarks = []
        activeMarks = []
        activeCues = []
        markSpans = [:]
        focusMark = nil
        cues = []
        notice = nil
        errorMessage = nil
        level = 0
        phase = .thinking
        turn = Task { [weak self] in
            guard let self else { return }
            _ = await self.listener.stop()
            guard !Task.isCancelled else { return }
            await self.respond(to: transcript)
        }
    }

    /// True when a turn was open and is now closed.
    func dismissFromEscape() -> Bool {
        guard phase != .idle else { return false }
        dismiss()
        return true
    }

    func dismiss() {
        releaseExpandedStep()
        conversationActive = false
        holdingTalk = false
        silenceWatch?.cancel()
        silenceWatch = nil
        filler?.cancel()
        filler = nil
        turn?.cancel()
        turn = nil
        speaker.stop()
        speaking = false
        listener.invalidate()
        Task { _ = await listener.stop() }
        partial = ""
        reply = nil
        revealed = 0
        startedMarks = []
        activeMarks = []
        spokenSentence = nil
        activeCues = []
        markSpans = [:]
        focusMark = nil
        cues = []
        muted = !AppPreferences.standard.voiceEnabled
        notice = nil
        errorMessage = nil
        level = 0
        phase = .idle
    }

    func toggleMute() {
        muted.toggle()
        speaker.setMuted(muted)
    }

    func skip() {
        speaker.stop()
        speaking = false
        level = 0
        if let reply {
            revealed = reply.drawing.count
            startedMarks = Set(reply.drawing.indices)
            activeMarks = []
        spokenSentence = nil
            activeCues = []
            markSpans = [:]
            focusMark = reply.drawing.indices.last
        }
        notice = nil
    }

    private func beginListening() {
        guard hasWork else { return }
        speechGeneration += 1
        filler?.cancel()
        filler = nil
        turn?.cancel()
        speaker.stop()
        speaking = false
        partial = ""
        reply = nil
        revealed = 0
        startedMarks = []
        activeMarks = []
        spokenSentence = nil
        activeCues = []
        markSpans = [:]
        focusMark = nil
        cues = []
        muted = !AppPreferences.standard.voiceEnabled
        notice = nil
        errorMessage = nil
        level = 0
        phase = .listening
        turn = Task { [weak self] in
            guard let self else { return }
            _ = await self.listener.stop()
            guard !Task.isCancelled, self.phase == .listening else { return }
            do {
                try await self.listener.start(
                    localeIdentifier: VoiceTutorProvider.tutorLocale
                ) { [weak self] text in
                    self?.notePartial(text)
                } onLevel: { [weak self] level in
                    self?.noteLevel(level)
                }
            } catch {
                guard !Task.isCancelled, self.phase == .listening else { return }
                self.fail(error)
            }
        }
    }

    private func endListeningAndRespond() {
        guard phase == .listening else { return }
        level = 0
        phase = .thinking
        turn?.cancel()
        turn = Task { [weak self] in
            guard let self else { return }
            let transcript = await self.listener.stop()
            guard !Task.isCancelled else { return }
            await self.respond(to: transcript)
        }
    }

    private func respond(to transcript: String) async {
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            if conversationActive {
                notice = nil
                beginListening()
            } else {
                fail(VoiceTutorFailure.emptyTranscript)
            }
            return
        }
        phase = .thinking
        startFiller()
        let context = context(transcript: trimmed)
        question = context.questionText
        if AIGateway.hasCredentials() {
            Task { await SpeechPrice.refresh() }
        }
        do {
            let reply = try await VoiceTutorProvider.reply(for: context)
            try Task.checkCancellation()
            await finishFiller()
            try Task.checkCancellation()
            self.reply = reply
            revealed = 0
            phase = .presenting
            await speak(reply, languageCode: VoiceTutorProvider.localeIdentifier(for: context))
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            recoverFromError(error)
        }
    }

    private func speak(_ reply: VoiceTutorReply, languageCode: String) async {
        let generation = speechGeneration
        explanationStartedAt = Date.timeIntervalSinceReferenceDate
        speaker.setMuted(muted)
        let selection = SpeechVoicePlan.selection(
            locale: languageCode, storedVoice: AISettings.speechVoiceID, model: AISettings.speechModel
        )
        let text = SpokenText.forSpeech(reply.spoken, model: selection.model)
        guard !text.isEmpty else {
            startedMarks = Set(reply.drawing.indices)
            revealed = reply.drawing.count
            return
        }
        cues = SpeechSync.schedule(spoken: text, drawing: reply.drawing, alignment: nil)
        spokenLength = (text as NSString).length
        spokenText = text
        let hasKey = AIGateway.hasCredentials()
        var played = false
        if SpeechPlaybackPlan.engine(hasAPIKey: hasKey, attemptFailed: false, premiumVoice: AppPreferences.standard.premiumVoiceEnabled) == .openRouter {
            played = await speakWithOpenRouter(
                text, selection: selection, generation: generation
            )
        }
        guard !Task.isCancelled, generation == speechGeneration else { return }
        if !played {
            if notice == nil, hasKey, AppPreferences.standard.premiumVoiceEnabled {
                notice = String(localized: "The paid voice isn’t available, so this Mac is speaking.")
            }
            speaking = true
            await speaker.speakLocally(text, locale: languageCode) { _, _ in
            } onLevel: { [weak self] level in
                Task { @MainActor in self?.level = level }
            } onRange: { [weak self] range in
                Task { @MainActor in self?.noteSpeech(fraction: 0, duration: 0, throughUTF16: NSMaxRange(range)) }
            }
            guard generation == speechGeneration else { return }
            speaking = false
        }
        guard !Task.isCancelled, generation == speechGeneration else { return }
        level = 0
        activeMarks = []
        spokenSentence = nil
        activeCues = []
        markSpans = [:]
        startedMarks = Set(reply.drawing.indices)
        revealed = reply.drawing.count
        releaseExpandedStep()
        if conversationActive { beginListening() }
    }

    /// The mascot explains steps in European Portuguese, whatever voice Settings holds.
    static let narrationLocale = "pt-PT"

    /// Says one step aloud after a click on the mascot, and returns when it has been said
    /// (or at once when cancelled: a second click stops the voice too). Joana's pt-PT voice
    /// on OpenRouter, each clip bought once and then played from the cache; the Mac's
    /// pt-PT voice when there is no key or the paid voice fails.
    func narrate(_ text: String) async {
        guard !muted, !Task.isCancelled else { return }
        let selection = SpeechVoicePlan.selection(
            locale: Self.narrationLocale, storedVoice: "", model: AISettings.speechModel
        )
        let spoken = SpokenText.forSpeech(text, model: selection.model)
        guard !spoken.isEmpty else { return }
        speechGeneration += 1
        let generation = speechGeneration
        let speaker = self.speaker
        await withTaskCancellationHandler {
            speaking = true
            defer {
                if generation == speechGeneration {
                    speaking = false
                    level = 0
                }
            }
            if SpeechPlaybackPlan.engine(
                hasAPIKey: AIGateway.hasCredentials(), attemptFailed: false, premiumVoice: AppPreferences.standard.premiumVoiceEnabled
            ) == .openRouter,
               let audio = await fillerAudio(spoken, selection: selection) {
                guard !Task.isCancelled else { return }
                do {
                    try await speaker.play(
                        mp3: audio, muted: muted, spokenLength: (spoken as NSString).length
                    ) { _, _ in } onLevel: { [weak self] level in self?.level = level }
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                }
            }
            guard !Task.isCancelled else { return }
            await speaker.speakLocally(spoken, locale: Self.narrationLocale) { _, _ in
            } onLevel: { [weak self] level in
                Task { @MainActor in self?.level = level }
            }
        } onCancel: {
            Task { @MainActor in speaker.stop() }
        }
    }

    /// Says a few words at once, so thinking is never silent. It ends by itself, and the
    /// reply waits for it rather than cutting it off. It uses the very voice the reply
    /// will use (`SpeechVoicePlan`, the paid voice when that works, else the Mac's).
    private func startFiller() {
        guard !muted else { return }
        let phrase = ThinkingFiller.phrase(at: fillerCount)
        fillerCount += 1
        filler?.cancel()
        filler = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            await self.speakFiller(phrase)
        }
    }

    private func speakFiller(_ phrase: String) async {
        let locale = ThinkingFiller.locale
        let selection = SpeechVoicePlan.selection(
            locale: locale, storedVoice: AISettings.speechVoiceID, model: AISettings.speechModel
        )
        let text = SpokenText.forSpeech(phrase, model: selection.model)
        guard !text.isEmpty else { return }
        if SpeechPlaybackPlan.engine(
                hasAPIKey: AIGateway.hasCredentials(), attemptFailed: false, premiumVoice: AppPreferences.standard.premiumVoiceEnabled
            ) == .openRouter,
           let audio = await fillerAudio(text, selection: selection) {
            guard !Task.isCancelled else { return }
            do {
                try await speaker.play(mp3: audio, muted: muted, spokenLength: (text as NSString).length) { _, _ in }
                return
            } catch {
                guard !Task.isCancelled else { return }
            }
        }
        guard !Task.isCancelled else { return }
        await speaker.speakLocally(text, locale: locale) { _, _ in }
    }

    /// The paid voice's clip for a filler phrase: saved after the first time, so each of the
    /// few phrases is bought once.
    private func fillerAudio(_ text: String, selection: SpeechVoicePlan.Selection) async -> Data? {
        if let saved = SpeechAudioCache.cached(text: text, voice: selection.voice) { return saved }
        guard let hold = VoiceTutorSpend.reserve(text: text, model: selection.model) else { return nil }
        defer { VoiceTutorSpend.abandon(hold) }
        do {
            let synthesis = try await voices.synthesize(
                text: text, model: selection.model, voiceID: selection.voice,
                apiKey: KeychainStore.openRouterKey ?? "", languageCode: selection.languageCode
            )
            VoiceTutorSpend.record(text: text, model: selection.model, hold: hold)
            SpeechAudioCache.store(synthesis.audio, text: text, voice: selection.voice)
            return synthesis.audio
        } catch {
            return nil
        }
    }

    private func finishFiller() async {
        guard let filler else { return }
        await filler.value
        self.filler = nil
    }

    private func notePartial(_ text: String) {
        partial = text
        if text != lastPartialText {
            lastPartialText = text
            lastPartialAt = Date()
        }
        scheduleSilenceSend()
    }

    private func noteLevel(_ level: Double) {
        self.level = level
        ListeningActivity.shared.push(level)
        if conversationActive, speaking, level > 0.38 {
            bargeIn()
        }
    }

    private func bargeIn() {
        speechGeneration += 1
        speaker.stop()
        speaking = false
        level = 0
        beginListening()
    }

    private func scheduleSilenceSend() {
        silenceWatch?.cancel()
        guard conversationActive, phase == .listening else { return }
        silenceWatch = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1400))
            guard let self, !Task.isCancelled, self.conversationActive, self.phase == .listening else { return }
            guard !self.partial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            guard Date().timeIntervalSince(self.lastPartialAt) >= 1.2 else { return }
            self.endListeningAndRespond()
        }
    }

    /// True when the paid voice played. A request that fails before audio comes back is not billed.
    /// Character times are used when the body includes them. Otherwise the pauses in the
    /// decoded audio pin the sentence breaks, and each mark follows its share of its sentence.
    private func speakWithOpenRouter(
        _ text: String, selection: SpeechVoicePlan.Selection, generation: Int
    ) async -> Bool {
        guard let hold = VoiceTutorSpend.reserve(text: text, model: selection.model) else {
            notice = String(localized: "The cost cap would be passed by the paid voice, so this Mac is speaking.")
            return false
        }
        defer { VoiceTutorSpend.abandon(hold) }
        do {
            let key = KeychainStore.openRouterKey ?? ""
            let language = selection.languageCode ?? "en"
            let synthesis: SpeechSynthesis
            if let shared = await SharedAnswerCache.lookupAudio(spoken: text, voice: selection.voice, language: language) {
                // Someone already bought this clip: no charge, and no character times (pauses pin the marks).
                synthesis = SpeechSynthesis(audio: shared, alignment: nil)
            } else {
                synthesis = try await voices.synthesize(
                    text: text, model: selection.model, voiceID: selection.voice, apiKey: key, languageCode: selection.languageCode
                )
                VoiceTutorSpend.record(text: text, model: selection.model, hold: hold)
                let audio = synthesis.audio, voice = selection.voice
                Task.detached(priority: .utility) {
                    await SharedAnswerCache.publishAudio(audio, spoken: text, voice: voice, language: language)
                }
            }
            VoiceMeter.standard.recordVoicedExplanation()
            try Task.checkCancellation()
            guard generation == speechGeneration else { return true }
            speaking = true
            let spokenLength = (text as NSString).length
            let measured = await SpeechFileDuration.measure(synthesis.audio)
            let decoded = measured.seconds
            let alignment = synthesis.alignment.map { SpeechClock.fit($0, to: decoded) }
                ?? measured.pauses.flatMap { SpeechClock.pauseAlignment(spoken: text, pauses: $0)?.alignment }
            let drawing = reply?.drawing ?? []
            cues = SpeechSync.schedule(spoken: text, drawing: drawing, alignment: alignment)
            try await speaker.play(
                mp3: synthesis.audio, muted: muted, spokenLength: spokenLength, decodedDuration: decoded
            ) { [weak self] fraction, duration in
                self?.noteSpeech(fraction: fraction, duration: duration, throughUTF16: nil)
            } onLevel: { [weak self] level in
                self?.level = level
            }
            if speechGeneration == generation { speaking = false }
            return true
        } catch is CancellationError {
            speaking = false
            return true
        } catch {
            speaking = false
            if let failure = error as? OpenRouterSpeech.Failure, case .http(let status, let body) = failure {
                let classified = OpenRouterClient.classifiedFailure(status: status, data: Data(body.utf8), fromGateway: true)
                if OpenRouterClient.isQuota(classified) || OpenRouterClient.isRateLimited(classified) {
                    notice = classified.localizedDescription
                }
            }
            #if DEBUG
            print("Paid voice fell back to the Mac: \(error.localizedDescription)")
            #endif
            return false
        }
    }

    private func noteSpeech(fraction: Double, duration: Double, throughUTF16: Int?) {
        guard reply != nil else { return }
        if throughUTF16 == nil, duration <= 0 { return }
        let length = spokenLength
        let lit = SpeechSync.activeCues(
            cues: cues, fraction: fraction, duration: duration, spokenLength: length, throughUTF16: throughUTF16
        )
        var seen: Set<Int> = []
        let active = lit.map(\.index).filter { seen.insert($0).inserted }
        if active != activeMarks { activeMarks = active }
        let at = throughUTF16 ?? Int((min(max(fraction, 0), 1) * Double(length)).rounded(.down))
        let sentence = StatementQuotes.sentence(at: min(max(at - 1, 0), max(length - 1, 0)), in: spokenText)
        if sentence != spokenSentence { spokenSentence = sentence }
        if lit != activeCues { activeCues = lit }
        let spans = HighlightTiming.spans(of: lit, duration: duration, spokenLength: length)
        if spans != markSpans { markSpans = spans }
        if let focus = active.last, focus != focusMark { focusMark = focus }
        let reached = startedMarks.union(SpeechSync.started(
            cues: cues, fraction: fraction, duration: duration, spokenLength: length, throughUTF16: throughUTF16
        ))
        if reached != startedMarks { startedMarks = reached }
        if revealed != reached.count { revealed = reached.count }
    }

    private func fail(_ error: Error) {
        recoverFromError(error)
    }

    private func releaseExpandedStep() {
        expandedQuestion?.stopGuide()
        expandedQuestion = nil
    }

    private func recoverFromError(_ error: Error) {
        releaseExpandedStep()
        speaker.stop()
        speaking = false
        level = 0
        if let failure = error as? OpenRouterClient.Failure, case .cutOff = failure, conversationActive {
            errorMessage = nil
            notice = nil
            phase = reply == nil ? .idle : .presenting
            beginListening()
            return
        }
        let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        let cutOffPhrase = String(localized: "The explanation was too long and got cut off. Try again.")
        if conversationActive {
            errorMessage = nil
            notice = (message.isEmpty || message == cutOffPhrase) ? nil : message
            phase = reply == nil ? .idle : .presenting
            beginListening()
            return
        }
        errorMessage = message.isEmpty
            ? String(localized: "The tutor’s reply couldn’t be read. Try again.")
            : message
        phase = .failed
    }

    private func context(transcript: String) -> VoiceTutorContext {
        let question = (reader?.question?.session as? QuestionSession) ?? standaloneQuestion?()
        var context = VoiceTutorCapture.context(transcript: transcript, reader: reader, question: question)
        context.directive = question?.voiceDirective(for: transcript)
        // "Explica o ponto 1": the body, the underlines and the zoom go to that step alone.
        expandedQuestion?.stopGuide()
        expandedQuestion = nil
        if let question, let step = question.stepAsked(in: transcript) {
            question.focusStepForVoice(step)
            expandedQuestion = question
        }
        return context
    }
}

/// The question on screen, in the shape a voice turn sends. An empty reader
/// leaves the question and the page blank; `-voiceCheck` fills the sample.
/// Called when each turn is sent, from whatever question is open on the reader then.
enum VoiceTutorCapture {
    static func context(transcript: String, reader: ReaderModel?, question standalone: QuestionSession? = nil) -> VoiceTutorContext {
        let question = (reader?.question?.session as? QuestionSession) ?? standalone
        let equation = reader?.explanation?.equation
        var questionText = question?.question.groupText ?? ""
        if questionText.isEmpty, let equation {
            questionText = equation.text
            if !equation.context.isEmpty { questionText += "\n" + equation.context }
        }
        var page = ""
        var questionLabel: String?
        var workContext: String?
        if let session = question {
            questionLabel = session.question.label
            page = VoiceTutorWorkContext.pageText(question: session.question, document: reader?.document)
            workContext = VoiceTutorWorkContext.workContext(session: session)
            if page.isEmpty {
                page = reader?.pdfView?.currentPage?.string ?? ""
            }
        } else {
            page = reader?.pdfView?.currentPage?.string ?? ""
        }
        let selection = reader?.pdfView?.currentSelection?.string ?? ""
        if !selection.isEmpty { page = selection + "\n" + page }
        let focus: VoiceTutorFocus
        if !questionText.isEmpty {
            focus = .openItem
        } else if !selection.isEmpty {
            focus = .selection
        } else {
            let labels = reader?.pdfView?.currentPage.map { QuestionDetector.questions(on: $0).map(\.label) } ?? []
            focus = .page(exerciseLabels: labels)
        }
        return VoiceTutorContext(
            transcript: transcript,
            questionText: questionText,
            pageText: page,
            subject: question?.routeSubject ?? StudyStore.shared.currentSubject,
            questionLabel: questionLabel,
            workContext: workContext,
            knownNeedsStrong: question.map { $0.route == .strong },
            focus: focus
        )
    }
}

