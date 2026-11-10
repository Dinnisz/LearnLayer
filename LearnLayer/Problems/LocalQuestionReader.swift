//
//  LocalQuestionReader.swift
//  LearnLayer
//

import Foundation
import CoreGraphics
import ImageIO

/// The question read on the Mac before the cloud's fast reading: Vision for the words, the
/// formula reader for each region that is maths (`mathRegions`). Nil unless every formula is sure
/// enough (`FormulaConfidence`), after a doubtful one is read once more, so the cloud's reading is the fallback.
enum LocalQuestionReader {
    /// Debug evaluations switch it off to time the cloud's reading.
    nonisolated(unsafe) static var isEnabled = true

    /// Read once per picture, in memory; nil when the reading was not usable, with why in `rejections`.
    private static var cache: [String: QuestionTranscription?] = [:]
    private static var rejections: [String: String] = [:]
    private static var warmed = false

    /// Loads the formula model in the background, at launch (and, if that was skipped, when a question opens).
    static func warmUp() {
        guard isEnabled, !warmed, FormulaReader.isAvailable else { return }
        warmed = true
        Task.detached(priority: .utility) { await FormulaReader.shared.warmUp() }
    }

    /// One of the pictures the model is sent (a part's statement, the part under it), as the Mac reads it: its
    /// picture, or the PDF's own words when they are clean. `share` is where it sits in the stacked question.
    nonisolated struct Piece: Sendable {
        enum Source: Sendable {
            case picture(Data)
            case text(QuestionTranscription)
        }
        var source: Source
        var share: CGRect
        /// The part label the PDF prints at the start of this picture («l)», «(b)»): put on its reading in place of
        /// what Vision made of it («1)», «I)» for «l)», «9)» for «q)»). Nil for a picture with no part label.
        var partLabel: String? = nil

        var isPicture: Bool {
            if case .picture = source { return true }
            return false
        }
    }

    /// Debug: `-timeReadNoCache` reads every picture again.
    nonisolated(unsafe) static var bypassesCache = false

    /// A reading on the Mac, or why there is none ("local confidence: …").
    nonisolated struct Outcome: Sendable {
        var transcription: QuestionTranscription?
        var rejection: String?
    }

    /// The question from its pieces, stacked in their order: each picture read on the Mac, each clean text as it is.
    /// Nil unless every picture is read surely; with no picture at all there is nothing to read.
    static func transcription(for pieces: [Piece], referenceText: String?) async -> QuestionTranscription? {
        await outcome(for: pieces, referenceText: referenceText).transcription
    }

    /// As `transcription(for:referenceText:)`, with the reason when there is none. The pictures are read at once,
    /// not one after the other, within one `timeLimit`; the first that is not read ends the others' readings.
    /// `onMathLines` is told each picture's count of maths lines as soon as Vision has them.
    static func outcome(
        for pieces: [Piece], referenceText: String?, onMathLines: (@Sendable (Int) -> Void)? = nil
    ) async -> Outcome {
        guard pieces.contains(where: \.isPicture) else { return Outcome(rejection: "no picture to read") }
        let budget = Budget(seconds: timeLimit)
        let outcomes = await withTaskGroup(of: (Int, Outcome).self) { group -> [Outcome] in
            for (index, piece) in pieces.enumerated() {
                group.addTask {
                    switch piece.source {
                    case .text(let text): return (index, Outcome(transcription: text))
                    case .picture(let image):
                        var result = await outcome(for: [image], referenceText: referenceText, budget: budget, onMathLines: onMathLines)
                        if let label = piece.partLabel { result.transcription = result.transcription?.withPartLabel(label) }
                        return (index, result)
                    }
                }
            }
            var all = [Outcome?](repeating: nil, count: pieces.count)
            for await (index, result) in group {
                // One piece not read and the question goes to the cloud: the others stop at their next token.
                guard result.transcription != nil else {
                    budget.giveUp(result.rejection ?? "not read")
                    group.cancelAll()
                    return [result]
                }
                all[index] = result
            }
            return all.compactMap { $0 }
        }
        var read: [(transcription: QuestionTranscription, share: CGRect)] = []
        for (piece, result) in zip(pieces, outcomes) {
            guard let found = result.transcription else { return Outcome(rejection: result.rejection ?? "not read") }
            read.append((found, piece.share))
        }
        return Outcome(transcription: read.count == 1 ? read[0].transcription : QuestionTranscription.stacked(read))
    }

    static func transcription(for images: [Data], referenceText: String?) async -> QuestionTranscription? {
        await outcome(for: images, referenceText: referenceText).transcription
    }

