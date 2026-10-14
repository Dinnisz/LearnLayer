//
//  VoiceCanvasPlan.swift
//  LearnLayer
//

import Foundation

/// What the voice canvas shows at one moment: each formula once, the strokes of the
/// marks being said on its glyphs, the graph, and the words lit in the caption.
/// Rects are in the formula's own points, origin at its top left.
enum VoiceCanvasPlan {
    struct Mark: Equatable, Sendable {
        var index: Int
        /// Position of the stroke among the mark's strokes. An arrow has three.
        var part: Int
        var stroke: SpeechMarkLayout.Stroke

        var key: String { "\(index).\(part)" }
    }

    /// A stretch of the caption said while a mark is lit. It is tinted, never underlined.
    struct Span: Equatable, Sendable {
        var index: Int
        var location: Int
        var length: Int
    }

    /// The formulas, each once: the one the marks land on, then any other the
    /// reply writes, from the moment its mark starts.
    static func formulas(drawing: [VoiceDrawingCommand], presented: String?, started: Set<Int>) -> [String] {
        guard !started.isEmpty else { return [] }
        var shown: [String] = []
        if let presented = clean(presented) { shown.append(presented) }
        for (index, command) in drawing.enumerated() where started.contains(index) {
            if case .formula = command.kind, let own = target(of: command, presented: presented), !shown.contains(own) {
                shown.append(own)
            }
        }
        return shown
    }

    /// The formula a mark is drawn on: its own for a formula mark, otherwise the presented one.
    static func target(of command: VoiceDrawingCommand, presented: String?) -> String? {
        if case .formula(let latex) = command.kind, let own = VoiceCheckPlan.backdropLatex(question: "", formulas: [latex]) {
            return clean(own)
        }
        return clean(presented)
    }

    /// Strokes of the lit marks that sit on `latex`, in the order the marks are said.
    static func marks(
        on latex: String,
        drawing: [VoiceDrawingCommand],
        presented: String?,
        spoken: String,
        active: [Int],
        fontSize: Double
    ) -> [Mark] {
        var seen: Set<Int> = []
        var marks: [Mark] = []
        for index in active where drawing.indices.contains(index) && seen.insert(index).inserted {
            let command = drawing[index]
            guard target(of: command, presented: presented) == latex else { continue }
            let strokes = SpeechMarkLayout.strokes(for: command, latex: latex, text: spoken, fontSize: fontSize)
            for (part, stroke) in strokes.enumerated() where stroke.onFormula {
                marks.append(Mark(index: index, part: part, stroke: stroke))
            }
        }
        return marks
    }

    /// True when a mark draws on a formula, so the orb can sit over it.
    static func drawsOnFormula(_ index: Int, drawing: [VoiceDrawingCommand], presented: String?, spoken: String, fontSize: Double) -> Bool {
        guard drawing.indices.contains(index), let latex = target(of: drawing[index], presented: presented) else { return false }
        return SpeechMarkLayout.strokes(for: drawing[index], latex: latex, text: spoken, fontSize: fontSize).contains(where: \.onFormula)
    }

    /// The stroke the orb sits over: an arrow's shaft, otherwise the mark's first stroke.
    static func perchMark(for focus: Int?, in marks: [Mark]) -> Mark? {
        guard let focus else { return nil }
        let own = marks.filter { $0.index == focus }
        return own.first { $0.stroke.kind == .arrow } ?? own.first
    }

    /// The graph on screen: the latest plot whose mark has started.
    static func plot(drawing: [VoiceDrawingCommand], started: Set<Int>) -> Int? {
        drawing.indices.last { index in
            guard started.contains(index), case .plot = drawing[index].kind else { return false }
            return true
        }
    }

    /// The words lit in the caption, one span per lit mention.
    static func caption(cues: [SpeechCue], spoken: String) -> [Span] {
        let length = (spoken as NSString).length
        return cues.compactMap { cue in
            let start = max(0, min(cue.startUTF16, length))
            let end = max(start, min(cue.endUTF16, length))
            guard end > start else { return nil }
            return Span(index: cue.index, location: start, length: end - start)
        }
    }

