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
                    localeIdentifier: TutorLanguage.current.locale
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
        VoiceLatency.begin()
        let context = context(transcript: trimmed)
        question = context.questionText
        // Said at once, from the words alone (no model call); nothing for small talk or unclear words.
        // Settings › Language decides the whole turn: opener, answer and voice.
        let openerLanguage = TutorLanguage.current
        if openerLanguage == .en { Task { await KokoroSpeech.shared.warm() } }
        let opener = muted ? nil : VoiceTutorOpener.line(
            for: trimmed, questionText: context.questionText, variant: fillerCount, language: openerLanguage
        )
        fillerCount += 1
        if let opener { startOpener(opener, language: openerLanguage) }
        if AIGateway.hasCredentials() {
            Task { await SpeechPrice.refresh() }
        }
        // A doubt asked over a question: the mascot answers that doubt on the question itself,
        // enlarging and pointing at what it talks about (`QuestionSession.teach`).
        if let lessonQuestion = (reader?.question?.session as? QuestionSession) ?? standaloneQuestion?(),
           lessonQuestion.canTeachWithLesson, AIGateway.hasCredentials() || MascotLessonProvider.override != nil {
            expandedQuestion?.stopGuide()
            expandedQuestion = nil
            lessonQuestion.stopGuide()
            let taught = await lessonQuestion.teach(doubt: trimmed, voice: self)
            guard !Task.isCancelled else { return }
            if taught {
                await finishFiller()
                phase = .idle
                if conversationActive { beginListening() }
                return
            }
        }
        let languageCode = openerLanguage.locale
        let generation = speechGeneration
        let feed = VoiceTutorStreamFeed(keepOpening: opener == nil)
        let (segments, sink) = AsyncStream<VoiceTutorStreamFeed.Segment>.makeStream()
        var streaming: Task<Void, Never>?
        do {
            let reply = try await VoiceTutorProvider.reply(for: context, keepOpening: opener == nil) { [weak self] content in
                guard let self, generation == self.speechGeneration, let segment = feed.feed(content) else { return }
                if streaming == nil {
                    streaming = Task { [weak self] in
                        await self?.speakStream(segments, languageCode: languageCode, generation: generation)
                    }
                }
                self.showPartial(feed.partial)
                sink.yield(segment)
            }
            try Task.checkCancellation()
            if let streaming {
                // The voice is already on its way: the rest of the words, and every mark, join it.
                if let rest = feed.finish(reply) { sink.yield(rest) }
                sink.finish()
                showPartial(reply)
                await withTaskCancellationHandler {
                    await streaming.value
                } onCancel: {
                    streaming.cancel()
                }
                guard !Task.isCancelled, generation == speechGeneration else { return }
                finishSpeaking(reply)
                return
            }
            sink.finish()
            await finishFiller()
            try Task.checkCancellation()
            self.reply = reply
            revealed = 0
            phase = .presenting
            await speak(reply, languageCode: languageCode)
        } catch is CancellationError {
            sink.finish()
            streaming?.cancel()
            return
        } catch {
            sink.finish()
            streaming?.cancel()
            guard !Task.isCancelled else { return }
            recoverFromError(error)
        }
    }

    /// The reply as far as it has streamed: its words and marks, the cues for both.
    private func showPartial(_ partial: VoiceTutorReply?) {
        guard let partial else { return }
        if phase != .presenting {
            phase = .presenting
            revealed = 0
            explanationStartedAt = Date.timeIntervalSinceReferenceDate
        }
        reply = partial
        spokenText = partial.spoken
        spokenLength = (partial.spoken as NSString).length
        cues = SpeechSync.schedule(spoken: partial.spoken, drawing: partial.drawing, alignment: nil)
    }

    /// Says the pieces of a streaming reply one after another, after the opener. With the paid
    /// voice each piece is bought as soon as it arrives, so the next is ready when one ends.
    private func speakStream(
        _ segments: AsyncStream<VoiceTutorStreamFeed.Segment>, languageCode: String, generation: Int
    ) async {
        speaker.setMuted(muted)
        let selection = SpeechVoicePlan.selection(
            locale: languageCode, storedVoice: AISettings.speechVoiceID, model: AISettings.speechModel
        )
        // English is said by Kokoro Heart on this Mac (free); the paid voice is only for pt-PT.
        let english = languageCode.lowercased().hasPrefix("en")
        let premium = !english && SpeechPlaybackPlan.engine(
            hasAPIKey: AIGateway.hasCredentials(), attemptFailed: false, premiumVoice: AppPreferences.standard.premiumVoiceEnabled
        ) == .openRouter
        let local = english && KokoroSpeech.available
        typealias Clip = (segment: VoiceTutorStreamFeed.Segment, text: String, audio: Task<Data?, Never>?)
        let (clips, clipSink) = AsyncStream<Clip>.makeStream()
        let buyer = Task { [weak self] in
            for await segment in segments {
                let text = SpokenText.forSpeech(segment.text, model: selection.model)
                guard !text.isEmpty else { continue }
                let audio: Task<Data?, Never>? = local
                    ? Task { await KokoroSpeech.shared.wav(text) }
                    : premium
                    ? Task { [weak self] in await self?.premiumClip(text, selection: selection) }
                    : nil
                clipSink.yield((segment, text, audio))
            }
            clipSink.finish()
        }
        await finishFiller()
        var paidFailed = false
        for await clip in clips {
            guard !Task.isCancelled, generation == speechGeneration else { break }
            let start = clip.segment.startUTF16
            let length = (clip.text as NSString).length
            speaking = true
            VoiceLatency.heard(answer: true)
            if !paidFailed, let audio = await clip.audio?.value {
                guard !Task.isCancelled, generation == speechGeneration else { break }
                do {
                    try await speaker.play(mp3: audio, muted: muted, spokenLength: length) { [weak self] fraction, _ in
                        let through = start + Int((min(max(fraction, 0), 1) * Double(length)).rounded(.down))
                        self?.noteSpeech(fraction: 0, duration: 0, throughUTF16: through)
                    } onLevel: { [weak self] level in
                        self?.level = level
                    }
                    continue
                } catch {
                    guard !Task.isCancelled else { break }
                }
            }
            if clip.audio != nil {
                paidFailed = true
                if premium, notice == nil {
                    notice = String(localized: "The paid voice isn’t available, so this Mac is speaking.")
                }
            }
            await speaker.speakLocally(clip.text, locale: languageCode) { _, _ in
            } onLevel: { [weak self] level in
                Task { @MainActor in self?.level = level }
            } onRange: { [weak self] range in
                Task { @MainActor in self?.noteSpeech(fraction: 0, duration: 0, throughUTF16: start + NSMaxRange(range)) }
            }
        }
        buyer.cancel()
        if generation == speechGeneration { speaking = false }
    }

    /// One piece of a streaming reply in the paid voice, nil when it cannot be had. Charged like the whole reply.
    private func premiumClip(_ text: String, selection: SpeechVoicePlan.Selection) async -> Data? {
        let language = selection.languageCode ?? "en"
        // Said before (a step replayed): the saved clip, no request and no charge.
        if let saved = SpeechAudioCache.cached(text: text, voice: selection.voice) { return saved }
        if let shared = await SharedAnswerCache.lookupAudio(spoken: text, voice: selection.voice, language: language) {
            SpeechAudioCache.store(shared, text: text, voice: selection.voice)
            return shared
        }
        guard let hold = VoiceTutorSpend.reserve(text: text, model: selection.model) else {
            notice = String(localized: "The cost cap would be passed by the paid voice, so this Mac is speaking.")
            return nil
        }
        defer { VoiceTutorSpend.abandon(hold) }
        do {
            let voices = voices, key = KeychainStore.openRouterKey ?? ""
            let (synthesis, fresh) = try await SpeechAudioCache.audio(text: text, voice: selection.voice) {
                try await voices.synthesize(
                    text: text, model: selection.model, voiceID: selection.voice, apiKey: key, languageCode: selection.languageCode
                )
            }
            guard fresh else { return synthesis.audio }
            VoiceTutorSpend.record(text: text, model: selection.model, hold: hold)
            VoiceMeter.standard.recordVoicedExplanation()
            let audio = synthesis.audio, voice = selection.voice
            Task.detached(priority: .utility) {
                await SharedAnswerCache.publishAudio(audio, spoken: text, voice: voice, language: language)
            }
            return audio
        } catch {
            return nil
        }
    }

    /// The opener: the Mac's pt-PT voice, or the paid voice's clip when it is already saved
    /// (never bought for this). The answer waits for it to end.
    private func startOpener(_ line: String, language: VoiceTutorOpener.Language = .pt) {
        if language == .en {
            filler?.cancel()
            filler = Task { [weak self] in
                guard let self, !Task.isCancelled else { return }
                VoiceLatency.heard(answer: false)
                if let clip = OpenerClips.englishClip(for: line) {
                    do {
                        try await self.speaker.play(mp3: clip, muted: self.muted, spokenLength: (line as NSString).length) { _, _ in }
                        return
                    } catch {
                        guard !Task.isCancelled else { return }
                    }
                }
                await self.speaker.speakLocally(line, locale: language.locale) { _, _ in }
            }
            return
        }
        filler?.cancel()
        let selection = SpeechVoicePlan.selection(
            locale: VoiceTutorOpener.locale, storedVoice: AISettings.speechVoiceID, model: AISettings.speechModel
        )
        let premium = SpeechPlaybackPlan.engine(
            hasAPIKey: AIGateway.hasCredentials(), attemptFailed: false, premiumVoice: AppPreferences.standard.premiumVoiceEnabled
        ) == .openRouter
        filler = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            VoiceLatency.heard(answer: false)
            if premium, let saved = OpenerClips.clip(for: line, voice: selection.voice)
                ?? SpeechAudioCache.cached(text: line, voice: selection.voice) {
                do {
                    try await self.speaker.play(mp3: saved, muted: self.muted, spokenLength: (line as NSString).length) { _, _ in }
                    return
                } catch {
                    guard !Task.isCancelled else { return }
                }
            }
            await self.speaker.speakLocally(line, locale: VoiceTutorOpener.locale) { _, _ in }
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
        if languageCode.lowercased().hasPrefix("en") {
            if KokoroSpeech.available, let audio = await KokoroSpeech.shared.wav(text),
               !Task.isCancelled, generation == speechGeneration {
                speaking = true
                VoiceLatency.heard(answer: true)
                let length = (text as NSString).length
                do {
                    try await speaker.play(mp3: audio, muted: muted, spokenLength: length) { [weak self] fraction, _ in
                        let through = Int((min(max(fraction, 0), 1) * Double(length)).rounded(.down))
                        self?.noteSpeech(fraction: 0, duration: 0, throughUTF16: through)
                    } onLevel: { [weak self] level in
                        self?.level = level
                    }
                    played = true
                } catch {}
                if generation == speechGeneration { speaking = false }
            }
        } else if SpeechPlaybackPlan.engine(hasAPIKey: hasKey, attemptFailed: false, premiumVoice: AppPreferences.standard.premiumVoiceEnabled) == .openRouter {
            played = await speakWithOpenRouter(
                text, selection: selection, generation: generation
            )
        }
        guard !Task.isCancelled, generation == speechGeneration else { return }
        if !played {
            if notice == nil, hasKey, AppPreferences.standard.premiumVoiceEnabled, !languageCode.lowercased().hasPrefix("en") {
                notice = String(localized: "The paid voice isn’t available, so this Mac is speaking.")
            }
            speaking = true
            VoiceLatency.heard(answer: true)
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
        finishSpeaking(reply)
    }

    /// Every mark shown once the words are said, and listening again in a conversation.
    private func finishSpeaking(_ reply: VoiceTutorReply) {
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

    /// The narration locale. It follows `TutorLanguage.current` (Settings › Language): Joana's
    /// pt-PT voice, or Kokoro Heart on this Mac in English.
    static var narrationLocale: String { TutorLanguage.current.locale }

    /// Says one step aloud after a click on the mascot, and returns when it has been said
    /// (or at once when cancelled: a second click stops the voice too). Sentence by sentence:
    /// every sentence's clip is asked for at once, so the first plays as soon as it is in and
    /// the next is ready when one ends. Joana's pt-PT voice on OpenRouter, each clip bought once
    /// and then played from the cache; the Mac's pt-PT voice when there is no key or it fails.
    /// Waits for the opener of `beginReadout` first.
    /// `progress` hears the share of the whole step said and the seconds since the voice began,
    /// from each clip's audio clock or the Mac voice's word callbacks.
    func narrate(_ text: String, progress: (@MainActor (_ fraction: Double, _ elapsed: Double) -> Void)? = nil) async {
        guard !muted, !Task.isCancelled else { return }
        let language = TutorLanguage.current
        let selection = SpeechVoicePlan.selection(
            locale: language.locale, storedVoice: "", model: AISettings.speechModel
        )
        let spoken = SpokenText.forSpeech(text, model: selection.model)
        guard !spoken.isEmpty else { return }
        let sentences = NarrationSentences.split(spoken)
        speechGeneration += 1
        let generation = speechGeneration
        let speaker = self.speaker
        let premium = language == .pt && SpeechPlaybackPlan.engine(
            hasAPIKey: AIGateway.hasCredentials(), attemptFailed: false, premiumVoice: AppPreferences.standard.premiumVoiceEnabled
        ) == .openRouter
        let local = language == .en && KokoroSpeech.available
        let clips: [Task<Data?, Never>?] = sentences.map {
            premium || local ? clipTask($0, selection: selection, local: local) : nil
        }
        await withTaskCancellationHandler {
            await finishFiller()
            guard !Task.isCancelled else { return }
            speaking = true
            defer {
                if generation == speechGeneration {
                    speaking = false
                    level = 0
                }
            }
            var paidFailed = false
            let lengths = sentences.map { Double(($0 as NSString).length) }
            let whole = max(lengths.reduce(0, +), 1)
            var said = 0.0
            var began: Date?
            for (index, sentence) in sentences.enumerated() {
                guard !Task.isCancelled else { return }
                if index == 0 { VoiceLatency.heard(answer: true) }
                let before = said
                let report: @MainActor (Double) -> Void = { fraction in
                    let start = began ?? Date()
                    began = start
                    progress?((before + fraction * lengths[index]) / whole, Date().timeIntervalSince(start))
                }
                said += lengths[index]
                if !paidFailed, let audio = await clips[index]?.value {
                    guard !Task.isCancelled else { return }
                    do {
                        try await speaker.play(
                            mp3: audio, muted: muted, spokenLength: (sentence as NSString).length
                        ) { fraction, _ in report(fraction) } onLevel: { [weak self] level in self?.level = level }
                        continue
                    } catch {
                        guard !Task.isCancelled else { return }
                    }
                }
                if clips[index] != nil { paidFailed = true }
                await speaker.speakLocally(sentence, locale: language.locale) { fraction, _ in
                    Task { @MainActor in report(fraction) }
                } onLevel: { [weak self] level in
                    Task { @MainActor in self?.level = level }
                }
            }
        } onCancel: {
            Task { @MainActor in speaker.stop() }
        }
    }

    /// Clips asked for before they are said: the first sentence of the next step, while this one plays.
    @ObservationIgnored private var preparedClips: [String: Task<Data?, Never>] = [:]

    private func clipTask(_ sentence: String, selection: SpeechVoicePlan.Selection, local: Bool = false) -> Task<Data?, Never> {
        if let ready = preparedClips.removeValue(forKey: sentence) { return ready }
        if local { return Task { await KokoroSpeech.shared.wav(sentence) } }
        return Task { [weak self] in await self?.fillerAudio(sentence, selection: selection) }
    }

    /// Asks for the first sentence of `text` in the paid voice now, so it is ready when its step
    /// comes. Nothing when the Mac voice speaks or the voice is muted.
    func prepareNarration(_ text: String) {
        let language = TutorLanguage.current
        let local = language == .en && KokoroSpeech.available
        guard !muted, local || (language == .pt && SpeechPlaybackPlan.engine(
            hasAPIKey: AIGateway.hasCredentials(), attemptFailed: false, premiumVoice: AppPreferences.standard.premiumVoiceEnabled
        ) == .openRouter) else { return }
        let selection = SpeechVoicePlan.selection(locale: language.locale, storedVoice: "", model: AISettings.speechModel)
        guard let first = NarrationSentences.split(SpokenText.forSpeech(text, model: selection.model)).first,
              preparedClips[first] == nil else { return }
        if preparedClips.count > 8 { preparedClips.removeAll() }
        preparedClips[first] = local
            ? Task { await KokoroSpeech.shared.wav(first) }
            : Task { [weak self] in await self?.fillerAudio(first, selection: selection) }
    }

    /// "Explica-me" on the steps: the opener at once, while the first step's first sentence is
    /// asked for. `narrate` waits for the opener to end.
    func beginReadout(firstStep text: String?, subject: String? = nil) {
        guard !muted else { return }
        VoiceLatency.begin()
        if let text { prepareNarration(text) }
        let language = TutorLanguage.current
        startOpener(VoiceTutorOpener.line(for: .explain, variant: fillerCount, language: language), language: language)
        fillerCount += 1
    }

    /// The paid voice's clip for a filler phrase: saved after the first time, so each of the
    /// few phrases is bought once.
    private func fillerAudio(_ text: String, selection: SpeechVoicePlan.Selection) async -> Data? {
        if let saved = SpeechAudioCache.cached(text: text, voice: selection.voice) { return saved }
        guard let hold = VoiceTutorSpend.reserve(text: text, model: selection.model) else { return nil }
        defer { VoiceTutorSpend.abandon(hold) }
        do {
            let voices = voices, key = KeychainStore.openRouterKey ?? ""
            let (synthesis, fresh) = try await SpeechAudioCache.audio(text: text, voice: selection.voice) {
                try await voices.synthesize(
                    text: text, model: selection.model, voiceID: selection.voice, apiKey: key, languageCode: selection.languageCode
                )
            }
            if fresh { VoiceTutorSpend.record(text: text, model: selection.model, hold: hold) }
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
            if let saved = SpeechAudioCache.cached(text: text, voice: selection.voice) {
                // Said before on this Mac: no request, no charge, and no character times (pauses pin the marks).
                synthesis = SpeechSynthesis(audio: saved, alignment: nil)
            } else if let shared = await SharedAnswerCache.lookupAudio(spoken: text, voice: selection.voice, language: language) {
                // Someone already bought this clip: no charge, and no character times (pauses pin the marks).
                SpeechAudioCache.store(shared, text: text, voice: selection.voice)
                synthesis = SpeechSynthesis(audio: shared, alignment: nil)
            } else {
                let voices = voices
                let (made, fresh) = try await SpeechAudioCache.audio(text: text, voice: selection.voice) {
                    try await voices.synthesize(
                        text: text, model: selection.model, voiceID: selection.voice, apiKey: key, languageCode: selection.languageCode
                    )
                }
                synthesis = made
                if fresh {
                    VoiceTutorSpend.record(text: text, model: selection.model, hold: hold)
                    let audio = synthesis.audio, voice = selection.voice
                    Task.detached(priority: .utility) {
                        await SharedAnswerCache.publishAudio(audio, spoken: text, voice: voice, language: language)
                    }
                }
            }
            VoiceMeter.standard.recordVoicedExplanation()
            try Task.checkCancellation()
            guard generation == speechGeneration else { return true }
            speaking = true
            VoiceLatency.heard(answer: true)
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

