//
//  VoiceCanvas.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The one drawing of a voice turn: each formula once, the marks being said drawn
/// on its glyphs, the graph when the tutor plots one, and the words with the ones
/// being said tinted blue. Each thing gets one style: a ringed, tinted glyph; an
/// underlined formula or phrase; a tinted word.
struct VoiceCanvas: View {
    let reply: VoiceTutorReply
    /// The question on screen. Its equation is the formula when the reply writes none.
    var question = ""
    let started: Set<Int>
    let active: [Int]
    let cues: [SpeechCue]
    let graphs: VoiceGraphSession
    /// The orb, when it sits over the mark it is explaining. Nil leaves it in the header.
    var orb: MascotFrame? = nil
    var orbSpace: Namespace.ID? = nil
    /// Room above each formula for the orb. Zero when it never leaves the header.
    var band: Double = VoiceMascot.perchBand
    /// False draws each stroke whole, for still frames.
    var traces = true
    var fontSize = 22.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var presented: String? {
        reply.presentedFormula(question: question)
    }

    var body: some View {
        let presented = self.presented
        VStack(alignment: .leading, spacing: 16) {
            ForEach(VoiceCanvasPlan.formulas(drawing: reply.drawing, presented: presented, started: started), id: \.self) { latex in
                let marks = VoiceCanvasPlan.marks(
                    on: latex, drawing: reply.drawing, presented: presented, spoken: reply.spoken,
                    active: active, fontSize: fontSize
                )
                VoiceFormula(
                    latex: latex,
                    marks: marks,
                    perch: orb == nil ? nil : VoiceCanvasPlan.perchMark(for: active.last, in: marks),
                    orb: orb,
                    orbSpace: orbSpace,
                    band: band,
                    traces: traces,
                    fontSize: fontSize
                )
            }
            if let index = VoiceCanvasPlan.plot(drawing: reply.drawing, started: started) {
                plot(reply.drawing[index], lit: active.contains(index))
                    .id(index)
            }
            if !reply.spoken.isEmpty {
                caption
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .easeOut(duration: 0.3), value: active)
    }

    @ViewBuilder
    private func plot(_ command: VoiceDrawingCommand, lit: Bool) -> some View {
        if case .plot(let expression, let variable, let xMin, let xMax) = command.kind {
            if let graph = FunctionPlot.make(expression: expression, variable: variable, xMin: xMin, xMax: xMax) {
                CurveGraphView(graph: graph, session: graphs, spotlight: lit ? command.point : nil)
                    .frame(height: 220)
            } else {
                MathView(latex: expression, fontSize: 20)
            }
        }
    }

    private var caption: some View {
        var text = AttributedString(reply.spoken)
        for span in VoiceCanvasPlan.caption(cues: cues, spoken: reply.spoken) {
            guard let range = Range(NSRange(location: span.location, length: span.length), in: text) else { continue }
            text[range].foregroundColor = Color.accentColor
        }
        return Text(text)
            .font(.system(size: 15))
            .foregroundStyle(.white.opacity(0.8))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// One formula at its typeset size, with the lit strokes on its glyphs and a
/// circled glyph tinted blue.
private struct VoiceFormula: View {
    let latex: String
    let marks: [VoiceCanvasPlan.Mark]
    let perch: VoiceCanvasPlan.Mark?
    let orb: MascotFrame?
    let orbSpace: Namespace.ID?
    let band: Double
    let traces: Bool
    let fontSize: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The symbol whose neighbours last moved aside, so they can slide back.
    @State private var spreadSymbol: [Int]?
    /// The symbol whose neighbours are aside right now, as animated.
    @State private var openSymbol: [Int]?

    /// The ringed symbol whose ring needs the neighbours to move aside.
    private var crowded: [Int]? {
        VoiceCanvasPlan.ringedSymbols(marks)
            .first { TypesetInk.layers(atoms: $0, in: latex, fontSize: fontSize) != nil }
    }

    var body: some View {
        let crowded = self.crowded
        let atom = crowded ?? spreadSymbol
        let layers = atom.flatMap { TypesetInk.layers(atoms: $0, in: latex, fontSize: fontSize) }
        MathView(latex: latex, fontSize: fontSize)
            .fixedSize(horizontal: true, vertical: true)
            .opacity(layers == nil ? 1 : 0)
            .animation(nil, value: layers == nil)
            .overlay {
                if let atom, let layers, let glyph = TypesetInk.glyph(atoms: atom, in: latex, fontSize: fontSize) {
                    GeometryReader { proxy in
                        spread(layers, of: glyph, open: isOpen(atom, crowded: crowded), in: proxy.size)
                    }
                    .transition(.identity)
                }
            }
            .overlay {
                GeometryReader { proxy in
                    ink(in: proxy.size)
                }
            }
            .padding(.top, band)
            .onAppear { open(crowded) }
            .onChange(of: crowded) { _, next in open(next) }
    }

    /// Still frames and Reduce Motion show the spacing at once, with no slide.
    private func isOpen(_ symbol: [Int], crowded: [Int]?) -> Bool {
        if !traces || reduceMotion { return crowded == symbol }
        return openSymbol == symbol
    }

    private func open(_ symbol: [Int]?) {
        if let symbol { spreadSymbol = symbol }
        openSymbol = symbol
    }

    /// The formula once per part, each masked to it: the sides moved apart, and the
    /// symbol moved off a bar when it has to be.
    private func spread(_ layers: TypesetInk.Layers, of glyph: TypesetInk.Glyph, open: Bool, in size: CGSize) -> some View {
        let scale = viewScale(size)
        var parts: [(image: NSImage, x: Double, y: Double)] = [
            (layers.left, open ? -glyph.spread.left * scale : 0, 0),
            (layers.middle, 0, 0),
            (layers.right, open ? glyph.spread.right * scale : 0, 0),
        ]
        if let own = layers.own { parts.append((own, 0, open ? glyph.lift * scale : 0)) }
        return ZStack(alignment: .topLeading) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                MathView(latex: latex, fontSize: fontSize)
                    .fixedSize(horizontal: true, vertical: true)
                    .frame(width: size.width, height: size.height)
                    .mask { Image(nsImage: part.image).resizable().interpolation(.none) }
                    .offset(x: CGFloat(part.x), y: CGFloat(part.y))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(traces && !reduceMotion ? .spring(response: 0.35, dampingFraction: 0.85) : nil, value: open)
    }

    /// View points per typeset point.
    private func viewScale(_ size: CGSize) -> Double {
        let natural = TypesetInk.size(of: latex, fontSize: fontSize)
        return natural.map { Double(size.width) / max(Double($0.width), 1) } ?? 1
    }

    /// How far a tinted symbol has moved down off its bar, in view points, so the tint stays on it.
    private func tintLift(_ symbol: [Int], scale: Double) -> Double {
        guard let glyph = TypesetInk.glyph(atoms: symbol, in: latex, fontSize: fontSize), glyph.lift != 0,
              isOpen(symbol, crowded: crowded) else { return 0 }
        return glyph.lift * scale
    }

    private func ringPadding() -> VoiceCanvasPlan.RingPadding {
        let margin = PenRing.lineWidth / 2 + 1
        guard let size = TypesetInk.size(of: latex, fontSize: fontSize) else { return VoiceCanvasPlan.RingPadding() }
        var pad = VoiceCanvasPlan.RingPadding()
        for symbol in VoiceCanvasPlan.ringedSymbols(marks) {
            guard let glyph = TypesetInk.glyph(atoms: symbol, in: latex, fontSize: fontSize),
                  let ring = glyph.drawnRing else { continue }
            let outer = PenRing.outerBounds(of: ring)
            pad.left = max(pad.left, max(0, margin - outer.x))
            pad.top = max(pad.top, max(0, margin - outer.y))
            pad.right = max(pad.right, max(0, outer.x + outer.width + margin - size.width))
            pad.bottom = max(pad.bottom, max(0, outer.y + outer.height + margin - size.height))
        }
        return pad
    }

    private func ink(in size: CGSize) -> some View {
        let scale = viewScale(size)
        let padding = ringPadding()
        let padW = (padding.left + padding.right) * scale
        let padH = (padding.top + padding.bottom) * scale
        let bounds = FormulaTerms.bounds(in: latex, fontSize: fontSize)
        var glyphs: [[Int]: (ink: MarkRect, ring: MarkRect?)] = [:]
        let symbols = VoiceCanvasPlan.ringedSymbols(marks) + marks.flatMap(\.stroke.atoms).map { [$0] }
        for symbol in symbols where glyphs[symbol] == nil {
            if let glyph = TypesetInk.glyph(atoms: symbol, in: latex, fontSize: fontSize) {
                glyphs[symbol] = (glyph.ink, glyph.drawnRing)
            }
        }
        let placed = marks.map { mark in
            VoiceCanvasPlan.placement(
                of: mark.stroke, measured: { glyphs[$0] }, estimate: bounds,
                viewWidth: Double(size.width), viewHeight: Double(size.height), scale: scale, fontSize: fontSize,
                padding: padding
            )
        }
        var tinted: [(image: NSImage, lift: Double)] = []
        for symbol in VoiceCanvasPlan.ringedSymbols(marks) {
            guard let image = TypesetInk.tint(atoms: symbol, in: latex, fontSize: fontSize, color: MathView.accentHex) else { continue }
            tinted.append((image, tintLift(symbol, scale: scale)))
        }
        return ZStack(alignment: .topLeading) {
            ForEach(Array(tinted.enumerated()), id: \.offset) { _, tint in
                Image(nsImage: tint.image)
                    .resizable()
                    .frame(width: size.width, height: size.height)
                    .offset(x: CGFloat(padding.left * scale), y: CGFloat(padding.top * scale + tint.lift))
                    .animation(traces && !reduceMotion ? .spring(response: 0.35, dampingFraction: 0.85) : nil, value: tint.lift)
            }
            ForEach(Array(marks.enumerated()), id: \.element.key) { offset, mark in
                if let box = placed[offset] {
                    let glyph = mark.stroke.kind == .circle
                    let width = glyph ? box.width : max(box.width, 10)
                    let height = glyph ? box.height : max(box.height, 10)
                    PenStroke(kind: mark.stroke.kind, traces: traces, lineWidth: PenRing.lineWidth * scale)
                        .frame(width: CGFloat(width), height: CGFloat(height))
                        .position(x: CGFloat(box.x + width / 2), y: CGFloat(box.y + height / 2))
                        .transition(.opacity)
                }
            }
            if let orb, let perch, let at = marks.firstIndex(of: perch),
               let over = perchArea(perch, placed: placed[at], ink: perch.stroke.atoms.isEmpty ? nil : glyphs[perch.stroke.atoms]?.ink, scale: scale) {
                let spot = VoiceCanvasPlan.perch(over: over, viewWidth: Double(size.width))
                VoiceMascotView(frame: orb)
                    .orbGeometry(orbSpace)
                    .position(x: CGFloat(spot.x + spot.width / 2), y: CGFloat(spot.y + spot.height / 2))
            }
        }
        .frame(width: size.width + CGFloat(padW), height: size.height + CGFloat(padH), alignment: .topLeading)
        .allowsHitTesting(false)
    }

    /// What the orb sits over: the stroke, or the tinted glyph when it has no ring.
    private func perchArea(_ mark: VoiceCanvasPlan.Mark, placed: MarkRect?, ink: MarkRect?, scale: Double) -> MarkRect? {
        if let placed { return VoiceCanvasPlan.covered(kind: mark.stroke.kind, placed: placed) }
        guard let ink else { return nil }
        return MarkRect(x: ink.x * scale, y: ink.y * scale, width: ink.width * scale, height: ink.height * scale)
    }
}

/// One pen stroke, drawn as it appears, or faded in when Reduce Motion is on.
private struct PenStroke: View {
    let kind: SpeechMarkLayout.Kind
    let traces: Bool
    /// The pen in view points: `PenRing.lineWidth` at the formula's scale, so a ring's gap is the one measured.
    var lineWidth = PenRing.lineWidth

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var progress: CGFloat

    init(kind: SpeechMarkLayout.Kind, traces: Bool, lineWidth: Double = PenRing.lineWidth) {
        self.kind = kind
        self.traces = traces
        self.lineWidth = lineWidth
        _progress = State(initialValue: traces ? 0 : 1)
    }

    var body: some View {
        shape
            .trim(from: 0, to: reduceMotion ? 1 : progress)
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: CGFloat(lineWidth), lineCap: .round, lineJoin: .round))
            .opacity(reduceMotion ? progress : 1)
            .onAppear {
                guard progress < 1 else { return }
                withAnimation(reduceMotion ? .easeIn(duration: 0.25) : .easeOut(duration: 0.45)) {
                    progress = 1
                }
            }
    }

    private var shape: AnyShape {
        switch kind {
        case .circle: AnyShape(HandDrawnCircle())
        case .underline: AnyShape(HandDrawnUnderline())
        case .arrow: AnyShape(HandDrawnArrow())
        }
    }
}

extension View {
    /// The orb is one view moving between the header and the mark, when there is a namespace to match in.
    @ViewBuilder
    func orbGeometry(_ space: Namespace.ID?) -> some View {
        if let space {
            matchedGeometryEffect(id: "voiceOrb", in: space)
        } else {
            self
        }
    }
}
