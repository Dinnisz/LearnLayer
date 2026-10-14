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
    /// Hug a formula that is all words so it can sit inside a sentence.
    /// A typeset formula always hugs its image and shrinks to the column.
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
            MathLabel(latex: Self.resolvingColors(LatexText.normalized(latex)), source: latex, fontSize: fontSize, reportsRenderedSize: reportsRenderedSize)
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
/// stretch of maths an image, on a shared baseline.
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
/// each line's views on one baseline. Each view gets the size it reports,
/// no wider than the line: a word is never cut to "C…", a formula shrinks
/// to the line, and no view is given room it doesn't draw.
struct FlowLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat
    /// Each view's size from its type size, for a view that reports none.
    var estimates: [CGSize] = []

    private func plan(_ width: CGFloat?, _ subviews: Subviews) -> NoteLayout.Plan {
        let limit = width.flatMap { $0.isFinite && $0 > 1 ? Double($0) : nil }
        var sizes: [(width: Double, height: Double)] = []
        var baselines: [Double] = []
        for (index, subview) in subviews.enumerated() {
            var reported = subview.sizeThatFits(.unspecified)
            if let limit, Double(reported.width) > limit {
                reported = subview.sizeThatFits(ProposedViewSize(width: CGFloat(limit), height: nil))
            }
            let estimate = index < estimates.count ? estimates[index] : .zero
            let size = NoteLayout.placedSize(
                estimate: (Double(estimate.width), Double(estimate.height)),
                reported: (Double(reported.width), Double(reported.height)),
                containerWidth: limit
            )
            sizes.append(size)
            let proposal = ProposedViewSize(width: CGFloat(size.width), height: CGFloat(size.height))
            baselines.append(Double(subview.dimensions(in: proposal)[VerticalAlignment.firstTextBaseline]))
        }
        return NoteLayout.plan(
            sizes: sizes, width: limit ?? .infinity, spacing: Double(spacing), lineSpacing: Double(lineSpacing),
            baselines: baselines
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let plan = plan(proposal.width, subviews)
        return CGSize(width: min(proposal.width ?? .infinity, CGFloat(plan.width)), height: CGFloat(plan.height))
    }

    /// Placed by the plan its size was reported from. The frame it gets is
    /// that size on the pixel grid, a hair narrower than a line that filled
    /// the width, and planning again in it wraps the last word below the
    /// height the parent reserved.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = plan(proposal.width, subviews)
        for (index, place) in plan.places.enumerated() where index < subviews.count {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + place.x, y: bounds.minY + place.y),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: place.width, height: place.height)
            )
        }
    }
}

/// Commands TeX has and SwiftMath 1.7.3 lacks, registered before anything is parsed.
enum MathSymbols {
    private static let registered: Void = {
        // `\decimalcomma` (from 20{,}09): a comma that is part of the number,
        // so the digits fuse around it with no space after it.
        if let comma = MTMathAtomFactory.atom(forCharacter: ",") {
            // Ordinary, not a number: SwiftMath restyles number atoms and throws on ",".
            comma.type = .ordinary
            MTMathAtomFactory.add(latexSymbol: "decimalcomma", value: comma)
        }
        // Portuguese function names, spaced as operators like \sin.
        for name in ["sen", "tg", "cotg", "sgn", "arcsen", "arctg"] {
            MTMathAtomFactory.add(latexSymbol: name, value: MTMathAtomFactory.operatorWithName(name, limits: false))
        }
        // SwiftMath 1.7.3 rejects the `\n` prefix when tokenising `\nexists`; register the symbol.
        MTMathAtomFactory.add(latexSymbol: "nexists", value: MTMathAtom(type: .ordinary, value: "\u{2204}"))
    }()

    static func register() { _ = registered }
}

extension MathView {
    /// The formula typesets as the note draws it, instead of falling back to text.
    static func typesets(_ latex: String, fontSize: CGFloat = 13) -> Bool {
        MathLabel.render(withAccents(resolvingColors(LatexText.normalized(latex))), fontSize: fontSize) != nil
    }
}

/// The formula drawn once into an image, which SwiftUI can size exactly.
struct MathLabel: View {
    let latex: String
    /// The solver's own LaTeX, for the readable fallback.
    let source: String
    let fontSize: CGFloat
    var reportsRenderedSize = false

    var body: some View {
        if let typeset = Self.render(MathView.withAccents(latex), fontSize: fontSize) {
            let image = typeset.image
            let baseline = typeset.baseline / max(image.size.height, 1)
            // Its own size, or smaller when the panel or the line is narrower:
            // never cut off, never wider than drawn.
            Image(nsImage: image)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxWidth: image.size.width)
                // Its height follows its width: a crowded column can't squeeze it.
                .fixedSize(horizontal: false, vertical: true)
                // Inside a sentence it sits on the words' baseline, not centred on them.
                .alignmentGuide(.firstTextBaseline) { $0.height * baseline }
                .alignmentGuide(.lastTextBaseline) { $0.height * baseline }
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

    struct Typeset {
        let image: NSImage
        /// From the top of the image down to the formula's baseline.
        let baseline: CGFloat
    }

    private static var cache: [String: Typeset] = [:]

    /// Typeset as `MTMathImage` does, through the label that keeps the
    /// display list, so the baseline is known.
    static func render(_ latex: String, fontSize: CGFloat) -> Typeset? {
        let key = "\(fontSize)|\(latex)"
        if let cached = cache[key] { return cached }
        MathSymbols.register()
        let label = MTMathUILabel(frame: .zero)
        label.fontSize = fontSize
        label.textColor = .white
        label.labelMode = .display
        label.textAlignment = .center
        label.latex = latex
        guard label.error == nil, label.mathList != nil else { return nil }
        var size = label.fittingSize
        guard size.width > 0, size.height > 0 else { return nil }
        // The label centres a formula shorter than half the type size in a
        // box that tall. In an image only as tall as the formula that lowers
        // it past the bottom edge, and "x." loses its foot.
        let contentHeight = max(size.height, fontSize / 2)
        let bottomPad = fontSize * 0.08
        label.frame = CGRect(origin: .zero, size: CGSize(width: size.width, height: contentHeight))
        label.layout()
        guard let display = label.displayList else { return nil }
        let imageSize = CGSize(width: size.width, height: contentHeight + bottomPad)
        let image = NSImage(size: imageSize, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            display.draw(context)
            context.restoreGState()
            return true
        }
        // Baseline from the content box only; padding is transparent below it.
        let typeset = Typeset(image: image, baseline: contentHeight - display.descent)
        cache[key] = typeset
        return typeset
    }
}
#endif
