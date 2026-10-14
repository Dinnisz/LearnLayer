//
//  NoteLayout.swift
//  LearnLayer
//

import Foundation

/// A step note laid out as a sentence: words and formulas left to right,
/// wrapping at spaces, each line on one baseline. Pure arithmetic, so the
/// view and the tests share it.
enum NoteLayout {
    struct Place: Equatable {
        var x: Double
        var y: Double
        var width: Double
        var height: Double
    }

    struct Plan: Equatable {
        var width: Double
        var height: Double
        var lineCount: Int
        var places: [Place]
    }

    /// The pieces between spaces, each drawn as one unbreakable item: a word,
    /// a formula, or a formula with the text glued to it ("f(x)" then "-se",
    /// "]0, 3[" then ":"). A line wraps only where the note has a space, and
    /// the flow's spacing stands in for that space.
    static func items(_ pieces: [NoteMath.Piece]) -> [[NoteMath.Piece]] {
        var items: [[NoteMath.Piece]] = []
        var current: [NoteMath.Piece] = []
        func close() {
            if !current.isEmpty { items.append(current) }
            current = []
        }
        for piece in pieces {
            if piece.isMath {
                current.append(piece)
                continue
            }
            var word = ""
            for character in piece.text {
                if character.isWhitespace {
                    if !word.isEmpty { current.append(.init(isMath: false, text: word)) }
                    word = ""
                    close()
                } else {
                    word.append(character)
                }
            }
            if !word.isEmpty { current.append(.init(isMath: false, text: word)) }
        }
        close()
        return items
    }

    /// The slot an item is placed in: the size the view itself reports, no
    /// wider than the line. The type-size estimate stands in only when the
    /// view reports nothing.
    static func placedSize(
        estimate: (width: Double, height: Double), reported: (width: Double, height: Double),
        containerWidth: Double? = nil
    ) -> (width: Double, height: Double) {
        let limit = containerWidth.flatMap { $0.isFinite && $0 > 1 ? $0 : nil } ?? .greatestFiniteMagnitude
        let width = reported.width > 1 && reported.width.isFinite ? reported.width : estimate.width
        let height = reported.height > 1 && reported.height.isFinite ? reported.height : estimate.height
        return (min(width, limit), height)
    }

    /// Width and height of one piece at `fontSize`, in points.
    static func pieceSize(text: String, isMath: Bool, fontSize: Double) -> (width: Double, height: Double) {
        let plain = isMath ? LatexText.unicode(text) : text
        let glyphs = max(plain.count, 1)
        let width = Double(glyphs) * fontSize * (isMath ? 0.62 : 0.52)
        let stacked = isMath && (text.contains("\\frac") || text.contains("\\dfrac") || text.contains("\\tfrac")
            || text.contains("^") || text.contains("_{"))
        let height = fontSize * (stacked ? 2.15 : (isMath ? 1.55 : 1.28))
        return (width, height)
    }

    static func plan(
        pieces: [(text: String, isMath: Bool)], fontSize: Double, width: Double, spacing: Double, lineSpacing: Double
    ) -> Plan {
        let sizes = pieces.map { pieceSize(text: $0.text, isMath: $0.isMath, fontSize: fontSize) }
        return plan(sizes: sizes, width: width, spacing: spacing, lineSpacing: lineSpacing)
    }

    /// Items left to right, wrapping when the width runs out. With
    /// `baselines` (each item's, from its top) a line's items share one
    /// baseline: the line is as tall as its highest ascent plus its deepest
    /// descent, so a fraction pushes the line open and the words stay level
    /// with the formula. Without them, items are centred on the line.
    static func plan(
        sizes: [(width: Double, height: Double)], width: Double, spacing: Double, lineSpacing: Double,
        baselines: [Double]? = nil
    ) -> Plan {
        let limit = width.isFinite && width > 1 ? width : .greatestFiniteMagnitude
        var places: [Place] = []
        var lineStart = 0
        var used = 0.0
        var y = 0.0
        var lines = 0
        var contentWidth = 0.0
        func baseline(_ index: Int) -> Double? {
            guard let baselines, index < baselines.count else { return nil }
            let value = baselines[index]
            return value.isFinite ? min(max(value, 0), places[index].height) : nil
        }
        func closeLine() {
            guard lineStart < places.count else { return }
            let line = lineStart..<places.count
            let lineHeight: Double
            if line.allSatisfy({ baseline($0) != nil }) {
                let ascent = line.map { baseline($0)! }.max() ?? 0
                let descent = line.map { places[$0].height - baseline($0)! }.max() ?? 0
                lineHeight = ascent + descent
                for index in line { places[index].y = y + ascent - baseline(index)! }
            } else {
                lineHeight = line.map { places[$0].height }.max() ?? 0
                for index in line { places[index].y = y + (lineHeight - places[index].height) / 2 }
            }
            contentWidth = max(contentWidth, used)
            y += lineHeight
            lines += 1
            lineStart = places.count
            used = 0
        }
        for size in sizes {
            if used > 0, used + spacing + size.width > limit {
                closeLine()
                y += lineSpacing
            }
            let x = used == 0 ? 0 : used + spacing
            places.append(Place(x: x, y: 0, width: size.width, height: size.height))
            used = x + size.width
        }
        closeLine()
        return Plan(width: contentWidth, height: y, lineCount: lines, places: places)
    }
}
