//
//  PageThumbnail.swift
//  LearnLayer
//

import SwiftUI

/// A drawn stand-in for the first page of a PDF: header bars, paragraphs and one small motif
/// that belongs to the subject (a curve, a wave, cells, a quotation mark, a tree of ideas).
/// Always white paper, like a real page, so it reads on dark and light alike.
struct PageThumbnail: View {
    let subject: BrainSubject
    let kind: BrainDocumentKind
    let seed: Int
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        Canvas { context, size in
            draw(&context, size: size, palette: palette)
        }
        .aspectRatio(0.72, contentMode: .fit)
        .background(palette.paper, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .strokeBorder(Color.black.opacity(0.12), lineWidth: 0.5)
        }
        .accessibilityHidden(true)
    }

    // MARK: Drawing

    private func draw(_ context: inout GraphicsContext, size: CGSize, palette: BrainPalette) {
        var rng = SeededGenerator(seed: UInt64(truncatingIfNeeded: seed) &+ 0x9E37)
        let w = size.width, h = size.height
        let ink = palette.paperInk
        let m = w * 0.11
        func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ color: Color, _ alpha: Double) {
            context.fill(
                Path(roundedRect: CGRect(x: x, y: y, width: width, height: height), cornerRadius: height / 2),
                with: .color(color.opacity(alpha))
            )
        }

        // Header: a coloured band for exams, a plain title for the rest.
        var y = h * 0.075
        if kind == .exam {
            bar(0, 0, w, h * 0.028, subject.color, 1)
            y = h * 0.095
            bar(m, y, w * 0.46, h * 0.026, ink, 0.82)
            bar(m, y + h * 0.04, w * 0.28, h * 0.015, ink, 0.35)
            y += h * 0.11
        } else {
            bar(m, y, w * (kind == .notes ? 0.38 : 0.55), h * 0.03, ink, 0.82)
            y += h * 0.075
        }

        // Body: a paragraph, the motif, another paragraph.
        func paragraph(lines: Int, numbered: Bool = false) {
            for line in 0..<lines {
                let last = line == lines - 1
                let width = (w - 2 * m) * (last ? CGFloat.random(in: 0.35...0.6, using: &rng) : CGFloat.random(in: 0.86...1, using: &rng))
                let x = m + (numbered ? w * 0.07 : 0)
                bar(x, y, width - (numbered ? w * 0.07 : 0), h * 0.014, ink, 0.28)
                y += h * 0.032
            }
            y += h * 0.02
        }

        switch kind {
        case .exam:
            paragraph(lines: 3)
            motif(&context, rect: CGRect(x: m, y: y, width: w - 2 * m, height: h * 0.27), rng: &rng)
            y += h * 0.27 + h * 0.035
            paragraph(lines: 4)
        case .worksheet:
            for n in 0..<3 {
                context.fill(Path(ellipseIn: CGRect(x: m, y: y - h * 0.004, width: w * 0.055, height: w * 0.055)), with: .color(subject.color.opacity(0.85)))
                _ = n
                paragraph(lines: 2, numbered: true)
                if n == 1 { motif(&context, rect: CGRect(x: m + w * 0.07, y: y, width: (w - 2 * m) * 0.6, height: h * 0.16), rng: &rng); y += h * 0.19 }
            }
        case .notes:
            // Highlighter strip and wavy handwriting.
            for line in 0..<7 {
                if line == 2 { bar(m, y - h * 0.004, w * 0.42, h * 0.026, subject.color, 0.28) }
                var path = Path()
                let x0 = m, x1 = m + (w - 2 * m) * (line % 3 == 2 ? 0.55 : 0.95)
                path.move(to: CGPoint(x: x0, y: y))
                var x = x0
                while x < x1 {
                    x += w * 0.035
                    path.addQuadCurve(to: CGPoint(x: x + w * 0.02, y: y), control: CGPoint(x: x, y: y + (Int(x) % 2 == 0 ? -h * 0.012 : h * 0.012)))
                    x += w * 0.02
                }
                context.stroke(path, with: .color(line < 2 ? subject.color.opacity(0.9) : ink.opacity(0.45)), lineWidth: max(0.8, w * 0.007))
                y += h * 0.04
            }
            motif(&context, rect: CGRect(x: m, y: y + h * 0.01, width: w - 2 * m, height: h * 0.2), rng: &rng)
        }
    }

    private func motif(_ context: inout GraphicsContext, rect: CGRect, rng: inout SeededGenerator) {
        let line = max(1, rect.width * 0.012)
        let variant = Int(seed.magnitude % 3)
        let color = subject.color
        let axis = Color(white: 0.55).opacity(0.7)
        switch subject {
        case .maths, .english:
            var axes = Path()
            axes.move(to: CGPoint(x: rect.minX, y: rect.maxY)); axes.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            axes.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY)); axes.addLine(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.maxY))
            context.stroke(axes, with: .color(axis), lineWidth: line * 0.8)
            switch variant {
            case 0:
                var curve = Path()
                for i in 0...40 {
                    let t = Double(i) / 40
                    let px = rect.minX + rect.width * CGFloat(t)
                    let py = rect.maxY - rect.height * CGFloat(0.12 + 0.8 * (1 - pow(2 * t - 1, 2)) * (0.75 + 0.2 * t))
                    if i == 0 { curve.move(to: CGPoint(x: px, y: py)) } else { curve.addLine(to: CGPoint(x: px, y: py)) }
                }
                context.stroke(curve, with: .color(color), style: StrokeStyle(lineWidth: line * 1.6, lineCap: .round, lineJoin: .round))
            case 1:
                // an exponential rising from the axis, with its asymptote dashed
                var curve = Path()
                for i in 0...40 {
                    let t = Double(i) / 40
                    let px = rect.minX + rect.width * (0.12 + 0.88 * CGFloat(t))
                    let py = rect.maxY - rect.height * CGFloat(0.08 + 0.85 * (exp(2.6 * t) - 1) / (exp(2.6) - 1))
                    if i == 0 { curve.move(to: CGPoint(x: px, y: py)) } else { curve.addLine(to: CGPoint(x: px, y: py)) }
                }
                context.stroke(curve, with: .color(color), style: StrokeStyle(lineWidth: line * 1.6, lineCap: .round))
                var dash = Path(); dash.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.1)); dash.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.1))
                context.stroke(dash, with: .color(axis), style: StrokeStyle(lineWidth: line * 0.8, dash: [3, 3]))
            default:
                // a histogram
                let heights: [CGFloat] = [0.25, 0.5, 0.82, 0.62, 0.36, 0.18]
                let bw = rect.width * 0.12
                for (i, hgt) in heights.enumerated() {
                    let x = rect.minX + rect.width * 0.18 + CGFloat(i) * (bw + rect.width * 0.02)
                    context.fill(Path(roundedRect: CGRect(x: x, y: rect.maxY - rect.height * hgt, width: bw, height: rect.height * hgt), cornerRadius: 1.5), with: .color(color.opacity(0.35 + 0.6 * Double(hgt))))
                }
            }
        case .physicsChemistry:
            if variant == 1 {
                // a v–t graph: straight rise, plateau, fall
                var vt = Path()
                vt.move(to: CGPoint(x: rect.minX + rect.width * 0.1, y: rect.maxY))
                vt.addLine(to: CGPoint(x: rect.minX + rect.width * 0.4, y: rect.minY + rect.height * 0.15))
                vt.addLine(to: CGPoint(x: rect.minX + rect.width * 0.7, y: rect.minY + rect.height * 0.15))
                vt.addLine(to: CGPoint(x: rect.minX + rect.width * 0.95, y: rect.maxY))
                context.stroke(vt, with: .color(color), style: StrokeStyle(lineWidth: line * 1.6, lineCap: .round, lineJoin: .round))
                var base = Path(); base.move(to: CGPoint(x: rect.minX, y: rect.maxY)); base.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                context.stroke(base, with: .color(axis), lineWidth: line * 0.8)
                return
            }
            var wave = Path()
            for i in 0...60 {
                let t = Double(i) / 60
                let px = rect.minX + rect.width * CGFloat(t)
                let py = rect.midY - rect.height * 0.32 * CGFloat(sin(t * .pi * 5) * (1 - 0.35 * t))
                if i == 0 { wave.move(to: CGPoint(x: px, y: py)) } else { wave.addLine(to: CGPoint(x: px, y: py)) }
            }
            context.stroke(wave, with: .color(color), style: StrokeStyle(lineWidth: line * 1.6, lineCap: .round))
            var base = Path(); base.move(to: CGPoint(x: rect.minX, y: rect.midY)); base.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            context.stroke(base, with: .color(axis), lineWidth: line * 0.8)
        case .biologyGeology:
            let r = rect.height * 0.3
            for (i, dx) in [0.25, 0.5, 0.75].enumerated() {
                let c = CGPoint(x: rect.minX + rect.width * dx, y: rect.midY + (i == 1 ? -r * 0.35 : r * 0.25))
                context.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(color), lineWidth: line * 1.4)
                context.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.35, y: c.y - r * 0.35, width: r * 0.7, height: r * 0.7)), with: .color(color.opacity(0.55)))
            }
        case .portuguese:
            let t = Text(verbatim: "“").font(.system(size: rect.height * 1.3, weight: .bold, design: .serif)).foregroundStyle(color.opacity(0.85))
            context.draw(t, at: CGPoint(x: rect.minX + rect.height * 0.35, y: rect.midY + rect.height * 0.28))
            for i in 0..<3 {
                let wd = rect.width * (i == 2 ? 0.3 : 0.55)
                context.fill(Path(roundedRect: CGRect(x: rect.minX + rect.height * 0.8, y: rect.midY - rect.height * 0.18 + CGFloat(i) * rect.height * 0.22, width: wd, height: max(1.5, rect.height * 0.07)), cornerRadius: 2), with: .color(Color(white: 0.5).opacity(0.45)))
            }
        case .philosophy:
            let top = CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.14)
            let kids = [0.2, 0.5, 0.8].map { CGPoint(x: rect.minX + rect.width * $0, y: rect.maxY - rect.height * 0.16) }
            var edges = Path()
            for k in kids { edges.move(to: top); edges.addLine(to: k) }
            context.stroke(edges, with: .color(axis), lineWidth: line)
            for p in [top] + kids {
                let r = rect.height * 0.11
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(color))
            }
        }
    }
}

/// Small, fast, repeatable random numbers: the same document always draws the same page.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0xA5A5_A5A5 : seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

extension String {
    /// A stable number from a string (unlike `hashValue`, which changes on every launch).
    var stableSeed: Int { unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) } }
}
