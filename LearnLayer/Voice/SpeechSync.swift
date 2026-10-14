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
    /// `offsets` is the first token for each item; `mentions` is every token, in order.
    static func extract(_ spoken: String) -> (spoken: String, offsets: [Int: Int], count: Int, mentions: [Int: [Int]]) {
        guard let regex = try? NSRegularExpression(pattern: #"\[\[\s*(\d+)\s*\]\]\s*"#) else {
            return (spoken, [:], 0, [:])
        }
        let ns = spoken as NSString
        let matches = regex.matches(in: spoken, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return (spoken, [:], 0, [:]) }
        var offsets: [Int: Int] = [:]
        var mentions: [Int: [Int]] = [:]
        let result = NSMutableString(capacity: ns.length)
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                result.append(ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor)))
            }
            if match.numberOfRanges > 1 {
                let item = index(ns, match)
                if offsets[item] == nil { offsets[item] = result.length }
                if mentions[item]?.last != result.length { mentions[item, default: []].append(result.length) }
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length { result.append(ns.substring(from: cursor)) }
        return (result as String, offsets, matches.count, mentions)
    }

    /// Later places where the glyph a marker stood on is said again without a marker:
    /// "o [[1]]a … esse mesmo a". Only a short symbol counts. A letter that is also a
    /// word ("a", "o", "e", "y") counts only after a word that introduces a symbol.
    static func laterMentions(of word: String, after offset: Int, in spoken: String, taken: Set<Int> = []) -> [Int] {
        let symbol = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isShortSymbol(symbol) else { return [] }
        let ns = spoken as NSString
        let ambiguous = commonWords.contains(symbol.lowercased())
        return SpeechSync.wordRanges(of: symbol, in: spoken).compactMap { range -> Int? in
            guard range.location > offset, !taken.contains(range.location) else { return nil }
            guard ns.substring(with: range) == symbol else { return nil }
            if ambiguous {
                guard let before = previousWord(before: range.location, in: ns),
                      symbolLeads.contains(before.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil))
                else { return nil }
            }
            return range.location
        }
    }

    /// The bare repeats of each item, every one given to a single item: of the items
    /// whose symbol it is, the one said most recently before it. Two marks on `a`
    /// therefore never light on the same later "a". `symbols` are the words each item
    /// can be said again as; `mentions` are its `[[n]]` offsets.
    static func repeats(symbols: [Int: [String]], mentions: [Int: [Int]], in spoken: String) -> [Int: [Int]] {
        let taken = Set(mentions.values.joined())
        let spans = taken.map { SpeechSync.mentionRange(at: $0, in: spoken) }
        var claims: [Int: Set<Int>] = [:]
        for (item, words) in symbols {
            guard let first = mentions[item]?.min() else { continue }
            for word in words {
                for at in laterMentions(of: word, after: first, in: spoken, taken: taken)
                where !spans.contains(where: { NSLocationInRange(at, $0) }) {
                    claims[at, default: []].insert(item)
                }
            }
        }
        var said = mentions.mapValues { $0.sorted() }
        var owned: [Int: [Int]] = [:]
        for at in claims.keys.sorted() {
            let items = claims[at, default: []]
            let owner = items.max { left, right in
                let leftLast = said[left]?.last { $0 < at } ?? -1
                let rightLast = said[right]?.last { $0 < at } ?? -1
                return leftLast == rightLast ? left > right : leftLast < rightLast
            }
            guard let owner else { continue }
            owned[owner, default: []].append(at)
            said[owner, default: []].append(at)
            said[owner]?.sort()
        }
        return owned
    }

    /// `a`, `F`, `v0`, `x_0`: one letter, then digits or a subscript.
    static func isShortSymbol(_ word: String) -> Bool {
        let characters = Array(word)
        guard let first = characters.first, first.isLetter, characters.count <= 4 else { return false }
        return characters.dropFirst().allSatisfy { $0.isNumber || $0 == "_" }
    }

    /// Letters that are also words in the tutor's languages.
    private static let commonWords: Set<String> = ["a", "o", "e", "y", "i", "u", "à", "é"]

    /// Words after which such a letter is the symbol: "o a", "the a", "esse mesmo a", "the letter a".
    private static let symbolLeads: Set<String> = [
        "o", "the", "same", "mesmo", "mesma", "esse", "este", "this",
        "letra", "letter", "simbolo", "symbol", "variavel", "variable",
    ]

    private static func previousWord(before location: Int, in ns: NSString) -> String? {
        var end = location
        while end > 0, let scalar = UnicodeScalar(ns.character(at: end - 1)),
              CharacterSet.whitespacesAndNewlines.contains(scalar) {
            end -= 1
        }
        var start = end
        while start > 0, let scalar = UnicodeScalar(ns.character(at: start - 1)), CharacterSet.letters.contains(scalar) {
            start -= 1
        }
        guard start < end else { return nil }
        return ns.substring(with: NSRange(location: start, length: end - start))
    }

    private static func index(_ ns: NSString, _ match: NSTextCheckingResult) -> Int {
        Int(ns.substring(with: match.range(at: 1))) ?? -1
    }
}