    /// `budget`: the question's clock, shared by its pictures; a picture alone has its own `timeLimit`.
    static func outcome(
        for images: [Data], referenceText: String?, budget: Budget? = nil, onMathLines: (@Sendable (Int) -> Void)? = nil
    ) async -> Outcome {
        guard isEnabled, FormulaReader.isAvailable, images.count == 1 else { return Outcome(rejection: "local reader off") }
        let key = QuestionImageCache.digest(images)
        if !bypassesCache, let saved = cache[key] { return Outcome(transcription: saved, rejection: rejections[key]) }
        guard let source = CGImageSourceCreateWithData(images[0] as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return Outcome(rejection: "bad picture") }
        let start = Date()
        let budget = budget ?? Budget(seconds: timeLimit)
        let reference = referenceText.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let read = await Task.detached(priority: .userInitiated) { readFormulas(image, reference: reference, budget: budget, onMathLines: onMathLines) }.value
        // Out of time, or given up for another picture of the question: nothing was learnt about this one, so it is
        // not cached (a later click, the model warm, may read it).
        if let stopped = read?.stopped {
            #if DEBUG
            print("Local reading: \(Int(Date().timeIntervalSince(start) * 1000)) ms, stopped: \(stopped)")
            #endif
            return Outcome(rejection: stopped)
        }
        var found: QuestionTranscription?
        var rejection: String?
        // One unsure formula sends the whole question to the cloud: no question is shown with part of its maths guessed.
        let unsure = read?.formulas.compactMap { item -> Read.Found? in
            guard item.verdict.isSure else { return item }
            guard FormulaConfidence.typesets(item.formula.latex) else {
                var untypeset = item
                untypeset.verdict = .unsure(.mismatch("not typeset"))
                return untypeset
            }
            return nil
        }
        // Nor with words beside its maths that do not fit it: maths Vision kept, or a word a formula's crop also took.
        if let read, unsure?.isEmpty == true, let misfit = Self.conflict(lines: read.lines, formulas: read.formulas.map(\.formula)) {
            rejection = "local: " + misfit
        } else if let read, unsure?.isEmpty == true {
            let formulas = read.formulas.map(\.formula)
            let transcription = await Task.detached(priority: .userInitiated) { LocalTranscriber.transcribe(image, lines: read.lines, formulas: formulas) }.value
            if transcription.isUsable { found = transcription } else { rejection = "local isUsable" }
        } else if let unsure {
            rejection = "local confidence: \(unsure.count) of \(read?.regionCount ?? 0) formulas unsure ("
                + unsure.map { item in
                    var why = ""
                    if case .unsure(let doubt) = item.verdict { why = doubt.description }
                    return String(format: "%@ min %.2f mean %.2f, %@", item.formula.latex, item.reading.minLogprob, item.reading.meanLogprob, why)
                }.joined(separator: "; ") + ")"
        } else {
            rejection = "local: no lines or a formula failed to read"
        }
        cache[key] = .some(found)
        rejections[key] = rejection
        #if DEBUG
        print("Local reading: \(Int(Date().timeIntervalSince(start) * 1000)) ms (\(read?.formulas.count ?? 0) formulas)\(rejection.map { ", not used: \($0)" } ?? "")")
        #endif
        return Outcome(transcription: found, rejection: rejection)
    }

    /// The least height (pixels) Vision reads a line of a picture at: one grid part's row drawn at 2 pixels a point is
    /// 30 pixels tall (CDI sheet 1(n)), and Vision found no line in it.
    nonisolated static let readableHeight = 40

