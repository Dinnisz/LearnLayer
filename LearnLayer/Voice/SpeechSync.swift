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

/// `[[n]]` in the spoken text, immediately before the word drawing item n means.
/// The brackets survive Markdown cleanup. They are cut out before the audio is made,
/// and the offset is where that word starts in the text that is actually spoken.
enum SpeechMarkers {
    static func extract(_ spoken: String) -> (spoken: String, offsets: [Int: Int], count: Int) {
        guard let regex = try? NSRegularExpression(pattern: #"\[\[\s*(\d+)\s*\]\]\s*"#) else {
            return (spoken, [:], 0)
        }
        let ns = spoken as NSString
        let matches = regex.matches(in: spoken, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return (spoken, [:], 0) }
        var offsets: [Int: Int] = [:]
        let result = NSMutableString(capacity: ns.length)
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                result.append(ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor)))
            }
            if match.numberOfRanges > 1, offsets[index(ns, match)] == nil {
                offsets[index(ns, match)] = result.length
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length { result.append(ns.substring(from: cursor)) }
        return (result as String, offsets, matches.count)
    }

    private static func index(_ ns: NSString, _ match: NSTextCheckingResult) -> Int {
        Int(ns.substring(with: match.range(at: 1))) ?? -1
    }
}

/// Playback time when the audio file has no word marks. A decoded file length
/// wins. The player often reports a shorter one, so each range is scaled by
/// that ratio and still reaches the end of the audio.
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

    /// Seconds of an MP3, from its frames. Nil when the bytes are not MP3.
    /// `AVAudioPlayer` often reports a shorter length, so the clock uses this
    /// when it is the longer one.
    static func mediaDuration(of data: Data) -> Double? {
        let bytes = [UInt8](data)
        guard bytes.count > 4 else { return nil }
        var index = 0
        if bytes.count > 10, bytes[0] == 0x49, bytes[1] == 0x44, bytes[2] == 0x33 {
            let size = (Int(bytes[6] & 0x7F) << 21) | (Int(bytes[7] & 0x7F) << 14)
                | (Int(bytes[8] & 0x7F) << 7) | Int(bytes[9] & 0x7F)
            index = min(bytes.count, 10 + size)
        }
        var duration = 0.0
        var frames = 0
        while index + 4 <= bytes.count, frames < 200_000 {
            guard let frame = mpegFrame(bytes, at: index) else {
                index += 1
                continue
            }
            if index + frame.size > bytes.count { break }
            duration += frame.seconds
            index += frame.size
            frames += 1
        }
        guard frames > 0, duration.isFinite, duration > 0 else { return nil }
        return duration
    }

    /// The clock the highlight log uses. The span is the longest of the player,
    /// the MP3 frame walk, and the decoded file, so a short header cannot end
    /// the log early. Trailing silence stays inside that span. Player time is
    /// the fraction when the player has a duration. Without any of those, the
    /// longer of the player and the frame walk is the span.
    static func playbackClock(
        reported: Double, media: Double, decoded: Double = 0,
        elapsed: Double, characters: Int, finished: Bool
    ) -> (fraction: Double, duration: Double) {
        let elapsed = max(0, elapsed.isFinite ? elapsed : 0)
        let decodedDuration = positive(decoded)
        let reportedDuration = positive(reported)
        let mediaDuration = positive(media)
        if decodedDuration > 0 {
            let timeline = max(decodedDuration, mediaDuration, reportedDuration)
            let source = reportedDuration > 0 ? reportedDuration : timeline
            if finished { return (1, max(timeline, elapsed)) }
            let fraction = source > 0 ? min(1, elapsed / source) : 0
            return (fraction, timeline)
        }
        var duration = [reportedDuration, mediaDuration].max() ?? max(0.4, Double(max(characters, 1)) / 14.0)
        if finished {
            duration = max(duration, elapsed)
            return (1, duration)
        }
        let fraction = duration > 0 ? min(1, elapsed / duration) : 0
        return (fraction, duration)
    }

    /// Stretch logged range times so the last one lands on `duration`.
    /// A last range already within 0.3s of that end is left as it is.
    /// `duration` includes any quiet tail; the clock does not stop on the last audible sample.
    static func scale(_ seconds: [Double], to duration: Double) -> [Double] {
        guard duration.isFinite, duration > 0.05, let last = seconds.max(), last > 0.05 else { return seconds }
        guard duration - last > 0.3 else { return seconds }
        let factor = duration / last
        return seconds.map { $0 * factor }
    }

    /// Seconds of quiet at the end of a decoded buffer. The file length still
    /// includes this tail; the clock must not stop at the last audible sample.
    static func trailingSilence(_ samples: [Float], sampleRate: Double, threshold: Float = 0.01) -> Double {
        guard sampleRate > 0, !samples.isEmpty else { return 0 }
        var end = samples.count
        while end > 0, abs(samples[end - 1]) < threshold {
            end -= 1
        }
        return Double(samples.count - end) / sampleRate
    }

    /// Character times stretched so the last one ends at `duration`.
    /// Alignment that already matches the file is left as it is.
    static func fit(_ alignment: SpeechAlignment, to duration: Double) -> SpeechAlignment {
        guard duration > 0.05, let last = alignment.endTimes.last, last > 0.05 else { return alignment }
        let scale = duration / last
        guard abs(scale - 1) > 0.005 else { return alignment }
        return SpeechAlignment(
            startTimes: alignment.startTimes.map { $0 * scale },
            endTimes: alignment.endTimes.map { $0 * scale }
        )
    }

    private static func positive(_ value: Double) -> Double {
        value.isFinite && value > 0.05 ? value : 0
    }

    private static func mpegFrame(_ bytes: [UInt8], at index: Int) -> (size: Int, seconds: Double)? {
        guard index + 4 <= bytes.count, bytes[index] == 0xFF, bytes[index + 1] & 0xE0 == 0xE0 else { return nil }
        let version = (bytes[index + 1] >> 3) & 0x03
        let layer = (bytes[index + 1] >> 1) & 0x03
        let bitrateIndex = Int((bytes[index + 2] >> 4) & 0x0F)
        let sampleIndex = Int((bytes[index + 2] >> 2) & 0x03)
        let padding = Int((bytes[index + 2] >> 1) & 0x01)
        guard version != 1, layer != 0, bitrateIndex != 0, bitrateIndex != 15, sampleIndex != 3 else { return nil }
        let sampleRates = [44100, 48000, 32000]
        let sampleRate: Int
        switch version {
        case 3: sampleRate = sampleRates[sampleIndex]
        case 2: sampleRate = sampleRates[sampleIndex] / 2
        default: sampleRate = sampleRates[sampleIndex] / 4
        }
        let bitrate = mpegBitrate(version: version, layer: layer, index: bitrateIndex)
        guard let bitrate, sampleRate > 0 else { return nil }
        let bits = bitrate * 1000
        let size: Int
        let samples: Double
        if layer == 3 {
            size = (12 * bits / sampleRate + padding) * 4
            samples = 384
        } else if layer == 1, version != 3 {
            size = 72 * bits / sampleRate + padding
            samples = 576
        } else {
            size = 144 * bits / sampleRate + padding
            samples = 1152
        }
        guard size >= 24, size <= 8_192 else { return nil }
        return (size, samples / Double(sampleRate))
    }

    private static func mpegBitrate(version: UInt8, layer: UInt8, index: Int) -> Int? {
        let mpeg1Layer3 = [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0]
        let mpeg1Layer2 = [0, 32, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 384, 0]
        let mpeg1Layer1 = [0, 32, 64, 96, 128, 160, 192, 224, 256, 288, 320, 352, 384, 416, 448, 0]
        let mpeg2Layer3 = [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0]
        let table: [Int]
        if version == 3 {
            switch layer {
            case 1: table = mpeg1Layer3
            case 2: table = mpeg1Layer2
            default: table = mpeg1Layer1
            }
        } else if layer == 3 {
            table = mpeg1Layer1
        } else {
            table = mpeg2Layer3
        }
        let rate = table[index]
        return rate == 0 ? nil : rate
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
        schedule(
            spoken: spoken,
            marks: marks.map { (segment: $0.segment, anchor: $0.anchor, term: nil) },
            alignment: alignment
        )
    }

    static func schedule(
        spoken: String,
        marks: [(segment: Int?, anchor: String?, term: String?)],
        alignment: SpeechAlignment?
    ) -> [SpeechCue] {
        schedule(
            spoken: spoken,
            marks: marks.map { (segment: $0.segment, anchor: $0.anchor, term: $0.term, mention: nil) },
            alignment: alignment
        )
    }

    static func schedule(
        spoken: String,
        marks: [(segment: Int?, anchor: String?, term: String?, mention: Int?)],
        alignment: SpeechAlignment?
    ) -> [SpeechCue] {
        let ns = spoken as NSString
        let length = ns.length
        let sentences = segmentRanges(in: spoken)
        let timed = alignment.flatMap { $0.startTimes.count == length && $0.endTimes.count == length ? $0 : nil }
        let count = max(marks.count, 1)
        return marks.enumerated().map { index, mark in
            let range: NSRange
            if let at = mark.mention, at >= 0, at <= length {
                let start = min(at, length)
                let end = wordEnd(from: start, in: ns)
                range = NSRange(location: start, length: max(0, end - start))
            } else {
                range = mention(segment: mark.segment, anchor: mark.anchor, term: mark.term, in: spoken)
                    ?? locate((mark.segment, mark.anchor), index: index, count: marks.count, length: length, sentences: sentences, in: spoken)
            }
            let start = min(range.location, max(0, length))
            let end = min(max(range.location + range.length, start + (length == 0 ? 0 : 1)), max(length, start))
            var cue = SpeechCue(index: index, startUTF16: start, endUTF16: end, startTime: nil, endTime: nil)
            if let timed, start < timed.startTimes.count, end > start {
                cue.startTime = timed.startTimes[start]
                cue.endTime = timed.endTimes[min(end, timed.endTimes.count) - 1]
            } else if marks.count > 0, mark.segment == nil, mark.anchor == nil, mark.term == nil, mark.mention == nil, length > 0 {
                // No anchor: spread the marks across the utterance in order.
                let slice = length / count
                cue.startUTF16 = min(index * slice, length)
                cue.endUTF16 = min(index == count - 1 ? length : (index + 1) * slice, length)
            }
            return cue
        }
    }

    /// The end of the word that starts at `start`, or one unit when it is not a letter.
    private static func wordEnd(from start: Int, in ns: NSString) -> Int {
        var index = start
        while index < ns.length {
            guard let scalar = UnicodeScalar(ns.character(at: index)) else { break }
            if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) || scalar == "_" {
                index += 1
                continue
            }
            break
        }
        if index == start, start < ns.length { return start + 1 }
        return index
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
        let alignment = alignmentObject(object["alignment"], spoken: spoken)
            ?? alignmentObject(object["normalized_alignment"], spoken: spoken)
        return (audio, alignment)
    }

    private static func alignmentObject(_ value: Any?, spoken: String) -> SpeechAlignment? {
        guard let piece = value as? [String: Any],
              let characters = piece["characters"] as? [String],
              let starts = numbers(piece["character_start_times_seconds"]),
              let ends = numbers(piece["character_end_times_seconds"]) else { return nil }
        return alignment(characters: characters, starts: starts, ends: ends, spoken: spoken)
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

    /// The word that starts at a marker offset. Accented letters stay in the word.
    static func word(at utf16: Int, in spoken: String) -> String? {
        let ns = spoken as NSString
        guard utf16 >= 0, utf16 < ns.length else { return nil }
        let end = wordEnd(from: utf16, in: ns)
        guard end > utf16 else { return nil }
        return ns.substring(with: NSRange(location: utf16, length: end - utf16))
    }

    /// A whole word or phrase. "a" does not match inside "acceleration".
    static func wordRange(of term: String, in text: String) -> NSRange? {
        wordRanges(of: term, in: text).first
    }

    /// Every whole-word match, in order. The first one is often an article.
    static func wordRanges(of term: String, in text: String) -> [NSRange] {
        let needle = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        let pattern = "(?i)(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: needle) + "(?![\\p{L}\\p{N}])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(location: 0, length: (text as NSString).length)
        return regex.matches(in: text, range: range).map(\.range)
    }

    /// Where a symbol is spoken. A longer anchor wins, and inside it the symbol
    /// itself. A bare token that occurs more than once is not the first copy:
    /// a leading article is followed by a longer word, while the named symbol
    /// is followed by punctuation or a short word ("a é", "a is", "a.").
    static func mention(segment: Int?, anchor: String?, term: String?, in spoken: String) -> NSRange? {
        let sentences = segmentRanges(in: spoken)
        let window = segment.flatMap { sentences.indices.contains($0) ? sentences[$0] : nil }
        let anchor = anchor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let term = term?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let phrase = anchor.contains(where: \.isWhitespace) ? anchor : ""
        if !phrase.isEmpty, let found = pick(wordRanges(of: phrase, in: spoken), inside: window) {
            if term.isEmpty || term.compare(phrase, options: .caseInsensitive) == .orderedSame {
                return found
            }
            let inner = wordRanges(of: term, in: spoken).filter { contains($0, in: found) }
            if let symbol = pickNamed(inner, in: spoken) { return symbol }
            if inner.count == 1, pickNamed(wordRanges(of: term, in: spoken), in: spoken) == nil {
                return inner[0]
            }
        }
        let token = !term.isEmpty ? term : anchor
        guard !token.isEmpty else { return window }
        var hits = wordRanges(of: token, in: spoken)
        if let window {
            let inside = hits.filter { contains($0, in: window) }
            if !inside.isEmpty { hits = inside }
        }
        if hits.count == 1 { return hits[0] }
        if hits.count > 1 { return pickNamed(hits, in: spoken) ?? hits.last }
        return window
    }

    /// True when this match is the symbol being named, not a determiner in front of a longer word.
    static func isNamedSymbol(_ range: NSRange, in spoken: String) -> Bool {
        let ns = spoken as NSString
        var index = NSMaxRange(range)
        while index < ns.length {
            guard let scalar = UnicodeScalar(ns.character(at: index)) else {
                index += 1
                continue
            }
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                index += 1
                continue
            }
            if !CharacterSet.letters.contains(scalar), !CharacterSet.decimalDigits.contains(scalar) {
                return true
            }
            var length = 0
            while index < ns.length, let next = UnicodeScalar(ns.character(at: index)),
                  CharacterSet.letters.contains(next) || CharacterSet.decimalDigits.contains(next) {
                length += 1
                index += 1
            }
            return length > 0 && length <= 3
        }
        return true
    }

    private static func pick(_ ranges: [NSRange], inside window: NSRange?) -> NSRange? {
        guard let window else { return ranges.first }
        return ranges.first { contains($0, in: window) } ?? ranges.first
    }

    private static func pickNamed(_ ranges: [NSRange], in spoken: String) -> NSRange? {
        ranges.last { isNamedSymbol($0, in: spoken) }
    }

    private static func contains(_ range: NSRange, in window: NSRange) -> Bool {
        range.location >= window.location && NSMaxRange(range) <= NSMaxRange(window)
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