/// Seconds in a decoded voice: where speech starts and ends, and the quiet stretches between.
nonisolated struct SpeechPauses: Equatable, Sendable {
    struct Pause: Equatable, Sendable {
        var start: Double
        var end: Double
    }

    var speechStart: Double
    var speechEnd: Double
    var pauses: [Pause]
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

    /// Where the voice starts and stops in a decoded buffer, and the quiet stretches between.
    static func pauses(
        _ samples: [Float], sampleRate: Double, window: Double = 0.01, minimum: Double = 0.12
    ) -> SpeechPauses? {
        guard sampleRate > 0, window > 0 else { return nil }
        let size = max(1, Int((sampleRate * window).rounded()))
        guard samples.count >= size else { return nil }
        var levels: [Float] = []
        levels.reserveCapacity(samples.count / size + 1)
        var index = 0
        while index < samples.count {
            let end = min(samples.count, index + size)
            var sum: Float = 0
            for sample in samples[index..<end] { sum += sample * sample }
            levels.append((sum / Float(end - index)).squareRoot())
            index = end
        }
        guard let peak = levels.max(), peak > 0 else { return nil }
        let threshold = max(0.002, peak * 0.05)
        guard let first = levels.firstIndex(where: { $0 >= threshold }),
              let last = levels.lastIndex(where: { $0 >= threshold }) else { return nil }
        let seconds = Double(size) / sampleRate
        var quiet: [SpeechPauses.Pause] = []
        var run: Int?
        for position in first...last {
            if levels[position] < threshold {
                if run == nil { run = position }
            } else if let opened = run {
                let pause = SpeechPauses.Pause(start: Double(opened) * seconds, end: Double(position) * seconds)
                if pause.end - pause.start >= minimum { quiet.append(pause) }
                run = nil
            }
        }
        return SpeechPauses(speechStart: Double(first) * seconds, speechEnd: Double(last + 1) * seconds, pauses: quiet)
    }

    /// Character times read from the audio. Sentence and clause breaks are matched,
    /// in order, to pauses: a match must keep the speaking rate between neighbouring
    /// matches close to the rate of the whole answer, and a sentence end prefers a long
    /// pause. Between matches the characters are spread by how long they take to say
    /// (syllables, and letter names for a lone symbol such as "F"), over the voiced
    /// time only. `anchors` is how many breaks were matched. Nil for empty text or no speech.
    static func pauseAlignment(spoken: String, pauses found: SpeechPauses) -> (alignment: SpeechAlignment, anchors: Int)? {
        let ns = spoken as NSString
        let length = ns.length
        let start = found.speechStart
        let end = found.speechEnd
        guard length > 0, end > start, start.isFinite, end.isFinite else { return nil }

        let quiet = found.pauses
            .filter { $0.start > start && $0.end < end && $0.end > $0.start }
            .sorted { $0.start < $1.start }
        var pauseAt: [Double] = []
        var silence = 0.0
        for pause in quiet {
            pauseAt.append(pause.start - start - silence)
            silence += pause.end - pause.start
        }
        let voiced = max(0.001, end - start - silence)

        let weights = speechWeights(ns)
        var before = [Double](repeating: 0, count: length + 1)
        for unit in 0..<length { before[unit + 1] = before[unit] + weights[unit] }
        let total = max(before[length], 0.001)

        let sentenceStarts = Set(SpeechSync.segmentRanges(in: spoken).dropFirst().map(\.location))
        let breaks = Array(sentenceStarts.union(clauseBreaks(in: ns, from: 0, to: length)))
            .filter { $0 > 0 && $0 < length }
            .sorted()
        let matched = matchBreaks(
            breaks.map { (weight: before[$0], sentence: sentenceStarts.contains($0)) },
            pauses: zip(pauseAt, quiet).map { (voiced: $0, length: $1.end - $1.start) },
            total: total, voiced: voiced
        )

        var knots: [(unit: Int, voiced: Double)] = [(0, 0)]
        for (breakIndex, pauseIndex) in matched { knots.append((breaks[breakIndex], pauseAt[pauseIndex])) }
        knots.append((length, voiced))
        var position = [Double](repeating: 0, count: length + 1)
        for (from, to) in zip(knots, knots.dropFirst()) where to.unit > from.unit {
            let span = before[to.unit] - before[from.unit]
            for unit in from.unit...to.unit {
                let share = span > 0 ? (before[unit] - before[from.unit]) / span : Double(unit - from.unit) / Double(to.unit - from.unit)
                position[unit] = from.voiced + share * (to.voiced - from.voiced)
            }
        }
        func time(_ point: Double, afterPause: Bool) -> Double {
            var seconds = start + point
            for (at, pause) in zip(pauseAt, quiet) where at < point || (afterPause && at == point) {
                seconds += pause.end - pause.start
            }
            return seconds
        }
        var starts = [Double](repeating: 0, count: length)
        var ends = [Double](repeating: 0, count: length)
        for unit in 0..<length {
            starts[unit] = time(position[unit], afterPause: true)
            ends[unit] = max(starts[unit], time(position[unit + 1], afterPause: false))
        }
        return (SpeechAlignment(startTimes: starts, endTimes: ends), matched.count)
    }

    /// Breaks matched to pauses, both in order, as (break, pause) index pairs. Each
    /// match earns a reward that grows with the pause and is larger at a sentence
    /// end; each stretch between matches pays for straying from the overall rate.
    private static func matchBreaks(
        _ breaks: [(weight: Double, sentence: Bool)],
        pauses: [(voiced: Double, length: Double)],
        total: Double, voiced: Double
    ) -> [(Int, Int)] {
        guard !breaks.isEmpty, !pauses.isEmpty, total > 0, voiced > 0 else { return [] }
        let rate = voiced / total
        func stretch(from: (Double, Double), to: (Double, Double)) -> Double? {
            let said = to.0 - from.0
            let heard = to.1 - from.1
            guard said > 0, heard > 0 else { return nil }
            let expected = said * rate
            let spread = 0.25 * expected + 0.25
            let off = (heard - expected) / spread
            return off * off
        }
        func reward(_ item: (weight: Double, sentence: Bool), _ pause: (voiced: Double, length: Double)) -> Double {
            let skipped = 3 * max(0, pause.length - 0.15)
            if item.sentence { return 0.6 + 3 * min(pause.length, 0.6) + skipped }
            return 0.2 + 2.5 * min(pause.length, 0.35) + skipped
        }
        let origin = (0.0, 0.0)
        var best = [[Double]](repeating: [Double](repeating: -.infinity, count: pauses.count), count: breaks.count)
        var back = [[(Int, Int)?]](repeating: [(Int, Int)?](repeating: nil, count: pauses.count), count: breaks.count)
        for i in breaks.indices {
            for j in pauses.indices {
                let here = (breaks[i].weight, pauses[j].voiced)
                var score = stretch(from: origin, to: here).map { -$0 } ?? -.infinity
                var from: (Int, Int)?
                for k in 0..<i {
                    for l in 0..<j where best[k][l] > -.infinity {
                        guard let cost = stretch(from: (breaks[k].weight, pauses[l].voiced), to: here) else { continue }
                        if best[k][l] - cost > score {
                            score = best[k][l] - cost
                            from = (k, l)
                        }
                    }
                }
                guard score > -.infinity else { continue }
                best[i][j] = score + reward(breaks[i], pauses[j])
                back[i][j] = from
            }
        }
        var finish = stretch(from: origin, to: (total, voiced)).map { -$0 } ?? -.infinity
        var last: (Int, Int)?
        for i in breaks.indices {
            for j in pauses.indices where best[i][j] > -.infinity {
                guard let cost = stretch(from: (breaks[i].weight, pauses[j].voiced), to: (total, voiced)) else { continue }
                if best[i][j] - cost > finish {
                    finish = best[i][j] - cost
                    last = (i, j)
                }
            }
        }
        var chain: [(Int, Int)] = []
        while let pair = last {
            chain.append(pair)
            last = back[pair.0][pair.1]
        }
        return chain.reversed()
    }

    /// How long each UTF-16 unit takes to say, in rough syllables. A word's vowel
    /// groups are its syllables; a word with no vowel ("F", "m", "x0") is said as
    /// letter names, about one and a half syllables each. Spaces cost a little.
    static func speechWeights(_ ns: NSString) -> [Double] {
        let length = ns.length
        var weights = [Double](repeating: 0, count: length)
        var index = 0
        while index < length {
            guard let scalar = UnicodeScalar(ns.character(at: index)) else {
                index += 1
                continue
            }
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                weights[index] = 0.05
                index += 1
                continue
            }
            guard CharacterSet.alphanumerics.contains(scalar) else {
                index += 1
                continue
            }
            var end = index
            while end < length, let next = UnicodeScalar(ns.character(at: end)), CharacterSet.alphanumerics.contains(next) {
                end += 1
            }
            let word = ns.substring(with: NSRange(location: index, length: end - index))
                .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            var syllables = 0
            var inVowel = false
            var letters = 0
            for character in word {
                letters += 1
                let vowel = "aeiouy".contains(character)
                if vowel && !inVowel { syllables += 1 }
                inVowel = vowel
            }
            let said = syllables > 0 ? Double(syllables) + 0.15 * Double(letters) : 1.5 * Double(letters)
            let share = said / Double(end - index)
            for unit in index..<end { weights[unit] = share }
            index = end
        }
        return weights
    }

    /// Sentence and clause breaks `pauseAlignment` tries to pin.
    static func timingBreaks(in spoken: String) -> Int {
        let ns = spoken as NSString
        return max(0, SpeechSync.segmentRanges(in: spoken).count - 1) + clauseBreaks(in: ns, from: 0, to: ns.length).count
    }

    /// Where a clause starts after a comma, a semicolon or a colon.
    private static func clauseBreaks(in ns: NSString, from: Int, to: Int) -> [Int] {
        var breaks: [Int] = []
        var index = from
        while index < to {
            let unit = ns.character(at: index)
            if unit == 44 || unit == 59 || unit == 58 {
                var next = index + 1
                while next < to, let scalar = UnicodeScalar(ns.character(at: next)),
                      CharacterSet.whitespacesAndNewlines.contains(scalar) {
                    next += 1
                }
                if next < to, next > index + 1 { breaks.append(next) }
                index = next
                continue
            }
            index += 1
        }
        return breaks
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
        schedule(
            spoken: spoken,
            marks: marks.map { (segment: $0.segment, anchor: $0.anchor, term: $0.term, mentions: $0.mention.map { [$0] } ?? []) },
            alignment: alignment
        )
    }

    /// One cue for each place a mark is said, so a symbol said twice lights twice.
    static func schedule(
        spoken: String,
        marks: [(segment: Int?, anchor: String?, term: String?, mentions: [Int])],
        alignment: SpeechAlignment?
    ) -> [SpeechCue] {
        let ns = spoken as NSString
        let length = ns.length
        let sentences = segmentRanges(in: spoken)
        let timed = alignment.flatMap { $0.startTimes.count == length && $0.endTimes.count == length ? $0 : nil }
        let count = max(marks.count, 1)
        var cues: [SpeechCue] = []
        for (index, mark) in marks.enumerated() {
            let said = mark.mentions.filter { $0 >= 0 && $0 <= length }
            var ranges: [NSRange] = said.map { at in
                let end = mentionEnd(from: at, in: ns, term: mark.term)
                return NSRange(location: at, length: max(0, end - at))
            }
            if ranges.isEmpty {
                ranges = [
                    mention(segment: mark.segment, anchor: mark.anchor, term: mark.term, in: spoken)
                        ?? locate((mark.segment, mark.anchor), index: index, count: marks.count, length: length, sentences: sentences, in: spoken),
                ]
            }
            for range in ranges {
                let start = min(range.location, max(0, length))
                let end = min(max(range.location + range.length, start + (length == 0 ? 0 : 1)), max(length, start))
                var cue = SpeechCue(index: index, startUTF16: start, endUTF16: end, startTime: nil, endTime: nil)
                if let timed, start < timed.startTimes.count, end > start {
                    cue.startTime = timed.startTimes[start]
                    cue.endTime = timed.endTimes[min(end, timed.endTimes.count) - 1]
                } else if mark.segment == nil, mark.anchor == nil, mark.term == nil, said.isEmpty, length > 0 {
                    // No anchor: spread the marks across the utterance in order.
                    let slice = length / count
                    cue.startUTF16 = min(index * slice, length)
                    cue.endUTF16 = min(index == count - 1 ? length : (index + 1) * slice, length)
                }
                cues.append(cue)
            }
        }
        return cues
    }

    /// The words a mention at `start` covers.
    static func mentionRange(at start: Int, in spoken: String, term: String? = nil) -> NSRange {
        let ns = spoken as NSString
        guard start >= 0, start < ns.length else { return NSRange(location: max(0, start), length: 0) }
        return NSRange(location: start, length: mentionEnd(from: start, in: ns, term: term) - start)
    }

    /// The end of the mention at `start`. An article is never said on its own:
    /// "o a" runs through the word after it. A bare "a" is left alone, since it is
    /// also the symbol. A symbol said in several words ("delta t" for `Δt`) runs
    /// through every word that names it.
    private static func mentionEnd(from start: Int, in ns: NSString, term: String? = nil) -> Int {
        var end = wordEnd(from: start, in: ns)
        let word = ns.substring(with: NSRange(location: start, length: end - start))
        if isArticle(word), word.lowercased() != "a" {
            var next = end
            while next < ns.length, let scalar = UnicodeScalar(ns.character(at: next)),
                  CharacterSet.whitespaces.contains(scalar) {
                next += 1
            }
            if next > end, next < ns.length, let scalar = UnicodeScalar(ns.character(at: next)),
               CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) {
                end = wordEnd(from: next, in: ns)
            }
        }
        if let term, let tail = symbolMentionEnd(from: start, firstEnd: end, term: term, in: ns) {
            end = tail
        }
        return end
    }

    private static func symbolMentionEnd(from start: Int, firstEnd: Int, term: String, in ns: NSString) -> Int? {
        let parts = FormulaTerms.letterParts(of: term)
        guard parts.count > 1 else { return nil }
        let first = ns.substring(with: NSRange(location: start, length: firstEnd - start))
        guard spokenPart(first, matches: parts[0]) else { return nil }
        var end = firstEnd
        for part in parts.dropFirst() {
            var next = end
            while next < ns.length, let scalar = UnicodeScalar(ns.character(at: next)),
                  CharacterSet.whitespaces.contains(scalar) {
                next += 1
            }
            guard next < ns.length else { break }
            let wordEnd = wordEnd(from: next, in: ns)
            let word = ns.substring(with: NSRange(location: next, length: wordEnd - next))
            guard spokenPart(word, matches: part) else { break }
            end = wordEnd
        }
        return end > firstEnd ? end : nil
    }

    private static func spokenPart(_ word: String, matches part: String) -> Bool {
        let folded = word.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
        if folded == part.lowercased() { return true }
        if let said = FormulaTerms.greekName(of: word), said.lowercased() == part.lowercased() { return true }
        return false
    }

    /// Articles in the tutor's languages. After a marker they mean the phrase, not a symbol.
    static func isArticle(_ word: String) -> Bool {
        articles.contains(word.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    private static let articles: Set<String> = [
        "o", "a", "os", "as", "um", "uma", "uns", "umas",
        "the", "an",
        "el", "la", "los", "las", "un", "una",
    ]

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

    /// Marks whose moment has started and not yet faded, each once, in the order they are said.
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
        var seen: Set<Int> = []
        return activeCues(
            cues: cues, fraction: fraction, duration: duration, spokenLength: spokenLength,
            throughUTF16: throughUTF16, holdSeconds: holdSeconds, holdCharacters: holdCharacters
        )
        .map(\.index)
        .filter { seen.insert($0).inserted }
    }

    /// The cues lit right now. A mark stays at least `minimumSeconds` so a pen
    /// stroke can be seen, and gives way when the next mark starts.
    static func activeCues(
        cues: [SpeechCue],
        fraction: Double,
        duration: Double,
        spokenLength: Int,
        throughUTF16: Int?,
        holdSeconds: Double = 0.6,
        holdCharacters: Int = 12,
        minimumSeconds: Double = 1.2,
        minimumCharacters: Int = 18
    ) -> [SpeechCue] {
        let fraction = min(1, max(0, fraction.isFinite ? fraction : 0))
        let length = max(spokenLength, 1)
        let span = max(duration, 0)
        if let through = throughUTF16 {
            let starts = cues.map(\.startUTF16)
            return cues.filter { cue in
                guard through >= cue.startUTF16 else { return false }
                let limit = max(cue.endUTF16 + holdCharacters, cue.startUTF16 + minimumCharacters)
                if let next = starts.filter({ $0 > cue.startUTF16 }).min(), next <= limit {
                    return through < next
                }
                return through <= limit
            }
            .sorted { $0.startUTF16 < $1.startUTF16 }
        }
        func start(_ cue: SpeechCue) -> Double { cue.startTime ?? Double(cue.startUTF16) / Double(length) * span }
        func end(_ cue: SpeechCue) -> Double { cue.endTime ?? Double(cue.endUTF16) / Double(length) * span }
        let clock = fraction * span
        let starts = cues.map(start)
        return cues.filter { cue in
            let opening = start(cue)
            guard clock >= opening else { return false }
            let limit = max(end(cue) + holdSeconds, opening + minimumSeconds)
            if let next = starts.filter({ $0 > opening }).min(), next <= limit {
                return clock < next
            }
            return clock <= limit
        }
        .sorted { $0.startUTF16 < $1.startUTF16 }
    }

    /// Marks that have already been reached, including ones that have faded.
    static func started(
        cues: [SpeechCue],
        fraction: Double,
        duration: Double,
        spokenLength: Int,
        throughUTF16: Int?
    ) -> [Int] {
        var seen: Set<Int> = []
        return startedCues(cues: cues, fraction: fraction, duration: duration, spokenLength: spokenLength, throughUTF16: throughUTF16)
            .map(\.index)
            .filter { seen.insert($0).inserted }
    }

    /// Cues whose moment has been reached.
    static func startedCues(
        cues: [SpeechCue],
        fraction: Double,
        duration: Double,
        spokenLength: Int,
        throughUTF16: Int?
    ) -> [SpeechCue] {
        let fraction = min(1, max(0, fraction.isFinite ? fraction : 0))
        let length = max(spokenLength, 1)
        return cues.filter { cue in
            if let through = throughUTF16 { return through >= cue.startUTF16 }
            let start = cue.startTime ?? Double(cue.startUTF16) / Double(length) * max(duration, 0)
            return fraction * max(duration, 0) >= start
        }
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
