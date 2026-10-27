//
//  VoiceCanvas.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The one drawing of a voice turn: each formula once, shown as it is said, the marks
/// being said on its glyphs, and the graph when the tutor plots one. There is no text:
/// what is said is heard. A formula already on screen (in the statement or the solution)
/// is never written again: it is only highlighted where it is. Nothing is traced by a
/// pen: formulas and marks fade in. Each thing gets one style: a single symbol is tinted
/// and circled, a whole formula is underlined, and never both.
struct VoiceCanvas: View {
    let reply: VoiceTutorReply
    /// The question on screen. Its equation is the formula when the reply writes none.
    var question = ""
    let started: Set<Int>
    let active: [Int]
    /// Kept for callers that pass the cues; the canvas shows no text.
    var cues: [SpeechCue] = []
    let graphs: VoiceGraphSession
    /// Seconds the words of each lit mark take. A stroke is drawn over that time.
    var spans: [Int: Double] = [:]
    /// The orb, when it goes to the mark it is explaining. Nil leaves it in its corner.
    var orb: MascotFrame? = nil
    var orbSpace: Namespace.ID? = nil
    /// Room above each formula for the orb. Zero when it never leaves its corner.
    var band: Double = VoiceMascot.perchBand
    /// False shows each mark at once, for still frames.
    var traces = true
    /// What the stage already shows (statement, steps, answer): formulas in it are not written again.
    var onScreen: [String] = []
    var fontSize = 22.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var presented: String? {
        reply.presentedFormula(question: question)
    }

    var body: some View {
        let presented = self.presented
        VStack(alignment: .leading, spacing: 16) {
            ForEach(VoiceCanvasPlan.formulas(drawing: reply.drawing, presented: presented, started: started, onScreen: onScreen), id: \.self) { latex in
                let marks = HighlightRules.exclusive(VoiceCanvasPlan.marks(
                    on: latex, drawing: reply.drawing, presented: presented, spoken: reply.spoken,
                    active: active, fontSize: fontSize
                ))
                VoiceFormula(
                    latex: latex,
                    marks: marks,
                    perch: orb == nil ? nil : VoiceCanvasPlan.perchMark(for: active.last, in: marks),
                    orb: orb,
                    orbSpace: orbSpace,
                    band: band,
                    traces: traces,
                    spans: spans,
                    fontSize: fontSize
                )
            }
            if let index = VoiceCanvasPlan.plot(drawing: reply.drawing, started: started) {
                plot(reply.drawing[index], lit: active.contains(index))
                    .id(index)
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
                    .overlay(alignment: .topTrailing) {
                        // The note on the marked point, so the picture says what the words say.
                        if let label = command.label, command.point != nil {
                            Text(verbatim: label)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color.accentColor)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.ultraThinMaterial, in: Capsule())
                                .padding(8)
                                .opacity(lit || reduceMotion ? 1 : 0.7)
                                .transition(.opacity)
                        }
                    }
            } else {
                MathView(latex: expression, fontSize: 20)
            }
        }
    }
}

