//
//  MathView.swift
//  LearnLayer
//

import AppKit
import SwiftUI

#if canImport(SwiftMath)
import SwiftMath
#endif

/// A typeset LaTeX formula in white, with \color{accent}{…} in the system
/// accent blue and \color{second}{…} in a soft white. Until the SwiftMath
/// package is added, it falls back to the LaTeX source as plain text.
struct MathView: View {
    let latex: String
    var fontSize: CGFloat = 20

    var body: some View {
        #if canImport(SwiftMath)
        if let rows = LatexText.tableRows(latex) {
            // A variation or sign table: a grid of typeset cells.
            Grid(horizontalSpacing: 18, verticalSpacing: 8) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            MathView(latex: cell.isEmpty ? "\\;" : cell, fontSize: fontSize * 0.8)
                        }
                    }
                    if index == 0 { Divider().overlay(Color.white.opacity(0.4)) }
                }
            }
        } else if LatexText.isProse(latex) {
            // Words, not maths: wrapped in the interface font, never cut off.
            Text(verbatim: LatexText.unicode(latex))
                .font(.system(size: fontSize * 0.75))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            MathLabel(latex: Self.resolvingColors(LatexText.normalized(latex)), source: latex, fontSize: fontSize)
                // With no box behind it, a soft shadow keeps it clear of the blurred page.
                .shadow(color: .black.opacity(0.7), radius: 4)
        }
        #else
        Text(verbatim: latex)
            .font(.system(size: fontSize * 0.8, design: .monospaced))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
        #endif
    }

    /// LaTeX accents (\'e, \~a, \c{c}) as the letters themselves, which the
    /// renderer reads inside \text{}.
    static func withAccents(_ latex: String) -> String {
        var text = latex
        // As regular expressions: a backslash, then the accent.
        let marks: [(String, String)] = [
            (#"\\'"#, "\u{0301}"), (#"\\`"#, "\u{0300}"), (#"\\~"#, "\u{0303}"), (#"\\\^"#, "\u{0302}"), (#"\\""#, "\u{0308}"),
        ]
        for (command, mark) in marks {
            // \'e and \'{e}
            text = text.replacingOccurrences(of: command + #"\{?([A-Za-z])\}?"#, with: "$1" + mark, options: .regularExpression)
        }
        text = text.replacingOccurrences(of: #"\\c\{?([cC])\}?"#, with: "$1\u{0327}", options: .regularExpression)
        return text.precomposedStringWithCanonicalMapping
    }

    /// Readable Unicode for LaTeX the renderer can't draw (see `LatexText.unicode`).
    static func plainText(_ latex: String) -> String {
        LatexText.unicode(latex)
    }

    /// Our colour names, as the hex colours the renderer understands.
    static func resolvingColors(_ latex: String) -> String {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        let hex = String(
            format: "#%02X%02X%02X",
            Int(accent.redComponent * 255), Int(accent.greenComponent * 255), Int(accent.blueComponent * 255)
        )
        return latex
            .replacingOccurrences(of: "\\color{accent}", with: "\\color{\(hex)}")
            .replacingOccurrences(of: "\\color{second}", with: "\\color{#B8B8B8}")
            .replacingOccurrences(of: "\\textcolor{accent}", with: "\\color{\(hex)}")
            .replacingOccurrences(of: "\\textcolor{second}", with: "\\color{#B8B8B8}")
    }
}

#if canImport(SwiftMath)
/// The formula drawn once into an image, which SwiftUI can size exactly.
private struct MathLabel: View {
    let latex: String
    /// The solver's own LaTeX, for the readable fallback.
    let source: String
    let fontSize: CGFloat

    var body: some View {
        if let image = Self.render(MathView.withAccents(latex), fontSize: fontSize) {
            // Its own size, or smaller when the panel is narrower: never cut off.
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: image.size.width)
                // Its height follows its width: a crowded column can't squeeze it.
                .fixedSize(horizontal: false, vertical: true)
        } else {
            // LaTeX the renderer can't read: readable Unicode, never code.
            Text(verbatim: LatexText.unicode(source))
                .font(.system(size: fontSize * 0.85))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private static var cache: [String: NSImage] = [:]

    static func render(_ latex: String, fontSize: CGFloat) -> NSImage? {
        let key = "\(fontSize)|\(latex)"
        if let cached = cache[key] { return cached }
        let math = MTMathImage(latex: latex, fontSize: fontSize, textColor: .white, labelMode: .display, textAlignment: .center)
        let (error, image) = math.asImage()
        guard error == nil, let image else { return nil }
        cache[key] = image
        return image
    }
}
#endif