    /// The glyphs tinted blue: each one under a ring. A formula or a phrase under an
    /// underline keeps its colour, so no mark carries two styles.
    static func tintedAtoms(_ marks: [Mark]) -> [Int] {
        var atoms: [Int] = []
        for atom in ringedSymbols(marks).joined() where !atoms.contains(atom) { atoms.append(atom) }
        return atoms
    }

    /// Each ringed symbol once, as its atoms: one atom, or several written as one (`Δt`).
    static func ringedSymbols(_ marks: [Mark]) -> [[Int]] {
        var symbols: [[Int]] = []
        for mark in marks where mark.stroke.kind == .circle && !mark.stroke.atoms.isEmpty {
            if !symbols.contains(mark.stroke.atoms) { symbols.append(mark.stroke.atoms) }
        }
        return symbols
    }

    /// Padding so a ring's stroke stays inside the formula view, in typeset points.
    struct RingPadding: Equatable, Sendable {
        var left = 0.0
        var top = 0.0
        var right = 0.0
        var bottom = 0.0
    }

    /// Where a stroke is drawn, in view points, on a formula shown `scale` times its
    /// typeset size. `measured` is a typeset symbol's ink and the ring that clears all
    /// other ink, nil when only a tint fits. A glyph's ring comes only from there:
    /// nil when there is none. Other strokes stretch the LaTeX estimate over the view.
    static func placement(
        of stroke: SpeechMarkLayout.Stroke,
        measured: ([Int]) -> (ink: MarkRect, ring: MarkRect?)?,
        estimate bounds: MarkRect,
        viewWidth: Double,
        viewHeight: Double,
        scale: Double,
        fontSize: Double,
        padding: RingPadding = RingPadding()
    ) -> MarkRect? {
        func shifted(_ rect: MarkRect) -> MarkRect {
            MarkRect(x: rect.x + padding.left, y: rect.y + padding.top, width: rect.width, height: rect.height)
        }
        func scaled(_ rect: MarkRect) -> MarkRect {
            MarkRect(x: rect.x * scale, y: rect.y * scale, width: rect.width * scale, height: rect.height * scale)
        }
        switch stroke.kind {
        case .circle where !stroke.atoms.isEmpty:
            return measured(stroke.atoms)?.ring.map { scaled(shifted($0)) }
        case .arrow where stroke.atoms.count == 2:
            if let start = measured([stroke.atoms[0]]), let end = measured([stroke.atoms[1]]) {
                return scaled(SpeechMarkLayout.arrowSpan(from: start.ink, to: end.ink, fontSize: fontSize))
            }
        default:
            break
        }
        return SpeechMarkLayout.placed(rect: stroke.rect, bounds: bounds, proposedWidth: viewWidth, proposedHeight: viewHeight)
    }

    /// The space a placed stroke covers on screen, the pen included.
    static func covered(kind: SpeechMarkLayout.Kind, placed: MarkRect) -> MarkRect {
        let half = PenRing.lineWidth / 2
        switch kind {
        case .circle:
            return PenRing.outerBounds(of: placed)
        case .underline:
            return MarkRect(x: placed.x - 3 - half, y: placed.y, width: placed.width + 7 + half * 2, height: placed.height + 5 + half)
        case .arrow:
            return MarkRect(x: placed.x, y: placed.y + placed.height / 2 - 6 - half, width: placed.width, height: 12 + half * 2)
        }
    }

    /// Where the orb sits over a stroke, in view points: centred over it, above the
    /// formula and the stroke both, and inside the view's width.
    static func perch(over covered: MarkRect, viewWidth: Double) -> MarkRect {
        var spot = VoiceMascot.perch(over: covered, ceiling: 0)
        spot.x = min(max(0, spot.x), max(0, viewWidth - spot.width))
        return spot
    }

    private static func clean(_ latex: String?) -> String? {
        guard let latex else { return nil }
        let trimmed = latex.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
