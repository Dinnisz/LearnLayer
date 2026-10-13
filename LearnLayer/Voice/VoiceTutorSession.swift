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

    private(set) var phase: VoiceTutorPhase = .idle
    private(set) var partial = ""
    private(set) var reply: VoiceTutorReply?
    private(set) var revealed = 0
    private(set) var muted = false
    private(set) var notice: String?
    private(set) var errorMessage: String?
    private(set) var holdingTalk = false
    private(set) var speaking = false

    @ObservationIgnored private let listener = OnDeviceListener()
    @ObservationIgnored private let speaker = TutorSpeaker()
    @ObservationIgnored private let voices = ElevenLabsClient()
    @ObservationIgnored private var turn: Task<Void, Never>?
    /// Bumps when a new listen starts, so a cancelled utterance cannot clear the next one.
    @ObservationIgnored private var speechGeneration = 0

    var isSpeaking: Bool { phase == .presenting && speaker.isPlaying }

    func toggleFromButton() {
        switch phase {
        case .listening:
            endListeningAndRespond()
        case .idle, .failed, .thinking, .presenting:
            beginListening()
        }
    }

    /// Hold Option-M. A key repeat does nothing. Releasing sends the question.
    func handleTalkKey(down: Bool, isRepeat: Bool) -> Bool {
        guard reader?.hasDocument == true else { return false }
        if down {
            if isRepeat || holdingTalk { return true }
            if phase == .listening { return true }
            holdingTalk = true
            beginListening()
            return true
        }
        guard holdingTalk else { return false }
        holdingTalk = false
        endListeningAndRespond()
        return true
    }

    /// True when a turn was open and is now closed.
    func dismissFromEscape() -> Bool {
        guard phase != .idle else { return false }
        dismiss()
        return true
    }

    func dismiss() {
        holdingTalk = false
        turn?.cancel()
        turn = nil
        speaker.stop()
        speaking = false
        listener.invalidate()
        Task { _ = await listener.stop() }
        partial = ""
        reply = nil
        revealed = 0
        muted = false
        notice = nil
        errorMessage = nil
        phase = .idle
    }

    func toggleMute() {
        muted.toggle()
        speaker.setMuted(muted)
    }

    func skip() {
        speaker.stop()
        speaking = false
        if let reply { revealed = reply.drawing.count }
        notice = nil
    }

    private func beginListening() {
        guard reader?.hasDocument == true else { return }
        speechGeneration += 1
        turn?.cancel()
        speaker.stop()
        speaking = false
        partial = ""
        reply = nil
        revealed = 0
        muted = false
        notice = nil
        errorMessage = nil
        phase = .listening
        turn = Task { [weak self] in
            guard let self else { return }
            _ = await self.listener.stop()
            guard !Task.isCancelled, self.phase == .listening else { return }
            do {
                try await self.listener.start { [weak self] text in
                    self?.partial = text
                }
            } catch {
                guard !Task.isCancelled, self.phase == .listening else { return }
                self.fail(error)
            }
        }
    }

    private func endListeningAndRespond() {
        guard phase == .listening else { return }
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
            fail(VoiceTutorFailure.emptyTranscript)
            return
        }
        phase = .thinking
        do {
            let reply = try await VoiceTutorProvider.reply(for: context(transcript: trimmed))
            try Task.checkCancellation()
            self.reply = reply
            revealed = VoiceTutorReply.revealedCount(commandCount: reply.drawing.count, fraction: 0)
            phase = .presenting
            await speak(reply)
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            fail(error)
        }
    }

    private func speak(_ reply: VoiceTutorReply) async {
        let generation = speechGeneration
        let text = SpokenText.forSpeech(reply.spoken)
        guard !text.isEmpty else {
            revealed = reply.drawing.count
            return
        }
        let voiceID = AISettings.elevenLabsVoiceID
        let hasKey = KeychainStore.hasElevenLabsKey
        var played = false
        if SpeechPlaybackPlan.engine(hasAPIKey: hasKey, voiceID: voiceID, attemptFailed: false) == .elevenLabs {
            played = await speakWithElevenLabs(text, voiceID: voiceID, generation: generation)
        }
        guard !Task.isCancelled, generation == speechGeneration else { return }
        if !played {
            if notice == nil, hasKey {
                notice = String(localized: "The paid voice isn’t available, so this Mac is speaking.")
            }
            speaking = true
            await speaker.speakLocally(text) { [weak self] fraction in
                Task { @MainActor in self?.noteFraction(fraction) }
            }
            guard generation == speechGeneration else { return }
            speaking = false
        }
        guard !Task.isCancelled, generation == speechGeneration else { return }
        revealed = reply.drawing.count
    }

    /// True when the paid voice played. A request that fails before audio comes back is not billed.
    private func speakWithElevenLabs(_ text: String, voiceID: String, generation: Int) async -> Bool {
        #if DEBUG
        guard let hold = VoiceTutorSpend.reserve(text: text) else {
            notice = String(localized: "The cost cap would be passed by the paid voice, so this Mac is speaking.")
            return false
        }
        defer { VoiceTutorSpend.abandon(hold) }
        #endif
        do {
            let key = KeychainStore.elevenLabsKey ?? ""
            let data = try await voices.synthesize(text: text, voiceID: voiceID, apiKey: key)
            #if DEBUG
            VoiceTutorSpend.record(text: text, hold: hold)
            #endif
            try Task.checkCancellation()
            guard generation == speechGeneration else { return true }
            speaking = true
            try await speaker.play(mp3: data, muted: muted) { [weak self] fraction in
                Task { @MainActor in self?.noteFraction(fraction) }
            }
            if speechGeneration == generation { speaking = false }
            return true
        } catch is CancellationError {
            speaking = false
            return true
        } catch {
            speaking = false
            #if DEBUG
            print("Paid voice fell back to the Mac: \(error.localizedDescription)")
            #endif
            return false
        }
    }

    private func noteFraction(_ fraction: Double) {
        guard let reply else { return }
        let count = VoiceTutorReply.revealedCount(commandCount: reply.drawing.count, fraction: fraction)
        if count > revealed { revealed = count }
    }

    private func fail(_ error: Error) {
        speaker.stop()
        speaking = false
        errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        if errorMessage?.isEmpty != false {
            errorMessage = String(localized: "The tutor’s reply couldn’t be read. Try again.")
        }
        phase = .failed
    }

    private func context(transcript: String) -> VoiceTutorContext {
        let question = reader?.question?.session as? QuestionSession
        let equation = reader?.explanation?.equation
        var questionText = question?.question.groupText ?? ""
        if questionText.isEmpty, let equation {
            questionText = equation.text
            if !equation.context.isEmpty { questionText += "\n" + equation.context }
        }
        var page = reader?.pdfView?.currentPage?.string ?? ""
        if let selection = reader?.pdfView?.currentSelection?.string, !selection.isEmpty {
            page = selection + "\n" + page
        }
        return VoiceTutorContext(
            transcript: transcript,
            questionText: questionText,
            pageText: page,
            subject: question?.routeSubject ?? StudyStore.shared.currentSubject,
            knownNeedsStrong: question.map { $0.route == .strong }
        )
    }
}

enum VoiceTutorPhase: Equatable {
    case idle
    case listening
    case thinking
    case presenting
    case failed
}
