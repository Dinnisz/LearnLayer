//
//  LessonGeometry.swift
//  LearnLayer
//

import AppKit
import CoreGraphics
import Foundation

/// Where things are on the question the student is looking at, as shares (0...1) of its picture,
/// so a lesson's marks land on the exact option, value or part of the figure it names.
/// Built from the question the app typeset (`RenderedQuestion`, PR #80: lines, option cells and
/// vector figures) or from the text of a PDF page (`Equation`). Pure data: easy to test.
struct LessonGeometry {
    /// The picture's size, in the units `quoteRects` and `optionRects` answer in.
    var size: CGSize
    /// The text the quotes are copied from.
    var text: String
    /// The lines a quote is on, in `size` units; empty when it is not found.
    var quoteRects: (String) -> [CGRect]
    /// Where an option's own line is on the page, found by its letter, when its words cannot be found as a quote.
    var optionLabelRects: (String) -> [CGRect] = { _ in [] }
    /// Option drawings (A)–(D) by letter, in `size` units.
    var optionRects: [String: CGRect] = [:]
    /// Printed figures, in `size` units.
    var figureRects: [CGRect] = []
    /// Where the picture has ink; a model's box is checked against it.
    var ink: QuestionInkMap?
    /// Words printed inside a figure and where each is drawn, in `size` units.
    var figureLabels: [(text: String, rect: CGRect)] = []

    /// The smallest and largest box a model's `box` may be, as shares of the picture.
    static let smallestBox = 0.025
    static let largestBoxArea = 0.6

    /// The options written as text ("A. 6,5 kΩ", "(B) 21/13 kΩ"): letter → the whole line.
    var optionLines: [String: String] {
        Self.optionLines(in: text)
    }

    static func optionLines(in text: String) -> [String: String] {
        guard let regex = try? NSRegularExpression(pattern: #"^\s*[\(\[]?([A-Ea-e])[\)\]\.:]\s*(\S.*)$"#) else { return [:] }
        var found: [String: String] = [:]
        for line in text.components(separatedBy: .newlines) {
            let ns = line as NSString
            guard let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
            let letter = ns.substring(with: match.range(at: 1)).uppercased()
            if found[letter] == nil { found[letter] = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces) }
        }
        // The options of a multiple choice often share one line: "(A) 6,5   (B) 2,4   (C) 0,41   (D) 0,15".
        for (letter, option) in inlineOptions(in: text) { found[letter] = option }
        // One lone "a." in prose is not a list of options.
        return found.count >= 2 ? found : [:]
    }

