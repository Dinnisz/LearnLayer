//
//  LocalQuestionReader.swift
//  LearnLayer
//

import Foundation
import CoreGraphics
import ImageIO

/// The question read on the Mac before the cloud's fast reading: Vision for the words, the
/// formula reader for each line that is maths. Nil unless every formula is sure enough
/// (`FormulaConfidence`), so the cloud's reading is the fallback.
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
    /// not one after the other; `onMathLines` is told each picture's count of maths lines as soon as Vision has them.
    static func outcome(
        for pieces: [Piece], referenceText: String?, onMathLines: (@Sendable (Int) -> Void)? = nil
    ) async -> Outcome {
        guard pieces.contains(where: \.isPicture) else { return Outcome(rejection: "no picture to read") }
        let outcomes = await withTaskGroup(of: (Int, Outcome).self) { group in
            for (index, piece) in pieces.enumerated() {
                group.addTask {
                    switch piece.source {
                    case .text(let text): return (index, Outcome(transcription: text))
                    case .picture(let image): return (index, await outcome(for: [image], referenceText: referenceText, onMathLines: onMathLines))
                    }
                }
            }
            var all = [Outcome?](repeating: nil, count: pieces.count)
            for await (index, result) in group { all[index] = result }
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

    static func outcome(for images: [Data], referenceText: String?, onMathLines: (@Sendable (Int) -> Void)? = nil) async -> Outcome {
        guard isEnabled, FormulaReader.isAvailable, images.count == 1 else { return Outcome(rejection: "local reader off") }
        let key = QuestionImageCache.digest(images)
        if !bypassesCache, let saved = cache[key] { return Outcome(transcription: saved, rejection: rejections[key]) }
        guard let source = CGImageSourceCreateWithData(images[0] as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return Outcome(rejection: "bad picture") }
        let start = Date()
        let reference = referenceText.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let read = await Task.detached(priority: .userInitiated) { readFormulas(image, reference: reference, onMathLines: onMathLines) }.value
        var found: QuestionTranscription?
        var rejection: String?
        let unsure = read?.formulas.filter {
            !FormulaConfidence.accepts($0.formula.latex, reading: $0.reading, referenceText: reference ?? $0.lineText)
        }
        if let read, unsure?.isEmpty == true {
            let formulas = read.formulas.map(\.formula)
            let transcription = await Task.detached(priority: .userInitiated) { LocalTranscriber.transcribe(image, lines: read.lines, formulas: formulas) }.value
            if transcription.isUsable { found = transcription } else { rejection = "local isUsable" }
        } else if let unsure {
            rejection = "local confidence: \(unsure.count) of \(read?.formulas.count ?? 0) formulas unsure ("
                + unsure.map { String(format: "%@ min %.2f", $0.formula.latex, $0.reading.minLogprob) }.joined(separator: "; ") + ")"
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

    // MARK: Off the main actor

    nonisolated struct Read: Sendable {
        nonisolated struct Found: Sendable {
            var formula: LocalTranscriber.Formula
            var reading: FormulaReader.Reading
            var lineText: String
        }
        var lines: [LocalTranscriber.Line]
        var formulas: [Found]
    }

    /// Vision's lines, and each maths line read by the formula reader, all at once (the sessions run side by side).
    /// Nil when a reading fails.
    nonisolated static func readFormulas(_ image: CGImage, reference: String?, onMathLines: (@Sendable (Int) -> Void)? = nil) -> Read? {
        let lines = LocalTranscriber.read(image)
        guard !lines.isEmpty else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let math = lines.filter(isMath)
        onMathLines?(math.count)
        let results = Results(count: math.count)
        DispatchQueue.concurrentPerform(iterations: math.count) { index in
            let line = math[index]
            let pixels = CGRect(x: line.rect.minX * bounds.width, y: line.rect.minY * bounds.height,
                                width: line.rect.width * bounds.width, height: line.rect.height * bounds.height)
                .insetBy(dx: -4, dy: -4).intersection(bounds).integral
            guard !pixels.isEmpty, let crop = image.cropping(to: pixels),
                  let reading = try? FormulaReader.shared.read(crop) else { return }
            let latex = FormulaCleanup.clean(reading.raw, pageText: reference ?? line.text)
            let formula = LocalTranscriber.Formula(rect: line.rect, latex: latex, isDisplay: plainWords(line) <= 2)
            results.set(index, Read.Found(formula: formula, reading: reading, lineText: line.text))
        }
        guard let formulas = results.all else { return nil }
        return Read(lines: lines, formulas: formulas)
    }

    /// The formulas read side by side, each in its line's place.
    private nonisolated final class Results: @unchecked Sendable {
        private let lock = NSLock()
        private var found: [Read.Found?]
        init(count: Int) { found = Array(repeating: nil, count: count) }
        func set(_ index: Int, _ value: Read.Found) { lock.withLock { found[index] = value } }
        /// Nil when one failed.
        var all: [Read.Found]? {
            lock.withLock { found.contains { $0 == nil } ? nil : found.compactMap { $0 } }
        }
    }

    /// A line with a relation, an operator, a Greek letter, a digit against a letter, or one Vision was unsure of.
    nonisolated static func isMath(_ line: LocalTranscriber.Line) -> Bool {
        let text = line.text
        if text.contains(where: { "=<>≤≥^_√∫∑πθαβλ∞±÷×/".contains($0) }) { return true }
        if text.unicodeScalars.contains(where: { (0x0370...0x03FF).contains($0.value) }) { return true }
        if text.range(of: #"\d\p{L}|\p{L}\d"#, options: .regularExpression) != nil { return true }
        return (line.words.map(\.confidence).min() ?? 1) < 0.5
    }

    /// The words of a line that are only letters (two or more), with a full stop or comma at most.
    nonisolated static func plainWords(_ line: LocalTranscriber.Line) -> Int {
        line.words.filter { $0.text.range(of: #"^\p{L}{2,}[.,;:]?$"#, options: .regularExpression) != nil }.count
    }
}
