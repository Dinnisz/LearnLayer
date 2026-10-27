//
//  VoiceTutorStream.swift
//  LearnLayer
//

import Foundation
import os

/// Reads a voice reply while it streams, so the voice starts on the first finished sentence
/// of "spoken" instead of waiting for the whole JSON.
nonisolated enum VoiceTutorStream {
    /// `content` cut right after the last finished sentence of "spoken", that string closed:
    /// a JSON prefix `VoiceTutorReply.decode` can read. Nil while no sentence is finished.
    /// A cut never falls inside an escape or a `[[n]]` marker, so a marker split across
    /// chunks waits for its other half. When "spoken" is closed the whole string is kept.
    static func readyPrefix(_ content: String) -> String? {
        let chars = Array(content.utf16)
        guard let open = spokenValueStart(chars) else { return nil }
        var index = open
        var escaped = false
        var lastCut: Int?
        while index < chars.count {
            let c = chars[index]
            if escaped {
                escaped = false
                index += 1
                continue
            }
            if c == 0x5C { // backslash
                escaped = true
                index += 1
                continue
            }
            if c == 0x22 { // closing quote: the whole of "spoken" is in
                return String(decoding: chars[0...index], as: UTF16.self)
            }
            if isTerminator(c), index + 1 < chars.count, chars[index + 1] == 0x20,
               !insideMarker(chars, from: open, to: index + 1) {
                lastCut = index + 1
            }
            index += 1
        }
        guard let lastCut else { return nil }
        return String(decoding: chars[0..<lastCut], as: UTF16.self) + "\""
    }

    /// The reply readable from `content` so far: its finished sentences and whatever marks have
    /// arrived. Nil while nothing can be said yet.
    static func partialReply(_ content: String) -> VoiceTutorReply? {
        guard let prefix = readyPrefix(content), let closed = PartialJSON.repaired(prefix) else { return nil }
        return try? VoiceTutorReply.decode(from: closed)
    }

    private static func isTerminator(_ c: UInt16) -> Bool {
        c == 0x2E || c == 0x21 || c == 0x3F || c == 0x2026 || c == 0x3A || c == 0x3B // . ! ? … : ;
    }

    /// True when an `[[` before `end` has no `]]` yet.
    private static func insideMarker(_ chars: [UInt16], from start: Int, to end: Int) -> Bool {
        var open = false
        var i = start
        while i + 1 < end {
            if chars[i] == 0x5B, chars[i + 1] == 0x5B { open = true; i += 2; continue }
            if chars[i] == 0x5D, chars[i + 1] == 0x5D { open = false; i += 2; continue }
            i += 1
        }
        if end - 1 >= start, chars[end - 1] == 0x5B { return true }
        return open
    }

    /// The index just after the opening quote of the "spoken" value.
    private static func spokenValueStart(_ chars: [UInt16]) -> Int? {
        let key = Array("\"spoken\"".utf16)
        guard chars.count > key.count else { return nil }
        var i = 0
        while i + key.count <= chars.count {
            if Array(chars[i..<(i + key.count)]) == key {
                var j = i + key.count
                while j < chars.count, isSpace(chars[j]) { j += 1 }
                guard j < chars.count, chars[j] == 0x3A else { i += 1; continue }
                j += 1
                while j < chars.count, isSpace(chars[j]) { j += 1 }
                guard j < chars.count, chars[j] == 0x22 else { return nil }
                return j + 1
            }
            i += 1
        }
        return nil
    }

    private static func isSpace(_ c: UInt16) -> Bool { c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09 }
}

/// Turns a streaming reply into the pieces of speech to say, in order. Each piece is the text of
/// `reply.spoken` that finished since the last one, and where it starts in it, so the marks of the
/// whole reply light on the right words.
nonisolated final class VoiceTutorStreamFeed {
    struct Segment: Equatable, Sendable {
        var text: String
        /// UTF-16 offset of `text` in the reply's `spoken`.
        var startUTF16: Int
    }

    /// False when the app already said its own opener: the model's opening is dropped.
    let keepOpening: Bool
    private(set) var spokenSoFar = ""
    /// The reply as far as it has been read, marks included.
    private(set) var partial: VoiceTutorReply?
    /// Stops reading the stream when a later call (a retry, a continuation) restarts the JSON.
    private var diverged = false

    init(keepOpening: Bool) { self.keepOpening = keepOpening }

    /// The text that finished since the last call, or nil.
    func feed(_ content: String) -> Segment? {
        guard !diverged, var reply = VoiceTutorStream.partialReply(content) else { return nil }
        if !keepOpening { reply.opening = nil }
        reply = reply.speakingTheOpening()
        return advance(to: reply, final: false)
    }

    /// What is left to say once the whole reply is in. Nil when it was all said, or when the
    /// final text no longer starts with what was said (the rest is then not spoken).
    func finish(_ reply: VoiceTutorReply) -> Segment? {
        diverged = false
        return advance(to: reply, final: true)
    }

    private func advance(to reply: VoiceTutorReply, final: Bool) -> Segment? {
        let spoken = reply.spoken
        guard spoken.hasPrefix(spokenSoFar) else {
            diverged = true
            if final { partial = reply }
            return nil
        }
        partial = reply
        let start = (spokenSoFar as NSString).length
        let rest = (spoken as NSString).substring(from: start)
        guard rest.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        spokenSoFar = spoken
        return Segment(text: rest, startUTF16: start)
    }
}

/// Time from sending a voice turn to the first sound, logged, and kept for the debug overlay.
@MainActor
enum VoiceLatency {
    private static let log = Logger(subsystem: "LearnLayer", category: "VoiceLatency")
    /// Seconds to the first sound of the last turn (the opener when one played).
    private(set) static var lastFirstAudio: Double?
    /// Seconds to the first words of the answer itself.
    private(set) static var lastFirstAnswer: Double?
    private static var startedAt: Double?

    static func begin(now: Double = Date.timeIntervalSinceReferenceDate) {
        startedAt = now
        lastFirstAudio = nil
        lastFirstAnswer = nil
    }

    static func heard(answer: Bool, now: Double = Date.timeIntervalSinceReferenceDate) {
        guard let startedAt else { return }
        let elapsed = now - startedAt
        if lastFirstAudio == nil {
            lastFirstAudio = elapsed
            log.notice("time-to-first-audio \(elapsed, format: .fixed(precision: 3), privacy: .public)s")
        }
        if answer, lastFirstAnswer == nil {
            lastFirstAnswer = elapsed
            log.notice("time-to-first-answer-audio \(elapsed, format: .fixed(precision: 3), privacy: .public)s")
            #if DEBUG
            print(String(format: "VoiceLatency: first audio %.3fs, first answer %.3fs", lastFirstAudio ?? elapsed, elapsed))
            #endif
        }
    }
}

/// A step's narration cut into sentences, so the first can be said while the rest are made.
/// A piece of a few characters ("1.") stays with the sentence after it.
nonisolated enum NarrationSentences {
    static let shortest = 12

    static func split(_ text: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        let chars = Array(text)
        for (index, c) in chars.enumerated() {
            current.append(c)
            let ends = ".!?…".contains(c) && (index + 1 == chars.count || chars[index + 1] == " ")
            if ends {
                let piece = current.trimmingCharacters(in: .whitespaces)
                if piece.count >= shortest {
                    pieces.append(piece)
                    current = ""
                }
            }
        }
        let rest = current.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty {
            if rest.count < shortest, let last = pieces.popLast() { pieces.append(last + " " + rest) } else { pieces.append(rest) }
        }
        return pieces
    }
}