    /// `image` as Vision takes it: a picture shorter than `readableHeight` drawn again, larger.
    nonisolated static func readable(_ image: CGImage) -> CGImage {
        guard image.height > 0, image.height < readableHeight else { return image }
        let scale = min(4, Int((Double(readableHeight) / Double(image.height)).rounded(.up)))
        let width = image.width * scale, height = image.height * scale
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return image }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage() ?? image
    }

    // MARK: Off the main actor

    nonisolated struct Read: Sendable {
        nonisolated struct Found: Sendable {
            var formula: LocalTranscriber.Formula
            var reading: FormulaReader.Reading
            /// What Vision read where the formula is.
            var lineText: String
            var verdict: FormulaConfidence.Verdict
            /// Ink went on past the crop, as far as it could grow: the formula may be cut.
            var cut = false
            /// The regions a wider crop took in: their formulas are part of this one.
            var absorbed: [Int] = []
        }
        var lines: [LocalTranscriber.Line]
        /// All of them; or, when one was rejected for good, only that one (the others were not waited for).
        var formulas: [Found]
        /// The maths regions found, read or not.
        var regionCount = 0
        /// Why the reading was given up before a verdict ("local timeout"), or nil.
        var stopped: String?
    }

    /// The most one question's reading on the Mac may take, Vision and every formula with its retries; past it,
    /// what is still reading stops and the cloud reads the question.
    nonisolated static let timeLimit: TimeInterval = 15

    /// One question's reading on the Mac: its clock, and whether it was given up. The decoder asks it before each token.
    nonisolated final class Budget: @unchecked Sendable {
        let deadline: Date
        private let lock = NSLock()
        private var reason: String?

        init(seconds: TimeInterval) { deadline = Date().addingTimeInterval(seconds) }

        /// Why the reading was given up (a formula rejected for good, a piece not read, "local timeout"), or nil.
        var givenUp: String? { lock.withLock { reason ?? (Date() >= deadline ? "local timeout" : nil) } }
        var isOver: Bool { givenUp != nil }

        /// Gives the reading up for `why`; false when it already was, for another reason.
        @discardableResult func giveUp(_ why: String) -> Bool {
            lock.withLock {
                guard reason == nil, Date() < deadline else { return false }
                reason = why
                return true
            }
        }
    }

    /// Where a formula is: the maths words of one row, as shares of the picture (top-left origin).
    nonisolated struct Region: Equatable, Sendable {
        var rect: CGRect
        var words: [LocalTranscriber.Word]
        /// The Vision lines its words come from.
        var lines: [Int]
        var isDisplay: Bool
        /// The height of one of its lines of text, as a share of the picture's height.
        var lineHeight: CGFloat
        var text: String { words.map(\.text).joined(separator: " ") }
    }

    /// The margin (points) around a formula's crop, and the other margin a doubtful reading is read again at:
    /// the crop is stretched to the model's square, so another margin is another scale.
    nonisolated static let padding: CGFloat = 4
    nonisolated static let retryPadding: CGFloat = 14
    /// How far, in lines of text, a crop may grow up and down over ink it cuts (a fraction, a brace); and a
    /// crop read again because its first reading was cut.
    nonisolated static let reach: CGFloat = 1.6
    nonisolated static let wideReach: CGFloat = 2.6

    /// Vision's lines, and each maths region read by the formula reader, all at once (the sessions run side by side),
    /// each doubtful one read once more (`Page.retry`) as soon as its first reading is in, not after the others'.
    /// The first formula rejected for good ends the rest (`Board`); so does the `budget`'s clock (`Read.stopped`).
    /// Nil when there are no lines or a reading fails.
    nonisolated static func readFormulas(
        _ image: CGImage, reference: String?, budget: Budget = Budget(seconds: timeLimit), onMathLines: (@Sendable (Int) -> Void)? = nil
    ) -> Read? {
        // Vision reads a picture drawn larger when it is short; its lines are shares of the picture, the same in both.
        // The formula reader keeps the picture as it is (drawn larger, it lost 1(g)'s root index).
        let lines = LocalTranscriber.read(readable(image))
        if let why = budget.givenUp { return Read(lines: lines, formulas: [], stopped: why) }
        guard !lines.isEmpty else { return nil }
        let size = CGSize(width: image.width, height: image.height)
        let regions = mathRegions(lines, size: size)
        onMathLines?(regions.count)
        let labels = lines.flatMap(\.words).filter(isLabel).map { CGRect(x: $0.rect.minX * size.width, y: $0.rect.minY * size.height, width: $0.rect.width * size.width, height: $0.rect.height * size.height) }
        let page = Page(
            image: image, size: size, ink: InkMap(image, size: size), stops: proseRects(lines, regions: regions, size: size),
            labels: labels, reference: reference, budget: budget
        )
        let board = Board(absorbers: page.absorbers(regions), budget: budget)
        DispatchQueue.concurrentPerform(iterations: regions.count) { index in
            guard !budget.isOver else { return }
            guard let first = page.read(regions[index], rect: regions[index].rect, padding: padding, reach: reach) else {
                if !budget.isOver { budget.giveUp("local: a formula failed to read") }
                return
            }
            // A retry only when it can still change the outcome: not when a sure, wider formula already took this one in.
            let found = first.verdict.isSure || board.isCovered(index, rect: first.formula.rect) ? first : page.retry(first, index: index, regions: regions)
            board.set(index, found)
        }
        if let rejected = board.rejected { return Read(lines: lines, formulas: [rejected], regionCount: regions.count) }
        if let why = budget.givenUp { return Read(lines: lines, formulas: [], regionCount: regions.count, stopped: why) }
        guard let formulas = board.all else { return nil }
        return Read(lines: lines, formulas: deduplicated(formulas), regionCount: regions.count)
    }

    /// The picture a question's formulas are read from, and what their crops need to know about it.
    nonisolated struct Page: @unchecked Sendable {
        var image: CGImage
        var size: CGSize
        var ink: InkMap?
        /// The prose words (points): a crop grows up to them, not over them.
        var stops: [CGRect]
        /// The items' labels (points): a crop grown sideways stops at them too.
        var labels: [CGRect] = []
        var reference: String?
        var budget = Budget(seconds: LocalQuestionReader.timeLimit)
        /// The crops already read: the rows of a brace grow to one crop, and widen to one again on their retry.
        var readings = Readings()

        func points(_ r: CGRect) -> CGRect { CGRect(x: r.minX * size.width, y: r.minY * size.height, width: r.width * size.width, height: r.height * size.height) }
        func shares(_ r: CGRect) -> CGRect { CGRect(x: r.minX / size.width, y: r.minY / size.height, width: r.width / size.width, height: r.height / size.height) }

        /// The crop of `region` at `rect` (points), as `LocalQuestionReader.crop`; `sideways`, grown left and right too.
        func box(_ region: Region, rect: CGRect, padding: CGFloat, reach: CGFloat, sideways: Bool = false) -> (crop: CGRect, grown: CGRect, cut: Bool) {
            LocalQuestionReader.crop(
                points(rect), lineHeight: region.lineHeight * size.height, size: size, ink: ink, stops: stops, padding: padding, reach: reach,
                sideStops: sideways ? stops + labels : nil
            )
        }

        /// For each region, the other regions whose crop, grown as far as a retry may grow it, takes in most of it:
        /// its formula may end up inside theirs, so its own rejection waits for theirs.
        func absorbers(_ regions: [Region]) -> [[Int]] {
            let reaches = regions.indices.map { index -> CGRect in
                let (wide, _) = LocalQuestionReader.widened(index, regions: regions, size: size)
                let first = box(regions[index], rect: regions[index].rect, padding: 0, reach: LocalQuestionReader.reach).grown
                return shares(first.union(box(wide, rect: wide.rect, padding: 0, reach: LocalQuestionReader.wideReach, sideways: true).grown))
            }
            return regions.indices.map { index in
                let rect = regions[index].rect
                return regions.indices.filter { other in
                    other != index && LocalQuestionReader.shared(rect, reaches[other]) >= 0.25 * LocalQuestionReader.area(rect)
                }
            }
        }

        /// The region's formula read from `rect` (shares), padded and grown over the ink its edges cut (`sideways`:
        /// also left and right, over a ∑ and its limits). Nil when it could not be read, or the question was given up.
        func read(_ region: Region, rect: CGRect, padding: CGFloat, reach: CGFloat, sideways: Bool = false) -> Read.Found? {
            let box = self.box(region, rect: rect, padding: padding, reach: reach, sideways: sideways)
            let budget = budget
            guard !box.crop.isEmpty, let reading = readings.reading(of: box.crop, read: {
                image.cropping(to: box.crop).flatMap { try? FormulaReader.shared.read($0, shouldStop: { budget.isOver }) }
            }) else { return nil }
            let text = region.text
            let latex = FormulaCleanup.clean(reading.raw, pageText: reference ?? text)
            var verdict = FormulaConfidence.verdict(latex, reading: reading, referenceText: reference, regionText: text)
            // A crop that still cuts ink is not read whole, however sure the model is.
            if box.cut, verdict.isSure || verdict == .unsure(.lowConfidence) { verdict = .unsure(.incomplete("cut")) }
            // The formula covers what was read, so the words under it are its own.
            let formula = LocalTranscriber.Formula(rect: rect.union(shares(box.grown)), latex: latex, isDisplay: region.isDisplay)
            return Read.Found(formula: formula, reading: reading, lineText: text, verdict: verdict, cut: box.cut)
        }

        /// A doubtful reading read once more: a cut or partial one from a wider crop (the rows of a brace, the other
        /// half of a split line, a ∑ and its limits beside it), taken when that reading is sure or confirmed; a slightly
        /// unsure one at another scale, taken only when both readings agree. Anything else, or a disagreement, stays
        /// doubtful: the cloud reads the question.
        func retry(_ first: Read.Found, index: Int, regions: [Region]) -> Read.Found {
            guard case .unsure(let doubt) = first.verdict, !budget.isOver else { return first }
            let region = regions[index]
            switch doubt {
            case .lowConfidence:
                return confirmed(first, region: region, rect: region.rect, reach: LocalQuestionReader.reach) ?? first
            case .incomplete(let why):
                let (wide, absorbed) = LocalQuestionReader.widened(index, regions: regions, size: size)
                // Limits with no sign, or a sign Vision saw and the reading lost: the sign is beside the crop, not over it.
                // A formula that ends on a relation («x <» of «x < 1/x»): its right side is a fraction or a script Vision
                // did not read as words, beside the crop.
                let sideways = why == "orphan script" || why == "ends on a relation" || (why.hasPrefix("no ") && !why.hasSuffix("("))
                // The wider crop at the other margin is read alongside, not after: it is the confirmation a slightly
                // unsure wide reading needs. A sure one does not wait for it.
                let other = Slot()
                let confirming = DispatchGroup()
                DispatchQueue.global(qos: .userInitiated).async(group: confirming) {
                    other.value = read(wide, rect: wide.rect, padding: LocalQuestionReader.retryPadding, reach: LocalQuestionReader.wideReach, sideways: sideways)
                }
                guard let second = read(wide, rect: wide.rect, padding: LocalQuestionReader.padding, reach: LocalQuestionReader.wideReach, sideways: sideways)
                else { return first }
                var found: Read.Found?
                if second.verdict.isSure {
                    found = second
                } else if second.verdict == .unsure(.lowConfidence) {
                    confirming.wait()
                    found = other.value.flatMap { agreeing(second, with: $0) }
                }
                found?.absorbed = absorbed
                return found ?? first
            default:
                return first
            }
        }

        /// `found` again, sure, when a reading of the same place at the other margin agrees with it and is whole.
        private func confirmed(_ found: Read.Found, region: Region, rect: CGRect, reach: CGFloat, sideways: Bool = false) -> Read.Found? {
            guard !found.cut, let second = read(region, rect: rect, padding: LocalQuestionReader.retryPadding, reach: reach, sideways: sideways)
            else { return nil }
            return agreeing(found, with: second)
        }

        /// `found` again, sure, when `second` (the same place at the other margin) is whole and says the same.
        private func agreeing(_ found: Read.Found, with second: Read.Found) -> Read.Found? {
            guard !found.cut, !second.cut, second.verdict.isSure || second.verdict == .unsure(.lowConfidence),
                  FormulaConfidence.agree(found.formula.latex, second.formula.latex) else { return nil }
            var out = found
            out.verdict = FormulaConfidence.verdict(found.formula.latex, reading: found.reading, referenceText: reference, regionText: found.lineText, confirmed: true)
            return out.verdict.isSure ? out : nil
        }
    }

    /// The formulas without those another, sure one took in: the regions a wider crop absorbed, and any whose middle
    /// is inside a bigger sure formula (a numerator Vision read as its own line, under its fraction's crop; a brace's
    /// row read again with the brace). The whole one is kept; two that only partly cover each other are a `conflict`.
    nonisolated static func deduplicated(_ formulas: [Read.Found]) -> [Read.Found] {
        var dropped = Set<Int>()
        for found in formulas where found.verdict.isSure { dropped.formUnion(found.absorbed) }
        var kept: [Int] = []
        let bySize = formulas.indices.sorted { area(formulas[$0].formula.rect) > area(formulas[$1].formula.rect) }
        for index in bySize where !dropped.contains(index) {
            let rect = formulas[index].formula.rect
            let middle = CGPoint(x: rect.midX, y: rect.midY)
            if kept.contains(where: { formulas[$0].verdict.isSure && formulas[$0].formula.rect.contains(middle) }) { dropped.insert(index) } else { kept.append(index) }
        }
        return formulas.indices.filter { !dropped.contains($0) }.map { formulas[$0] }
    }

    /// Why the formulas and the words Vision read around them do not make one question, or nil when they do: two
    /// formulas that partly cover each other (two crops of one formula, neither whole); a word left to Vision that
    /// lies under a formula or says again a word of its `\text{…}` on its row (the crop took half of it); or a word
    /// left to Vision with maths in it (`hasMathMarks`), which Vision gets wrong («R | {0} →», «xel-x?»).
    nonisolated static func conflict(lines: [LocalTranscriber.Line], formulas: [LocalTranscriber.Formula]) -> String? {
        for (index, a) in formulas.enumerated() {
            for b in formulas.dropFirst(index + 1) where shared(a.rect, b.rect) >= 0.15 * min(area(a.rect), area(b.rect)) {
                return "formulas overlap (\(a.latex) / \(b.latex))"
            }
        }
        // The words that stay as Vision read them, as in `LocalTranscriber.transcribe`.
        let left = lines.flatMap(\.words).filter { word in
            let middle = CGPoint(x: word.rect.midX, y: word.rect.midY)
            return !isLabel(word) && !formulas.contains { $0.rect.insetBy(dx: -0.004, dy: -0.01).contains(middle) }
        }
        for word in left {
            if hasMathMarks(word.text) { return "maths left to Vision (\(word.text))" }
            let letters = word.text.lowercased().filter(\.isLetter)
            for formula in formulas {
                if shared(word.rect, formula.rect) >= 0.25 * area(word.rect) { return "a word under a formula (\(word.text))" }
                let level = word.rect.midY >= formula.rect.minY && word.rect.midY <= formula.rect.maxY
                if level, letters.count >= 3, FormulaConfidence.textWordList(formula.latex).contains(letters) {
                    return "a word read twice (\(word.text))"
                }
            }
        }
        return nil
    }

    private nonisolated static func area(_ rect: CGRect) -> CGFloat { rect.isNull ? 0 : rect.width * rect.height }
    private nonisolated static func shared(_ a: CGRect, _ b: CGRect) -> CGFloat { area(a.intersection(b)) }

    // MARK: Regions

    /// Where the formulas are: the maths lines, without the prose at their ends or between their formulas (Vision
    /// reads it better, and a whole sentence sends the model into a loop), with the pieces of one formula that Vision
    /// split on one row (at a fraction, a brace) joined again.
    nonisolated static func mathRegions(_ lines: [LocalTranscriber.Line], size: CGSize) -> [Region] {
        var regions: [Region] = []
        for (index, line) in lines.enumerated() where isMath(line) {
            let display = plainWords(line) <= 2
            for found in mathSegments(line) {
                // An item's label in front of its maths («f) √(1−x) = x−1») is not the formula's: read with it, the
                // formula came back as «\text{f )} …», unbalanced, and the whole question went to the cloud.
                var segment = found
                // Not «(x)» with the «f» Vision read apart just left of it: a label stands clear of what is before it.
                if segment.count > 1, let first = segment.first, isLabel(first), line.words.allSatisfy({ $0.rect.minX >= first.rect.minX }),
                   !lines.flatMap(\.words).contains(where: { word in
                       word.rect.maxX <= first.rect.minX && word.rect.maxX > first.rect.minX - first.rect.height
                           && word.rect.maxY > first.rect.minY && word.rect.minY < first.rect.maxY
                   }) {
                    segment.removeFirst()
                }
                let rect: CGRect
                if segment.count == line.words.count {
                    rect = line.rect
                } else {
                    let span = segment.dropFirst().reduce(segment[0].rect) { $0.union($1.rect) }
                    let top = min(line.rect.minY, span.minY), bottom = max(line.rect.maxY, span.maxY)
                    rect = CGRect(x: span.minX, y: top, width: span.width, height: bottom - top)
                }
                regions.append(Region(rect: rect, words: segment, lines: [index], isDisplay: display, lineHeight: line.rect.height))
            }
        }
        var joined = true
        while joined {
            joined = false
            search: for a in regions.indices {
                for b in regions.indices where a < b && joins(regions[a], regions[b], lines: lines, size: size) {
                    let other = regions.remove(at: b)
                    regions[a] = Region(
                        rect: regions[a].rect.union(other.rect), words: (regions[a].words + other.words).sorted { $0.rect.minX < $1.rect.minX },
                        lines: regions[a].lines + other.lines, isDisplay: regions[a].isDisplay && other.isDisplay,
                        lineHeight: min(regions[a].lineHeight, other.lineHeight)
                    )
                    joined = true
                    break search
                }
            }
        }
        // A start that ends on a relation ("g(x) =") and the display formula it introduces, which Vision read apart:
        // the rows of a brace to its right, or the next line. Read alone, the start is never whole.
        var head = 0
        while head < regions.count {
            let rest = continuation(of: head, regions: regions, size: size)
            guard !rest.isEmpty else { head += 1; continue }
            var whole = regions[head]
            for other in rest {
                whole.rect = whole.rect.union(regions[other].rect)
                whole.words += regions[other].words
                whole.lines += regions[other].lines
                whole.isDisplay = whole.isDisplay && regions[other].isDisplay
                whole.lineHeight = min(whole.lineHeight, regions[other].lineHeight)
            }
            whole.words.sort { abs($0.rect.midY - $1.rect.midY) < 0.5 * min($0.rect.height, $1.rect.height) ? $0.rect.minX < $1.rect.minX : $0.rect.midY < $1.rect.midY }
            regions[head] = whole
            for other in rest.sorted(by: >) { regions.remove(at: other) }
            head = 0
        }
        // A word Vision read apart, level with a region and touching it (the "f" of "f(x) = {"), is the formula's:
        // read without it, the formula would lose its name. Prose and an item's label ("a)", "(ii)") are not.
        for word in lines.flatMap(\.words) where !isProse(word) && !isLabel(word) && !regions.contains(where: { $0.words.contains(word) }) {
            let middle = word.rect.midY
            guard let index = regions.indices.first(where: { index in
                let rect = regions[index].rect
                let gap = max(word.rect.minX - rect.maxX, rect.minX - word.rect.maxX) * size.width
                return middle >= rect.minY && middle <= rect.maxY && gap <= regions[index].lineHeight * size.height
            }) else { continue }
            regions[index].rect = regions[index].rect.union(word.rect)
            regions[index].words = (regions[index].words + [word]).sorted { $0.rect.minX < $1.rect.minX }
        }
        return regions
    }

    /// A word of a sentence: letters only (a full stop or comma after them), three or more, or a short Portuguese
    /// or English word; not a function's name or a differential.
    nonisolated static func isProse(_ word: LocalTranscriber.Word) -> Bool {
        let bare = word.text.replacingOccurrences(of: #"[.,;:]$"#, with: "", options: .regularExpression)
        guard bare.range(of: #"^\p{L}+$"#, options: .regularExpression) != nil else { return false }
        let lower = bare.lowercased()
        if mathNames.contains(lower) { return false }
        return bare.count >= 3 || shortWords.contains(lower)
    }

    nonisolated static let mathNames: Set<String> = [
        "sen", "sin", "cos", "tg", "tan", "cotg", "cot", "sec", "cosec", "csc", "arcsen", "arcsin", "arccos", "arctg", "arctan",
        "senh", "sinh", "cosh", "tgh", "tanh", "log", "ln", "exp", "lim", "max", "min", "sup", "inf", "det", "mod", "sgn",
        "dx", "dy", "dt", "du", "dz", "mdc", "mmc",
    ]
    nonisolated static let shortWords: Set<String> = [
        "é", "se", "de", "do", "da", "em", "no", "na", "os", "as", "ao", "um", "ou", "is", "if", "of", "in", "on", "to", "at", "be", "by", "or", "an",
    ]

    nonisolated static let articles: Set<String> = ["a", "o", "e", "à"]

    /// An item's label: "a)", "(ii)", "3.".
    nonisolated static func isLabel(_ word: LocalTranscriber.Word) -> Bool {
        word.text.range(of: #"^[\(\[]?([A-Za-z]|[ivxIVX]{1,4}|\d{1,2})[\)\]\.]$"#, options: .regularExpression) != nil
    }

    /// The runs of a line's words that are maths: split where two or more prose words stand between them.
    /// A single word stays (the "se" of a branch, a garbled "xex"); so does a line with no prose run.
    nonisolated static func mathSegments(_ line: LocalTranscriber.Line) -> [[LocalTranscriber.Word]] {
        var segments: [[LocalTranscriber.Word]] = []
        var current: [LocalTranscriber.Word] = [], prose: [LocalTranscriber.Word] = []
        func close() {
            if prose.count >= 2 {
                if !current.isEmpty { segments.append(current) }
                current = []
            } else { current += prose }
            prose = []
        }
        // An article between two words of prose is prose too («Considere a função»); next to maths it may be a variable.
        let words = line.words
        var isWordOfProse = words.map(isProse)
        for index in words.indices.dropFirst().dropLast()
        where !isWordOfProse[index] && isWordOfProse[index - 1] && isWordOfProse[index + 1] && articles.contains(words[index].text.lowercased()) {
            isWordOfProse[index] = true
        }
        for (index, word) in words.enumerated() {
            if isWordOfProse[index] { prose.append(word); continue }
            close()
            current.append(word)
        }
        if prose.count < 2 { current += prose }
        if !current.isEmpty { segments.append(current) }
        return segments.filter { segment in
            let rect = segment.dropFirst().reduce(segment[0].rect) { $0.union($1.rect) }
            return isMath(LocalTranscriber.Line(text: segment.map(\.text).joined(separator: " "), rect: rect, words: segment))
        }
    }

    /// Two regions on one row that are one formula: from different lines, level, close (a fraction's width
    /// apart at most), nothing else read between them, and the second not an option's label.
    nonisolated static func joins(_ a: Region, _ b: Region, lines: [LocalTranscriber.Line], size: CGSize) -> Bool {
        guard Set(a.lines).isDisjoint(with: b.lines) else { return false }
        let (left, right) = a.rect.minX <= b.rect.minX ? (a, b) : (b, a)
        let shared = min(a.rect.maxY, b.rect.maxY) - max(a.rect.minY, b.rect.minY)
        guard shared >= 0.5 * min(a.rect.height, b.rect.height) else { return false }
        let gap = (right.rect.minX - left.rect.maxX) * size.width
        guard gap <= 4 * min(a.lineHeight, b.lineHeight) * size.height else { return false }
        guard LocalTranscriber.Cell.label(of: right.text) == nil else { return false }
        let between = CGRect(x: left.rect.maxX, y: max(a.rect.minY, b.rect.minY), width: max(0, right.rect.minX - left.rect.maxX), height: shared)
        let own = a.words + b.words
        return !lines.flatMap(\.words).contains { word in !own.contains(word) && between.contains(CGPoint(x: word.rect.midX, y: word.rect.midY)) }
    }

    /// The display regions that finish the region at `index` when its last word is a relation ("g(x) =", "y ≤",
    /// a brace Vision read as "{" after it): those level with it and just to its right (a brace's rows straddle
    /// its line), else the nearest one on the next line under it. Empty when it does not end on a relation.
    nonisolated static func continuation(of index: Int, regions: [Region], size: CGSize) -> [Int] {
        let head = regions[index]
        guard let last = head.words.last?.text,
              last.range(of: #"(?:=|<|>|≤|≥|≠|→|:=)\s*\{?$"#, options: .regularExpression) != nil else { return [] }
        let band = head.rect.insetBy(dx: 0, dy: -wideReach * head.lineHeight)
        let unitX = head.lineHeight * size.height / max(1, size.width)
        let right = regions.indices.filter { other in
            let region = regions[other]
            let gap = region.rect.minX - head.rect.maxX
            return other != index && region.isDisplay && region.rect.midY >= band.minY && region.rect.midY <= band.maxY
                && gap >= -0.5 * unitX && gap <= 3 * unitX
        }
        if !right.isEmpty { return right }
        let below = regions.indices.filter { other in
            let region = regions[other]
            let gap = region.rect.minY - head.rect.maxY
            return other != index && region.isDisplay && gap >= -0.25 * head.lineHeight && gap <= 2 * head.lineHeight
                && region.rect.maxX > head.rect.minX && region.rect.minX < head.rect.maxX + 3 * unitX
        }
        return below.min { regions[$0].rect.minY < regions[$1].rect.minY }.map { [$0] } ?? []
    }

    /// The region at `index` with the display regions level with its wider crop, chained left and right
    /// (the rows of a brace, the half of a line its crop left out), and which those are.
    nonisolated static func widened(_ index: Int, regions: [Region], size: CGSize) -> (Region, [Int]) {
        var wide = regions[index]
        let span = wide.rect.insetBy(dx: 0, dy: -wideReach * wide.lineHeight)
        let reachX = 3 * wide.lineHeight * size.height / max(1, size.width)
        var absorbed: [Int] = []
        var grew = true
        while grew {
            grew = false
            for (other, region) in regions.enumerated() where other != index && !absorbed.contains(other) && region.isDisplay {
                let level = region.rect.midY >= span.minY && region.rect.midY <= span.maxY
                let gap = max(region.rect.minX - wide.rect.maxX, wide.rect.minX - region.rect.maxX)
                guard level, gap <= reachX else { continue }
                wide.rect = wide.rect.union(region.rect)
                wide.words += region.words
                wide.lines += region.lines
                wide.lineHeight = min(wide.lineHeight, region.lineHeight)
                absorbed.append(other)
                grew = true
            }
        }
        wide.words.sort { abs($0.rect.midY - $1.rect.midY) < 0.5 * min($0.rect.height, $1.rect.height) ? $0.rect.minX < $1.rect.minX : $0.rect.midY < $1.rect.midY }
        return (wide, absorbed)
    }

    /// The prose words outside every region, in points.
    nonisolated static func proseRects(_ lines: [LocalTranscriber.Line], regions: [Region], size: CGSize) -> [CGRect] {
        let inRegions = regions.flatMap(\.words)
        return lines.flatMap(\.words).filter { isProse($0) && !inRegions.contains($0) }
            .map { CGRect(x: $0.rect.minX * size.width, y: $0.rect.minY * size.height, width: $0.rect.width * size.width, height: $0.rect.height * size.height) }
    }

    /// The crop (points) for a formula at `rect` (points): padded, and grown up and down over the ink its edges
    /// cut (a numerator, a brace's other rows) until a blank strip, at most `reach` lines and never over prose.
    /// `grown` is the formula's place without the margin; `cut`, ink still went on where the reach stopped it.
    /// With `sideStops`, the crop also grows left and right over ink that touches it (a ∑ or ∫ Vision did not read,
    /// stacked with its limits), at most `reach` lines and never over those rects; then up and down over that ink.
    nonisolated static func crop(
        _ rect: CGRect, lineHeight: CGFloat, size: CGSize, ink: InkMap?, stops: [CGRect], padding: CGFloat, reach: CGFloat,
        sideStops: [CGRect]? = nil
    ) -> (crop: CGRect, grown: CGRect, cut: Bool) {
        let bounds = CGRect(origin: .zero, size: size)
        /// Top, bottom and whether the ink went on past the reach, for the columns `left...right`.
        func upAndDown(_ left: CGFloat, _ right: CGFloat) -> (top: CGFloat, bottom: CGFloat, cut: Bool) {
            var top = rect.minY, bottom = rect.maxY
            var cut = false
            guard let ink else { return (top, bottom, cut) }
            let x = max(0, left - padding)...max(0, right + padding)
            let blank = max(2, lineHeight * 0.15)
            let beside = stops.filter { $0.maxX > x.lowerBound && $0.minX < x.upperBound }
            func inked(_ y: CGFloat) -> Bool {
                y >= 0 && y < size.height && ink.inkBounds(in: CGRect(x: x.lowerBound, y: y, width: x.upperBound - x.lowerBound, height: 1)) != nil
            }
            let edgeTop = rect.minY - padding, edgeBottom = rect.maxY + padding - 1
            if inked(edgeTop) {
                let limit = rect.minY - reach * lineHeight
                let prose = (beside.filter { $0.maxY <= rect.minY + 1 }.map(\.maxY).max() ?? -.infinity) + 1
                let found = ink.blockTop(from: edgeTop, gap: blank, x: x)
                top = min(top, max(found, limit, prose + padding))
                cut = found < limit && prose <= limit
            }
            if inked(edgeBottom) {
                let limit = rect.maxY + reach * lineHeight
                let prose = (beside.filter { $0.minY >= rect.maxY - 1 }.map(\.minY).min() ?? .infinity) - 1
                let found = ink.blockBottom(from: edgeBottom, gap: blank, x: x)
                bottom = max(bottom, min(found, limit, prose - padding))
                cut = cut || (found > limit && prose >= limit)
            }
            return (top, bottom, cut)
        }
        var left = rect.minX, right = rect.maxX
        var (top, bottom, cut) = upAndDown(left, right)
        if let ink, let sideStops {
            let gap = max(3, 0.6 * lineHeight), limit = reach * lineHeight
            func inked(_ x: CGFloat) -> Bool { ink.inkBounds(in: CGRect(x: x, y: top, width: 1, height: bottom - top)) != nil }
            func blocked(_ x: CGFloat) -> Bool { sideStops.contains { $0.minX <= x && x <= $0.maxX && $0.maxY > top && $0.minY < bottom } }
            /// The last inked column from `edge` outwards before a blank of `gap` columns.
            func outmost(from edge: CGFloat, step: CGFloat) -> CGFloat {
                var x = edge + step, last = edge, blank: CGFloat = 0
                while abs(x - edge) <= limit, x >= 0, x < size.width, !blocked(x) {
                    if inked(x) { last = x; blank = 0 } else { blank += 1; if blank >= gap { break } }
                    x += step
                }
                return last
            }
            left = outmost(from: rect.minX, step: -1)
            right = max(rect.maxX, outmost(from: rect.maxX - 1, step: 1) + 1)
            if left < rect.minX || right > rect.maxX { (top, bottom, cut) = upAndDown(left, right) }
        }
        let grown = CGRect(x: left, y: top, width: right - left, height: bottom - top)
        return (grown.insetBy(dx: -padding, dy: -padding).intersection(bounds).integral, grown, cut)
    }

    /// Each crop read once: a second reader of the same crop waits for the first one's reading.
    nonisolated final class Readings: @unchecked Sendable {
        private let condition = NSCondition()
        private var done: [String: FormulaReader.Reading?] = [:]
        private var inFlight: Set<String> = []

        func reading(of crop: CGRect, read: () -> FormulaReader.Reading?) -> FormulaReader.Reading? {
            let key = "\(Int(crop.minX)),\(Int(crop.minY)),\(Int(crop.width)),\(Int(crop.height))"
            condition.lock()
            while inFlight.contains(key) { condition.wait() }
            if let saved = done[key] { condition.unlock(); return saved }
            inFlight.insert(key)
            condition.unlock()
            let result = read()
            condition.lock()
            inFlight.remove(key)
            done[key] = .some(result)
            condition.broadcast()
            condition.unlock()
            return result
        }
    }

    /// A reading handed from one thread to another.
    private nonisolated final class Slot: @unchecked Sendable {
        private let lock = NSLock()
        private var found: Read.Found?
        var value: Read.Found? {
            get { lock.withLock { found } }
            set { lock.withLock { found = newValue } }
        }
    }

    /// The formulas read side by side, each in its region's place, and the question given up as soon as one is
    /// rejected for good: unsure after its retry, and no region that could take it in (`Page.absorbers`) still reading
    /// or sure and around it.
    private nonisolated final class Board: @unchecked Sendable {
        private let lock = NSLock()
        private var found: [Read.Found?]
        private let absorbers: [[Int]]
        private let budget: Budget
        private var rejection: Read.Found?

        init(absorbers: [[Int]], budget: Budget) {
            self.absorbers = absorbers
            self.budget = budget
            found = Array(repeating: nil, count: absorbers.count)
        }

        /// The formula that gave the question up, when one did.
        var rejected: Read.Found? { lock.withLock { rejection } }

        /// All of them; nil when one is missing (failed, or not read once the question was given up).
        var all: [Read.Found]? {
            lock.withLock { found.contains { $0 == nil } ? nil : found.compactMap { $0 } }
        }

        func isCovered(_ index: Int, rect: CGRect) -> Bool { lock.withLock { covered(index, rect: rect) } }

        func set(_ index: Int, _ value: Read.Found) {
            lock.withLock {
                found[index] = value
                for (other, item) in found.enumerated() {
                    guard let item, !item.verdict.isSure, absorbers[other].allSatisfy({ found[$0] != nil }),
                          !covered(other, rect: item.formula.rect) else { continue }
                    var why = ""
                    if case .unsure(let doubt) = item.verdict { why = doubt.description }
                    if budget.giveUp("local confidence: \(item.formula.latex) (\(why))") { rejection = item }
                    return
                }
            }
        }

        /// A sure formula read so far takes the one at `index` in, as `deduplicated` would drop it.
        private func covered(_ index: Int, rect: CGRect) -> Bool {
            absorbers[index].contains { other in
                guard let wider = found[other], wider.verdict.isSure else { return false }
                return wider.absorbed.contains(index) || wider.formula.rect.contains(CGPoint(x: rect.midX, y: rect.midY))
            }
        }
    }

    /// A line with a relation, an operator, a Greek letter, a digit against a letter, maths marks (`hasMathMarks`)
    /// outside an item's label, or one Vision was unsure of.
    nonisolated static func isMath(_ line: LocalTranscriber.Line) -> Bool {
        let text = line.text
        if text.contains(where: { "=<>≤≥^_√∫∑πθαβλ∞±÷×/".contains($0) }) { return true }
        if hasMathMarks(line.words.filter { !isLabel($0) }.map(\.text).joined(separator: " ")) { return true }
        if text.unicodeScalars.contains(where: { (0x0370...0x03FF).contains($0.value) }) { return true }
        if text.range(of: #"\d\p{L}|\p{L}\d"#, options: .regularExpression) != nil { return true }
        return (line.words.map(\.confidence).min() ?? 1) < 0.5
    }

    /// What Vision only reads in maths, or reads maths as: an arrow, a bar, a backslash, a bracket or brace, a set's
    /// sign, an exponent, and a "?" inside a word or after an operator («xel-x?» for xe^{1−x²}, not «Justifique-se?»).
    nonisolated static func hasMathMarks(_ text: String) -> Bool {
        if text.contains(where: { "→←↔⇒⇔↦|\\[]{}∪∩∈∉⊂⊆∅ℝℕℤℚ∞^".contains($0) }) { return true }
        return text.split(whereSeparator: \.isWhitespace).contains { word in
            guard let mark = word.firstIndex(of: "?") else { return false }
            if word[word.index(after: mark)...].contains(where: { !".,;:!)".contains($0) }) { return true }
            let before = String(word[..<mark])
            return before.contains(where: { "-−+=^/".contains($0) })
                && before.range(of: #"^\p{L}{2,}-(?:se|lo|la|los|las|o|a|os|as|me|te|lhe|lhes|nos|vos)$"#, options: .regularExpression) == nil
        }
    }

    /// The words of a line that are only letters (two or more), with a full stop or comma at most.
    nonisolated static func plainWords(_ line: LocalTranscriber.Line) -> Int {
        line.words.filter { $0.text.range(of: #"^\p{L}{2,}[.,;:]?$"#, options: .regularExpression) != nil }.count
    }
}
