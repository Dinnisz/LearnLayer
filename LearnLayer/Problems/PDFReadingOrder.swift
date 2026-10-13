//
//  PDFReadingOrder.swift
//  LearnLayer
//

import Foundation

/// Puts a line of PDF glyphs back into left-to-right order. Exam maths is
/// often stored backwards inside one line ("[-1, 0]" comes out "]0 ,1-["),
/// while the rest of the line is already in reading order.
enum PDFReadingOrder {
    struct Glyph {
        var x: Double
        var y: Double
        var character: String
    }

    /// The line as stored, unless a bracket run is out of x-order, in which
    /// case the whole line is sorted left to right.
    static func reorder(_ glyphs: [Glyph]) -> String {
        let raw = glyphs.map(\.character).joined()
        guard raw.contains(where: { "[]@".contains($0) }), isOutOfOrder(glyphs) else { return raw }
        return glyphs.sorted { $0.x < $1.x }.map(\.character).joined()
    }

    /// A glyph sits to the left of one that was stored before it.
    private static func isOutOfOrder(_ glyphs: [Glyph]) -> Bool {
        var last = -Double.greatestFiniteMagnitude
        for glyph in glyphs where glyph.character != " " {
            if glyph.x + 0.4 < last { return true }
            last = max(last, glyph.x)
        }
        return false
    }
}
