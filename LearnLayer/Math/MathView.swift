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
#if DEBUG
/// How far the last measured formula was squeezed to fit its column.
/// 1 means it was drawn at the size it was asked for.
enum RenderedMath {
    nonisolated(unsafe) static var scale: CGFloat = 1

    static func reset() { scale = 1 }
}
#endif

struct MathView: View {
    let latex: String
    var fontSize: CGFloat = 20
    /// The stage check reads the size this formula was actually drawn at.
    var reportsRenderedSize = false
    /// Hug the formula so it can sit inside a sentence. A block formula still
    /// shrinks to the column.
    var inline = false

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
                .fixedSize(horizontal: inline, vertical: true)
                .frame(maxWidth: inline ? nil : .infinity, alignment: .leading)
                .onAppear { report(scale: 1) }
        } else if let pieces = LatexText.accentedTextPieces(MathView.withAccents(latex)) {
            // Accented words in a text font, the maths between them typeset.
            WordsAndMath(pieces: pieces, fontSize: fontSize)
                .shadow(color: .black.opacity(0.7), radius: 4)
        } else {
            MathLabel(latex: Self.resolvingColors(LatexText.normalized(latex)), source: latex, fontSize: fontSize, reportsRenderedSize: reportsRenderedSize, inline: inline)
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

    private func report(scale: CGFloat) {
        #if DEBUG
        guard reportsRenderedSize else { return }
        RenderedMath.scale = scale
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
/// Words and formulas in one wrapping line: each word a piece of text, each
/// stretch of maths an image, centred on a shared line.
private struct WordsAndMath: View {
    let pieces: [(isText: Bool, content: String)]
    let fontSize: CGFloat

    var body: some View {
        FlowLayout(spacing: fontSize * 0.28, lineSpacing: fontSize * 0.25) {
            ForEach(Array(pieces.enumerated()), id: \.offset) { _, piece in
                if piece.isText {
                    ForEach(Array(piece.content.split(separator: " ").enumerated()), id: \.offset) { _, word in
                        Text(verbatim: String(word))
                            .font(.custom("STIXTwoText", size: fontSize * 0.98))
                            .foregroundStyle(.white)
                            .fixedSize()
                    }
                } else {
                    MathLabel(
                        latex: MathView.resolvingColors(LatexText.normalized(piece.content)),
                        source: piece.content, fontSize: fontSize, reportsRenderedSize: false
                    )
                }
            }
        }
    }
}

/// Views left to right, wrapping to a new line when the width runs out;
/// each line's views centred on one another.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat

    private func lines(_ proposal: ProposedViewSize, _ subviews: Subviews) -> [[(index: Int, size: CGSize)]] {
        let width = proposal.width ?? .infinity
        var lines: [[(index: Int, size: CGSize)]] = [[]]
        var used: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            var size = subview.sizeThatFits(.unspecified)
            if size.width > width {
                size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            }
            if !lines[lines.count - 1].isEmpty, used + spacing + size.width > width {
                lines.append([])
                used = 0
            }
            used += (lines[lines.count - 1].isEmpty ? 0 : spacing) + size.width
            lines[lines.count - 1].append((index, size))
        }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(proposal, subviews)
        let width = lines.map { line in line.reduce(0) { $0 + $1.size.width } + spacing * CGFloat(max(0, line.count - 1)) }.max() ?? 0
        let height = lines.reduce(0) { $0 + ($1.map(\.size.height).max() ?? 0) } + lineSpacing * CGFloat(max(0, lines.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(ProposedViewSize(width: bounds.width, height: nil), subviews) {
            let height = line.map(\.size.height).max() ?? 0
            var x = bounds.minX
            for item in line {
                subviews[item.index].place(at: CGPoint(x: x, y: y + height / 2), anchor: .leading,
                                           proposal: ProposedViewSize(item.size))
                x += item.size.width + spacing
            }
            y += height + lineSpacing
        }
    }
}

/// Commands TeX has and SwiftMath 1.7.3 lacks, registered before anything is parsed.
enum MathSymbols {
    private static let registered: Void = {
        // `\decimalcomma` (from 20{,}09): a comma that is part of the number,
        // so the digits fuse around it with no space after it.
        if let comma = MTMathAtomFactory.atom(forCharacter: ",") {
            comma.type = .number
            MTMathAtomFactory.add(latexSymbol: "decimalcomma", value: comma)
        }
        // Portuguese function names, spaced as operators like \sin.
        for name in ["sen", "tg", "cotg", "sgn", "arcsen", "arctg"] {
            MTMathAtomFactory.add(latexSymbol: name, value: MTMathAtomFactory.operatorWithName(name, limits: false))
        }
    }()

    static func register() { _ = registered }
}

/// The formula drawn once into an image, which SwiftUI can size exactly.
private struct MathLabel: View {
    let latex: String
    /// The solver's own LaTeX, for the readable fallback.
    let source: String
    let fontSize: CGFloat
    var reportsRenderedSize = false
    var inline = false

    var body: some View {
        if let image = Self.render(MathView.withAccents(latex), fontSize: fontSize) {
            // Its own size, or smaller when the panel is narrower: never cut off.
            // Inline, the image keeps that size so a sentence can flow around it.
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: image.size.width)
                .frame(width: inline ? image.size.width : nil, height: inline ? image.size.height : nil)
                // Its height follows its width: a crowded column can't squeeze it.
                .fixedSize(horizontal: inline, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                    #if DEBUG
                    guard reportsRenderedSize else { return }
                    let next = width / max(image.size.width, 1)
                    guard width > 1, next.isFinite else { return }
                    RenderedMath.scale = min(RenderedMath.scale, next)
                    #endif
                }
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
        MathSymbols.register()
        let math = MTMathImage(latex: latex, fontSize: fontSize, textColor: .white, labelMode: .display, textAlignment: .center)
        let (error, image) = math.asImage()
        guard error == nil, let image else { return nil }
        cache[key] = image
        return image
    }
}
#endif
