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

    /// Read once per picture, in memory; nil when the reading was not usable.
    private static var cache: [String: QuestionTranscription?] = [:]
    private static var warmed = false

    /// Loads the formula model in the background, the first time a question opens.
    static func warmUp() {
        guard isEnabled, !warmed, FormulaReader.isAvailable else { return }
        warmed = true
        Task.detached(priority: .utility) { await FormulaReader.shared.warmUp() }
    }

    static func transcription(for images: [Data], referenceText: String?) async -> QuestionTranscription? {
        guard isEnabled, FormulaReader.isAvailable, images.count == 1 else { return nil }
        let key = QuestionImageCache.digest(images)
        if let saved = cache[key] { return saved }
        guard let source = CGImageSourceCreateWithData(images[0] as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let start = Date()
        let reference = referenceText.flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 }
        let read = await Task.detached(priority: .userInitiated) { readFormulas(image, reference: reference) }.value
        var found: QuestionTranscription?
        if let read, read.formulas.allSatisfy({ FormulaConfidence.accepts($0.formula.latex, reading: $0.reading, referenceText: reference ?? $0.lineText) }) {
            let formulas = read.formulas.map(\.formula)
            let transcription = await Task.detached(priority: .userInitiated) { LocalTranscriber.transcribe(image, lines: read.lines, formulas: formulas) }.value
            if transcription.isUsable { found = transcription }
        }
        cache[key] = .some(found)
        #if DEBUG
        print("Local reading: \(Int(Date().timeIntervalSince(start) * 1000)) ms (\(read?.formulas.count ?? 0) formulas)\(found == nil ? ", not used" : "")")
        #endif
        return found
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

    /// Vision's lines, and each maths line read by the formula reader. Nil when a reading fails.
    nonisolated static func readFormulas(_ image: CGImage, reference: String?) -> Read? {
        let lines = LocalTranscriber.read(image)
        guard !lines.isEmpty else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        var formulas: [Read.Found] = []
        for line in lines where isMath(line) {
            let pixels = CGRect(x: line.rect.minX * bounds.width, y: line.rect.minY * bounds.height,
                                width: line.rect.width * bounds.width, height: line.rect.height * bounds.height)
                .insetBy(dx: -4, dy: -4).intersection(bounds).integral
            guard !pixels.isEmpty, let crop = image.cropping(to: pixels),
                  let reading = try? FormulaReader.shared.read(crop) else { return nil }
            let latex = FormulaCleanup.clean(reading.raw, pageText: reference ?? line.text)
            let formula = LocalTranscriber.Formula(rect: line.rect, latex: latex, isDisplay: plainWords(line) <= 2)
            formulas.append(Read.Found(formula: formula, reading: reading, lineText: line.text))
        }
        return Read(lines: lines, formulas: formulas)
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
