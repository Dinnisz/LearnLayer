//
//  SpeechSync.swift
//  LearnLayer
//

import Foundation

/// One drawing, and when in the utterance it should light up.
nonisolated struct SpeechCue: Equatable, Sendable {
    var index: Int
    /// UTF-16 offsets into the text that was spoken. `end` is exclusive.
    var startUTF16: Int
    var endUTF16: Int
    /// Set only when a character clock was supplied. Playback uses the offsets.
    var startTime: Double?
    var endTime: Double?
}

/// Per UTF-16 unit of the spoken string. Built from the timestamps endpoint.
nonisolated struct SpeechAlignment: Equatable, Sendable {
    var startTimes: [Double]
    var endTimes: [Double]
}

/// Playback time when the audio file has no word marks. A reported duration wins.
/// Otherwise the utterance is about fourteen characters a second, so a mark in
/// the middle is not logged at time zero.
enum SpeechClock {
    static func duration(reported: Double, characters: Int) -> Double {
        if reported.isFinite, reported > 0.05 { return reported }
        return max(0.4, Double(max(characters, 1)) / 14)
    }

    static func fraction(elapsed: Double, duration: Double) -> Double {
        guard duration > 0, elapsed.isFinite else { return 0 }
        return min(1, max(0, elapsed / duration))
    }

    /// How many UTF-16 units have been spoken at `fraction` of the utterance.
    static func utf16End(spokenLength: Int, fraction: Double) -> Int {
        let fraction = min(1, max(0, fraction.isFinite ? fraction : 0))
        let length = max(spokenLength, 0)
        return min(length, Int((fraction * Double(length)).rounded(.down)))
    }

    /// The span spoken since `previous`. A zero fraction has length zero.
    static func range(spokenLength: Int, fraction: Double, previous: Int) -> NSRange {
        let end = utf16End(spokenLength: spokenLength, fraction: fraction)
        let start = min(max(previous, 0), end)
        return NSRange(location: start, length: end - start)
    }
}