    /// Options written side by side, each with its own bracketed capital letter, possibly with a line
    /// break after the letter ("(A)\n6,5 (B) 2,4 (C) 0,41 (D) 0,15"). The last run of (A), (B), (C)… counts.
    private static func inlineOptions(in text: String) -> [String: String] {
        guard let marker = try? NSRegularExpression(pattern: #"\(([A-E])\)"#) else { return [:] }
        let ns = text as NSString
        let marks = marker.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard let start = marks.lastIndex(where: { ns.substring(with: $0.range(at: 1)) == "A" }) else { return [:] }
        let run = marks[start...]
        // Letters must run A, B, C… so "(A)" in running prose is not taken for a list.
        guard run.count >= 2,
              run.enumerated().allSatisfy({ ns.substring(with: $0.element.range(at: 1)).unicodeScalars.first?.value == 65 + UInt32($0.offset) })
        else { return [:] }
        var found: [String: String] = [:]
        for (offset, mark) in run.enumerated() {
            let from = mark.range.upperBound
            let end = offset + 1 < run.count ? marks[start + offset + 1].range.location : ns.length
            let body = ns.substring(with: NSRange(location: from, length: end - from)).trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty { found[ns.substring(with: mark.range(at: 1))] = body }
        }
        return found
    }

    /// The option letters the question has, drawn or written, in order.
    var optionLetters: [String] {
        Set(optionRects.keys).union(optionLines.keys).sorted()
    }

    /// The box a `show` names, as shares of the picture, or nil when it cannot be found: no mark
    /// is better than a wrong one.
    func region(for show: MascotLesson.Show) -> CGRect? {
        guard size.width > 1, size.height > 1 else { return nil }
        if let letter = show.option?.trimmingCharacters(in: CharacterSet(charactersIn: " ()[].:")).uppercased().first.map(String.init),
           !letter.isEmpty {
            if let rect = optionRects[letter] { return normalized(rect) }
            if let line = optionLines[letter], let union = Self.union(quoteRects(line)) {
                return normalized(withLetter(grown(union, letter: letter), letter: letter, lineHeight: union.height))
            }
            if let union = Self.union(optionLabelRects(letter)) { return normalized(union) }
        }
        if let label = show.label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty,
           let rect = labelRect(label) {
            return normalized(rect)
        }
        // A word of the printed text named as a label ("Figura 2").
        if let label = show.label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty,
           let union = Self.union(quoteRects(label)) {
            return normalized(union)
        }
        if let quote = show.quote?.trimmingCharacters(in: .whitespacesAndNewlines), !quote.isEmpty {
            let rects = quoteRects(quote)
            if let union = Self.union(rects) { return normalized(union) }
            // A figure's word named as a quote.
            if let rect = labelRect(quote) { return normalized(rect) }
        }
        if let box = show.box, let rect = Self.box(box) {
            guard let ink else { return rect }
            // On empty space: no mark. Slightly off: snapped to the ink that is there.
            guard let tight = ink.tightBounds(in: rect) else { return nil }
            return tight.insetBy(dx: -0.008, dy: -0.012).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return nil
    }

    /// The boxes of the quote's own words (one per line or run), as shares of the picture: what is
    /// coloured when the quote is tinted in place, so no neighbouring word is.
    func quotePieces(_ quote: String) -> [CGRect] {
        guard size.width > 1, size.height > 1 else { return [] }
        let trimmed = quote.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return quoteRects(trimmed).compactMap(normalized)
    }

    /// A box the model drew on a printed formula, widened to the whole line of ink it sits on, so the
    /// lens shows the formula and not a fragment cut through a letter; the mark itself keeps the exact
    /// box. A box on a figure stays as it is, a row across a figure is not one thing.
    func lineAround(_ rect: CGRect) -> CGRect {
        guard let ink, size.width > 1, size.height > 1 else { return rect }
        let box = CGRect(x: rect.minX * size.width, y: rect.minY * size.height, width: rect.width * size.width, height: rect.height * size.height)
        guard !figureRects.contains(where: { $0.intersects(box) }), !figureLabels.contains(where: { $0.rect.intersects(box) }) else { return rect }
        let band = CGRect(x: 0, y: rect.minY, width: 1, height: rect.height)
        guard let row = ink.tightBounds(in: band) else { return rect }
        let wide = rect.union(CGRect(x: row.minX - 0.01, y: rect.minY, width: row.width + 0.02, height: rect.height))
            .intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        // A line that fills the picture is no closer-up than the picture.
        return wide.width <= 0.85 ? wide : rect
    }

    /// What a lens shows when a part of a figure is enlarged: a lone label or symbol is a glyph with no
    /// meaning, so the enlarged part is the neighbourhood of that label inside its figure (the source, its
    /// signs and the branches round it), cut at the figure's own edge. Anything else stays as it is.
    func figureContext(_ rect: CGRect, namedAsLabel: Bool = false) -> CGRect {
        guard size.width > 1, size.height > 1 else { return rect }
        let box = CGRect(x: rect.minX * size.width, y: rect.minY * size.height, width: rect.width * size.width, height: rect.height * size.height)
        // A figure drawn by the app, else the picture itself when the part is a word printed in a figure.
        let whole = CGRect(origin: .zero, size: size)
        let isLabel = namedAsLabel || figureLabels.contains { $0.rect.intersects(box) }
        guard let figure = figureRects.first(where: { $0.contains(CGPoint(x: box.midX, y: box.midY)) }) ?? (isLabel ? whole : nil),
              box.width < size.width * 0.4, box.height < size.height * 0.4 else { return rect }
        let around = box.insetBy(dx: -Self.contextX, dy: -Self.contextY).intersection(figure)
        guard !around.isNull else { return rect }
        return CGRect(x: around.minX / size.width, y: around.minY / size.height, width: around.width / size.width, height: around.height / size.height)
    }

    /// How far round a label the figure is shown, in the picture's units.
    static let contextX: CGFloat = 98
    static let contextY: CGFloat = 36

    private static func squeezed(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .filter { !$0.isWhitespace && !"ωΩ".contains($0) }
    }

    /// Where a word printed in a figure is drawn: the label that reads exactly so, else the
    /// neighbouring labels on one line that read so together ("3" "mA").
    func labelRect(_ text: String) -> CGRect? {
        let wanted = Self.squeezed(text)
        guard !wanted.isEmpty else { return nil }
        let exact = figureLabels.filter { Self.squeezed($0.text) == wanted }
        // Two labels that read the same ("2 kΩ" twice): which one is meant is not known, so none.
        if exact.count == 1 { return exact[0].rect }
        if exact.count > 1 { return nil }
        for start in figureLabels.indices {
            var joined = "", rect = CGRect.null
            for label in figureLabels[start..<min(start + 4, figureLabels.count)] {
                if !rect.isNull, abs(label.rect.midY - rect.midY) > max(rect.height, label.rect.height) * 0.7 { break }
                joined += Self.squeezed(label.text)
                rect = rect.isNull ? label.rect : rect.union(label.rect)
                if joined == wanted { return rect }
                if !wanted.hasPrefix(joined) { break }
            }
        }
        return nil
    }

    /// An option written as text, grown down to just above the next option: a tall formula (a fraction)
    /// is taller than the line the app found for it.
    private func grown(_ rect: CGRect, letter: String) -> CGRect {
        var nextTop: CGFloat?
        for (other, line) in optionLines where other != letter {
            guard let found = Self.union(quoteRects(line)), found.minY > rect.minY + 1 else { continue }
            nextTop = min(nextTop ?? found.minY, found.minY)
        }
        for figure in figureRects where figure.minY > rect.minY + 1 && figure.minX < rect.maxX + 40 {
            nextTop = min(nextTop ?? figure.minY, figure.minY)
        }
        guard let nextTop else { return rect }
        let room = nextTop - 2 - rect.maxY
        // Only into a gap that is the option's own: no more than about one more line of it.
        guard room > 0, room <= rect.height * 1.6 else { return rect }
        // A plain one-line option does not reach its line's lower edge: growing it would only push a
        // mark's centre below the words. A tall formula (a fraction) has ink right at that edge.
        if let ink {
            let edge = CGRect(
                x: rect.minX / size.width, y: (rect.maxY - 1.5) / size.height,
                width: rect.width / size.width, height: 2 / size.height
            )
            if ink.tightBounds(in: edge) == nil { return rect }
        }
        return CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + room)
    }

    /// The option's own letter ("C.") sits just left of the words the line was found by: take it in, so
    /// an enlarged option reads whole, but never into a neighbouring option on the same row.
    private func withLetter(_ rect: CGRect, letter: String, lineHeight: CGFloat) -> CGRect {
        var left = max(0, rect.minX - lineHeight * 2.4)
        for (other, line) in optionLines where other != letter {
            guard let found = Self.union(quoteRects(line)), found.minX < rect.minX,
                  found.maxY > rect.minY, found.minY < rect.maxY else { continue }
            left = max(left, found.maxX + 2)
        }
        guard left < rect.minX else { return rect }
        return CGRect(x: left, y: rect.minY, width: rect.maxX - left, height: rect.height)
    }

    /// The share of the picture a box covers, or nil when it is not a believable box.
    static func box(_ box: MascotLesson.Box) -> CGRect? {
        let values = [box.x, box.y, box.w, box.h]
        guard values.allSatisfy(\.isFinite), box.w >= smallestBox, box.h >= smallestBox,
              box.x < 1, box.y < 1, box.x + box.w > 0, box.y + box.h > 0, box.w * box.h <= largestBoxArea else { return nil }
        let rect = CGRect(x: box.x, y: box.y, width: box.w, height: box.h).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return rect.isNull || rect.isEmpty ? nil : rect
    }

    private func normalized(_ rect: CGRect) -> CGRect? {
        let shares = CGRect(
            x: rect.minX / size.width, y: rect.minY / size.height, width: rect.width / size.width, height: rect.height / size.height
        ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        return shares.isNull || shares.isEmpty ? nil : shares
    }

    private static func union(_ rects: [CGRect]) -> CGRect? {
        guard var result = rects.first else { return nil }
        for rect in rects.dropFirst() { result = result.union(rect) }
        return result
    }
}

extension LessonGeometry {
    /// The question the app typeset: exact rectangles for any words, for each option drawing and for each figure.
    @MainActor
    static func make(rendered: RenderedQuestion) -> LessonGeometry {
        LessonGeometry(
            size: rendered.image.size, text: rendered.plainText,
            quoteRects: { rendered.rects(ofQuote: $0) },
            optionRects: rendered.optionCellRects, figureRects: rendered.plainFigureRects,
            figureLabels: rendered.figureLabels
        )
    }

    /// A question lifted from a PDF page: its text, found on the page.
    @MainActor
    static func make(equation: Equation, size: CGSize) -> LessonGeometry {
        LessonGeometry(
            size: size, text: equation.text,
            quoteRects: { equation.lineRects(ofQuote: $0, in: size) },
            optionLabelRects: { equation.lineRects(ofOptionLabel: $0, in: size) }
        )
    }
}
