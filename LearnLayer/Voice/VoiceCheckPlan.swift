//
//  VoiceCheckPlan.swift
//  LearnLayer
//

import Foundation

/// What `-voiceCheck` sends, and which marks have already lit up. No speech
/// and no network: the launch mode only prints and draws what this decides.
enum VoiceCheckPlan {
    /// A formula the sample turn can point at when no question is open.
    static let sampleQuestion = "x = x0 + v0*t"
    static let samplePage = "The position of the car is x = x0 + v0*t."
    static let sampleSubject = "Physics"

    struct Context: Equatable {
        var transcript: String
        var questionText: String
        var pageText: String
        var subject: String?
        var knownNeedsStrong: Bool?
    }

    /// Which speaker `-voiceEngine` asks for. Missing or unknown stays automatic:
    /// OpenRouter when that key exists, otherwise the Mac.
    enum Engine: Equatable {
        case mac
        case openRouter
        case automatic
    }

    static func voiceEngine(arguments: [String]) -> Engine {
        guard let index = arguments.firstIndex(of: "-voiceEngine"), index + 1 < arguments.count else { return .automatic }
        switch arguments[index + 1].lowercased() {
        case "mac", "macos", "system":
            return .mac
        case "openrouter", "elevenlabs":
            return .openRouter
        default:
            return .automatic
        }
    }

    /// The argument after `-voiceCheck`. A following flag is not a transcript.
    static func transcript(arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: "-voiceCheck"), index + 1 < arguments.count else { return nil }
        let value = arguments[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, !value.hasPrefix("-") else { return nil }
        return value
    }

    /// `-voiceCheckDir`, or `VoiceCheck` inside the temporary directory.
    static func outputDirectory(arguments: [String], temporaryDirectory: String) -> String {
        if let index = arguments.firstIndex(of: "-voiceCheckDir"), index + 1 < arguments.count {
            let path = arguments[index + 1]
            if !path.isEmpty, !path.hasPrefix("-") { return path }
        }
        let root = temporaryDirectory.hasSuffix("/") ? String(temporaryDirectory.dropLast()) : temporaryDirectory
        return root + "/VoiceCheck"
    }

    /// The open question, or the sample when the page and the question are both empty.
    static func context(
        transcript: String,
        question: String,
        page: String,
        subject: String?,
        knownNeedsStrong: Bool?,
        useSampleIfEmpty: Bool
    ) -> Context {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let page = page.trimmingCharacters(in: .whitespacesAndNewlines)
        if useSampleIfEmpty, question.isEmpty, page.isEmpty {
            return Context(
                transcript: transcript,
                questionText: sampleQuestion,
                pageText: samplePage,
                subject: sampleSubject,
                knownNeedsStrong: true
            )
        }
        return Context(
            transcript: transcript,
            questionText: question,
            pageText: page,
            subject: subject,
            knownNeedsStrong: knownNeedsStrong
        )
    }

    /// Marks whose phrase has just been reached. Ones already reported stay out.
    static func newlyStarted(
        cues: [SpeechCue],
        spokenLength: Int,
        fraction: Double,
        duration: Double,
        throughUTF16: Int?,
        already: Set<Int>
    ) -> [Int] {
        SpeechSync.started(
            cues: cues, fraction: fraction, duration: duration, spokenLength: spokenLength, throughUTF16: throughUTF16
        )
        .filter { !already.contains($0) }
    }

    /// The engine that spoke. Paid speech includes the HTTP status and the character cost.
    /// The Mac fallback has neither.
    static func engineLine(engine: String, model: String?, voice: String, httpStatus: Int?, cost: Double?) -> String {
        var parts = ["speech", "engine", engine]
        if let model, !model.isEmpty {
            parts.append("model")
            parts.append(model)
        }
        parts.append("voice")
        parts.append(voice)
        if let httpStatus {
            parts.append("http")
            parts.append(String(httpStatus))
        }
        if let cost {
            parts.append("cost")
            parts.append(String(format: "%.6f", cost))
        }
        return parts.joined(separator: " ")
    }

    /// The model text before `[[n]]` is removed, and how many of those tokens it contained.
    static func rawSpokenLine(markers: Int, text: String) -> String {
        "markers \(markers)\nspoken raw: \(text)"
    }

    static func trailingSilenceLine(seconds: Double) -> String {
        String(format: "trailing silence %.3f", seconds)
    }

    /// File length the range log was fitted to, silence included.
    static func audioLine(seconds: Double) -> String {
        String(format: "audio %.3f", seconds)
    }

    /// Last range time, the end of the audible samples, and the file length.
    static func rangeEndLine(seconds: Double, audio: Double, trailingSilence: Double) -> String {
        let silence = trailingSilence.isFinite && trailingSilence > 0 ? trailingSilence : 0
        let audible = max(0, audio - silence)
        return String(format: "range end %.3f audible %.3f audio %.3f", seconds, audible, audio)
    }

    static func speechStartLine() -> String { "speech start" }

    static func speechEndLine(seconds: Double) -> String {
        String(format: "speech end %.3f", seconds)
    }

    static func rangeLine(location: Int, length: Int, seconds: Double) -> String {
        String(format: "range %d %d %.3f", location, length, seconds)
    }

    static func highlightLine(index: Int, term: String, seconds: Double) -> String {
        String(format: "highlight %d %@ %.3f", index, term, seconds)
    }

    /// What the log names. A missing term is not the placeholder word "mark".
    static func highlightLabel(term: String?, anchor: String?, index: Int) -> String {
        if let term, !term.isEmpty { return term }
        if let anchor, !anchor.isEmpty { return anchor }
        return "segment \(index)"
    }

    /// LaTeX to draw under a stroke. A formula command wins. A one-line equation
    /// in the question is used when the reply never wrote one.
    static func backdropLatex(question: String, formulas: [String]) -> String? {
        if let written = formulas.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            return written
        }
        let line = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !line.contains("\n"), line.count < 160, line.contains("=") else { return nil }
        return line
            .replacingOccurrences(of: "*", with: " ")
            .replacingOccurrences(of: "x0", with: "x_{0}")
            .replacingOccurrences(of: "v0", with: "v_{0}")
    }
}