/// When each mark is spoken. A character clock wins when one was given.
/// OpenRouter speech has none, so a mark lights when playback time reaches
/// that mark's share of the utterance (its UTF-16 span over the whole string).
/// The Mac voice uses the range `AVSpeechSynthesizer` is about to say.
nonisolated enum SpeechSync {
    static func schedule(
        spoken: String,
        marks: [(segment: Int?, anchor: String?)],
        alignment: SpeechAlignment?
    ) -> [SpeechCue] {
        let ns = spoken as NSString
        let length = ns.length
        let sentences = segmentRanges(in: spoken)
        let timed = alignment.flatMap { $0.startTimes.count == length && $0.endTimes.count == length ? $0 : nil }
        let count = max(marks.count, 1)
        return marks.enumerated().map { index, mark in
            let range = locate(mark, index: index, count: marks.count, length: length, sentences: sentences, in: spoken)
            let start = min(range.location, max(0, length))
            let end = min(max(range.location + range.length, start + (length == 0 ? 0 : 1)), max(length, start))
            var cue = SpeechCue(index: index, startUTF16: start, endUTF16: end, startTime: nil, endTime: nil)
            if let timed, start < timed.startTimes.count, end > start {
                cue.startTime = timed.startTimes[start]
                cue.endTime = timed.endTimes[min(end, timed.endTimes.count) - 1]
            } else if marks.count > 0, mark.segment == nil, mark.anchor == nil, length > 0 {
                // No anchor: spread the marks across the utterance in order.
                let slice = length / count
                cue.startUTF16 = min(index * slice, length)
                cue.endUTF16 = min(index == count - 1 ? length : (index + 1) * slice, length)
            }
            return cue
        }
    }

    /// Marks whose moment has started and not yet faded.
    /// `throughUTF16` is the end of the range the Mac voice is about to say.
    /// Without it, `fraction` of `duration` is the clock (player time, or an estimate).
    static func active(
        cues: [SpeechCue],
        fraction: Double,
        duration: Double,
        spokenLength: Int,
        throughUTF16: Int?,
        holdSeconds: Double = 0.6,
        holdCharacters: Int = 12
    ) -> [Int] {
        let fraction = min(1, max(0, fraction.isFinite ? fraction : 0))
        let length = max(spokenLength, 1)
        return cues.filter { cue in
            if let through = throughUTF16 {
                return through >= cue.startUTF16 && through <= cue.endUTF16 + holdCharacters
            }
            let start = cue.startTime ?? Double(cue.startUTF16) / Double(length) * max(duration, 0)
            let end = cue.endTime ?? Double(cue.endUTF16) / Double(length) * max(duration, 0)
            let time = cue.startTime == nil ? fraction * max(duration, 0) : fraction * max(duration, 0)
            let clock = time
            return clock >= start && clock <= end + holdSeconds
        }
        .sorted { $0.startUTF16 < $1.startUTF16 }
        .map(\.index)
    }

    /// Marks that have already been reached, including ones that have faded.
    static func started(
        cues: [SpeechCue],
        fraction: Double,
        duration: Double,
        spokenLength: Int,
        throughUTF16: Int?
    ) -> [Int] {
        let fraction = min(1, max(0, fraction.isFinite ? fraction : 0))
        let length = max(spokenLength, 1)
        return cues.filter { cue in
            if let through = throughUTF16 { return through >= cue.startUTF16 }
            let start = cue.startTime ?? Double(cue.startUTF16) / Double(length) * max(duration, 0)
            return fraction * max(duration, 0) >= start
        }
        .map(\.index)
    }

    /// Character times from the timestamps payload, mapped onto `spoken`.
    /// Nil when the characters are not that string.
    static func alignment(characters: [String], starts: [Double], ends: [Double], spoken: String) -> SpeechAlignment? {
        guard characters.count == starts.count, characters.count == ends.count, !characters.isEmpty else { return nil }
        var startTimes: [Double] = []
        var endTimes: [Double] = []
        for index in characters.indices {
            let units = max(1, (characters[index] as NSString).length)
            guard starts[index].isFinite, ends[index].isFinite else { return nil }
            for _ in 0..<units {
                startTimes.append(starts[index])
                endTimes.append(ends[index])
            }
        }
        guard startTimes.count == (spoken as NSString).length else { return nil }
        return SpeechAlignment(startTimes: startTimes, endTimes: endTimes)
    }

    /// `audio_base64` plus alignment, when the body is the timestamps JSON.
    static func decodeTimestamps(_ data: Data, spoken: String) -> (audio: Data, alignment: SpeechAlignment?)? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let encoded = object["audio_base64"] as? String,
              let audio = Data(base64Encoded: encoded), !audio.isEmpty else { return nil }
        let alignment = (object["alignment"] as? [String: Any]).flatMap { piece -> SpeechAlignment? in
            guard let characters = piece["characters"] as? [String],
                  let starts = numbers(piece["character_start_times_seconds"]),
                  let ends = numbers(piece["character_end_times_seconds"]) else { return nil }
            return self.alignment(characters: characters, starts: starts, ends: ends, spoken: spoken)
        }
        return (audio, alignment)
    }

    static func segmentRanges(in spoken: String) -> [NSRange] {
        let ns = spoken as NSString
        var ranges: [NSRange] = []
        var start = 0
        var index = 0
        while index < ns.length {
            let unit = ns.character(at: index)
            if unit == 46 || unit == 33 || unit == 63 || unit == 0x3002 || unit == 10 {
                let end = index + 1
                if end > start { ranges.append(NSRange(location: start, length: end - start)) }
                start = end
                while start < ns.length {
                    let scalar = UnicodeScalar(ns.character(at: start)) ?? UnicodeScalar(32)!
                    if !CharacterSet.whitespacesAndNewlines.contains(scalar) { break }
                    start += 1
                }
                index = start
                continue
            }
            index += 1
        }
        if start < ns.length {
            ranges.append(NSRange(location: start, length: ns.length - start))
        }
        return ranges.filter { $0.length > 0 }
    }

    /// A whole word or phrase. "a" does not match inside "acceleration".
    static func wordRange(of term: String, in text: String) -> NSRange? {
        let needle = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return nil }
        let pattern = "(?i)(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: needle) + "(?![\\p{L}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.firstMatch(in: text, range: range)?.range
    }

    private static func locate(
        _ mark: (segment: Int?, anchor: String?),
        index: Int,
        count: Int,
        length: Int,
        sentences: [NSRange],
        in spoken: String
    ) -> NSRange {
        if let anchor = mark.anchor, let found = wordRange(of: anchor, in: spoken) { return found }
        if let segment = mark.segment, sentences.indices.contains(segment) { return sentences[segment] }
        guard length > 0, count > 0 else { return NSRange(location: 0, length: 0) }
        let slice = length / count
        let start = min(index * slice, length)
        let end = index == count - 1 ? length : min((index + 1) * slice, length)
        return NSRange(location: start, length: max(0, end - start))
    }

    private static func numbers(_ value: Any?) -> [Double]? {
        guard let values = value as? [Any] else { return nil }
        var numbers: [Double] = []
        for item in values {
            if let number = item as? Double { numbers.append(number) }
            else if let number = item as? Int { numbers.append(Double(number)) }
            else if let number = item as? NSNumber { numbers.append(number.doubleValue) }
            else { return nil }
        }
        return numbers
    }
}