/// One formula at its typeset size, faded in when it first appears, with the lit strokes
/// on its glyphs and a circled glyph tinted blue.
private struct VoiceFormula: View {
    let latex: String
    let marks: [VoiceCanvasPlan.Mark]
    let perch: VoiceCanvasPlan.Mark?
    let orb: MascotFrame?
    let orbSpace: Namespace.ID?
    let band: Double
    let traces: Bool
    let spans: [Int: Double]
    let fontSize: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mascotController) private var mascotController
    @AppStorage(AppPreferences.mascotKey) private var mascotOn = true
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
                    ink(in: proxy.size, origin: proxy.frame(in: .global).origin)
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

    private func ink(in size: CGSize, origin: CGPoint) -> some View {
        let scale = viewScale(size)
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
                viewWidth: Double(size.width), viewHeight: Double(size.height), scale: scale, fontSize: fontSize
            )
        }
        var tinted: [(image: NSImage, lift: Double)] = []
        for symbol in VoiceCanvasPlan.ringedSymbols(marks) {
            guard let image = TypesetInk.tint(atoms: symbol, in: latex, fontSize: fontSize, color: MathView.accentHex) else { continue }
            tinted.append((image, tintLift(symbol, scale: scale)))
        }
        // Where the body goes for the lit mark, if it goes there.
        var aim: OrbAim.Plan?
        var drawnPerch = false
        if let perch, let at = marks.firstIndex(of: perch) {
            let glyphInk = perch.stroke.atoms.isEmpty ? nil : glyphs[perch.stroke.atoms]?.ink
            drawnPerch = placed[at] != nil
            if let over = perchArea(perch, placed: placed[at], ink: glyphInk, scale: scale) {
                let spot = VoiceCanvasPlan.perch(over: over, viewWidth: Double(size.width))
                let tintedInk = glyphInk.map {
                    MarkRect(x: $0.x * scale, y: $0.y * scale, width: $0.width * scale, height: $0.height * scale)
                }
                aim = OrbAim.plan(
                    kind: perch.stroke.kind, placed: placed[at], ink: placed[at] == nil ? tintedInk : nil, spot: spot
                )
            }
        }
        let followed = aim, drawn = drawnPerch
        return ZStack(alignment: .topLeading) {
            ForEach(Array(tinted.enumerated()), id: \.offset) { _, tint in
                Image(nsImage: tint.image)
                    .resizable()
                    .frame(width: size.width, height: size.height)
                    .offset(y: CGFloat(tint.lift))
                    .animation(traces && !reduceMotion ? .spring(response: 0.35, dampingFraction: 0.85) : nil, value: tint.lift)
                    .transition(.opacity)
            }
            ForEach(Array(marks.enumerated()), id: \.element.key) { offset, mark in
                if let box = placed[offset] {
                    let glyph = mark.stroke.kind == .circle
                    let width = glyph ? box.width : max(box.width, 10)
                    let height = glyph ? box.height : max(box.height, 10)
                    let style = HighlightRules.style(of: mark.stroke)
                    let seconds = HighlightTiming.drawSeconds(style: style, spoken: spans[mark.index])
                    MarkStroke(
                        kind: mark.stroke.kind, fades: traces, lineWidth: PenRing.lineWidth * scale,
                        delay: traces ? HighlightTiming.lead : 0
                    ) { begin in
                        if mark == perch, let followed { report(followed, origin: origin, begin: begin, seconds: seconds) }
                    }
                    .frame(width: CGFloat(width), height: CGFloat(height))
                    .position(x: CGFloat(box.x + width / 2), y: CGFloat(box.y + height / 2))
                    .transition(.opacity)
                }
            }
            if mascotOn, let orb, mascotController == nil, let followed {
                // No stage to move across, as in a still frame: the orb sits over the mark.
                VoiceMascotView(frame: orb)
                    .orbGeometry(orbSpace)
                    .position(x: CGFloat(followed.center.x), y: CGFloat(followed.center.y))
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .allowsHitTesting(false)
        .onChange(of: drawn ? nil : perch?.key, initial: true) { _, key in
            // A glyph that is only tinted has no stroke to follow: the body points at it.
            guard key != nil, let followed else { return }
            report(followed, origin: origin, begin: Date().timeIntervalSinceReferenceDate, seconds: 0)
        }
    }

    /// Tells the stage where the body should go: the line it follows and when the stroke starts.
    private func report(_ aim: OrbAim.Plan, origin: CGPoint, begin: Double, seconds: Double) {
        guard let mascotController, orb != nil else { return }
        let dx = Double(origin.x), dy = Double(origin.y)
        mascotController.setPerch(MascotTarget(
            shape: aim.shape,
            center: MascotPoint(x: aim.center.x + dx, y: aim.center.y + dy),
            path: aim.path.map { MascotPoint(x: $0.x + dx, y: $0.y + dy) },
            startedAt: begin,
            duration: seconds
        ))
    }

    /// What the orb sits over: the stroke, or the tinted glyph when it has no ring.
    private func perchArea(_ mark: VoiceCanvasPlan.Mark, placed: MarkRect?, ink: MarkRect?, scale: Double) -> MarkRect? {
        if let placed { return VoiceCanvasPlan.covered(kind: mark.stroke.kind, placed: placed) }
        guard let ink else { return nil }
        return MarkRect(x: ink.x * scale, y: ink.y * scale, width: ink.width * scale, height: ink.height * scale)
    }
}

/// One mark (ring, underline or arrow) on a formula, shown whole: it fades in, never
/// traced by a pen. Still frames show it at once.
private struct MarkStroke: View {
    let kind: SpeechMarkLayout.Kind
    let fades: Bool
    /// `PenRing.lineWidth` at the formula's scale, so a ring's gap is the one measured.
    let lineWidth: Double
    let delay: Double
    /// Called when the mark is created, with the time it shows.
    let onBegin: (Double) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Bool

    init(kind: SpeechMarkLayout.Kind, fades: Bool, lineWidth: Double = PenRing.lineWidth, delay: Double, onBegin: @escaping (Double) -> Void) {
        self.kind = kind
        self.fades = fades
        self.lineWidth = lineWidth
        self.delay = delay
        self.onBegin = onBegin
        _shown = State(initialValue: !fades)
    }

    var body: some View {
        shape
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: CGFloat(lineWidth), lineCap: .round, lineJoin: .round))
            .opacity(shown ? 1 : 0)
            .onAppear {
                onBegin(Date().timeIntervalSinceReferenceDate + (fades ? delay : 0))
                guard !shown else { return }
                withAnimation(.easeOut(duration: reduceMotion ? 0.2 : 0.25).delay(delay)) { shown = true }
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
