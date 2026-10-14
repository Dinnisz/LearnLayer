//
//  NoteLayout.swift
//  LearnLayer
//

import Foundation

/// The height of a step note made of words and formulas. SwiftUI's flow asks
/// each piece for a size, and a formula image often reports none, so the next
/// line — and the next step's title — is drawn on top of it. This measures
/// the pieces from the type size, and the view uses that as a floor under
/// whatever the renderer reports.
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

    /// The slot a piece is placed in. The width stays the type-size estimate:
    /// a formula view that reports the spare room up to the next word
    /// ("que      f(x)") is what opens the gap. The height still grows to
    /// whatever the view reports, so the next step starts below the line.
    static func placedSize(estimateWidth: Double, estimateHeight: Double, reportedHeights: [Double]) -> (width: Double, height: Double) {
        var height = estimateHeight
        for value in reportedHeights where value > 1 && value < 400 {
            height = max(height, value)
        }
        return (estimateWidth, height)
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

    static func plan(
        sizes: [(width: Double, height: Double)], width: Double, spacing: Double, lineSpacing: Double
    ) -> Plan {
        let limit = width.isFinite && width > 1 ? width : .greatestFiniteMagnitude
        var places: [Place] = []
        var lineStart = 0
        var used = 0.0
        var lineHeight = 0.0
        var y = 0.0
        var lines = 0
        var contentWidth = 0.0
        func closeLine() {
            guard lineStart < places.count else { return }
            for index in lineStart..<places.count {
                places[index].y = y + (lineHeight - places[index].height) / 2
            }
            contentWidth = max(contentWidth, used)
            y += lineHeight
            lines += 1
            lineStart = places.count
            used = 0
            lineHeight = 0
        }
        for size in sizes {
            let gap = used > 0 ? spacing : 0
            if used > 0, used + gap + size.width > limit {
                closeLine()
                y += lineSpacing
            }
            let x = used == 0 ? 0 : used + spacing
            places.append(Place(x: x, y: 0, width: size.width, height: size.height))
            used = x + size.width
            lineHeight = max(lineHeight, size.height)
        }
        closeLine()
        return Plan(width: contentWidth, height: y, lineCount: lines, places: places)
    }
}
