//
//  VoiceTutorPanel.swift
//  LearnLayer
//

import SwiftUI

/// The one voice turn: the transcript while listening, then the marks as they
/// are spoken. Dark, like the explanation, so the white ink stays readable.
struct VoiceTutorPanel: View {
    var session: VoiceTutorSession

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var graphs = VoiceGraphSession()
    @State private var anchors: [String: CGFloat] = [:]

    private var mascot: MascotFrame {
        VoiceMascot.frame(
            phase: session.phase,
            speaking: session.speaking,
            level: session.level,
            focus: session.focusMark,
            drawingCount: session.reply?.drawing.count ?? 0,
            reduceMotion: reduceMotion
        )
    }

    /// The formula the marks should land on, when the reply wrote one.
    private func formulaLatex(in reply: VoiceTutorReply) -> String? {
        reply.drawing.compactMap { command -> String? in
            if case .formula(let latex) = command.kind { return latex }
            return nil
        }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// The symbol being said right now, so a formula can ring that glyph.
    private var hotTerm: String? {
        guard let focus = session.focusMark, session.activeMarks.contains(focus),
              let reply = session.reply, reply.drawing.indices.contains(focus) else { return nil }
        return reply.drawing[focus].term
    }

    /// How far the orb travels from its rest to the mark it is explaining.
    private var glideY: CGFloat {
        guard case .mark(let index) = mascot.aim, let mark = anchors["m\(index)"], let rest = anchors["orb"] else { return 0 }
        return min(max(0, mark - rest), 240)
    }

    var body: some View {
        if session.phase != .idle {
            VStack(alignment: .leading, spacing: 14) {
                header
                content
                controls
            }
            .coordinateSpace(name: "voiceTurn")
            .onPreferenceChange(VoiceAnchorKey.self) { anchors = $0 }
            .padding(18)
            .frame(maxWidth: 420, alignment: .leading)
            .background { chrome }
            .foregroundStyle(.white)
            .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder
    private var content: some View {
        switch session.phase {
        case .idle:
            EmptyView()
        case .listening:
            Group {
                if session.partial.isEmpty {
                    Text("Listening…")
                } else {
                    Text(verbatim: session.partial)
                }
            }
            .font(.system(size: 16))
            .fixedSize(horizontal: false, vertical: true)
        case .thinking:
            Text("Thinking…")
                .font(.system(size: 16))
                .foregroundStyle(.white.opacity(0.75))
        case .failed:
            Text(verbatim: session.errorMessage ?? "")
                .font(.system(size: 15))
                .fixedSize(horizontal: false, vertical: true)
        case .presenting:
            marks
        }
    }

    private var marks: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                if let reply = session.reply {
                    ForEach(Array(reply.drawing.enumerated()), id: \.offset) { index, command in
                        if session.startedMarks.contains(index) {
                            VoiceDrawingRow(
                                command: command,
                                graphs: graphs,
                                hot: session.activeMarks.contains(index),
                                hotTerm: hotTerm,
                                canvasLatex: formulaLatex(in: reply),
                                canvasText: reply.spoken
                            )
                            .background { VoiceAnchor(id: "m\(index)") }
                            .opacity(session.activeMarks.contains(index) ? 1 : 0.42)
                            .animation(reduceMotion ? nil : .easeOut(duration: 0.35), value: session.activeMarks.contains(index))
                        }
                    }
                    if !reply.spoken.isEmpty {
                        Text(verbatim: reply.spoken)
                            .font(.system(size: 15))
                            .foregroundStyle(.white.opacity(0.8))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let notice = session.notice {
                    Text(verbatim: notice)
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 360)
    }

    private var header: some View {
        HStack {
            Color.clear
                .frame(width: 28, height: 28)
                .background { VoiceAnchor(id: "orb") }
                .overlay {
                    VoiceMascotView(frame: mascot)
                        .offset(y: glideY)
                        .animation(mascot.animates ? .spring(duration: 0.45) : nil, value: glideY)
                        .allowsHitTesting(false)
                }
            Group {
                if session.phase == .listening, session.holdingTalk {
                    Text("Release to send")
                } else if session.phase == .listening {
                    Text("Listening…")
                } else {
                    Text("Talk")
                }
            }
            .font(.system(size: 13, weight: .semibold))
            Spacer()
            Button("Close", action: session.dismiss)
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.55))
        }
    }

    private var controls: some View {
        HStack(spacing: 16) {
            if session.phase == .listening {
                Button("Done", action: session.toggleFromButton)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
            }
            if session.phase == .presenting, session.speaking {
                if session.muted {
                    Button("Unmute", action: session.toggleMute)
                        .buttonStyle(.plain)
                        .foregroundStyle(.white.opacity(0.7))
                } else {
                    Button("Mute", action: session.toggleMute)
                        .buttonStyle(.plain)
                        .foregroundStyle(.white.opacity(0.7))
                }
                Button("Skip", action: session.skip)
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
            }
        }
        .font(.system(size: 14, weight: .medium))
    }

    private var chrome: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(reduceTransparency ? AnyShapeStyle(Color.black) : AnyShapeStyle(Color.black.opacity(0.88)))
            .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
    }
}

/// The vertical centre of a mark, or of the orb at rest, in the voice panel.
nonisolated struct VoiceAnchorKey: PreferenceKey {
    static var defaultValue: [String: CGFloat] = [:]

    static func reduce(value: inout [String: CGFloat], nextValue: () -> [String: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { $1 })
    }
}

private struct VoiceAnchor: View {
    var id: String

    var body: some View {
        GeometryReader { proxy in
            Color.clear.preference(key: VoiceAnchorKey.self, value: [id: proxy.frame(in: .named("voiceTurn")).midY])
        }
    }
}

/// One mark, drawn with the same pen as the rest of an explanation.
struct VoiceDrawingRow: View {
    let command: VoiceDrawingCommand
    let graphs: VoiceGraphSession
    var hot = false
    var hotTerm: String?
    /// The formula on screen. Symbol marks are drawn on its glyphs, not on a separate line.
    var canvasLatex: String? = nil
    /// Question or spoken line, used when the target is a word rather than a symbol.
    var canvasText: String? = nil

    var body: some View {
        let strokes = SpeechMarkLayout.strokes(
            for: command, latex: canvasLatex ?? "", text: canvasText ?? "", fontSize: 22
        )
        switch command.kind {
        case .highlight, .circle, .arrow:
            if strokes.isEmpty {
                detached
            } else {
                MarkedFormula(latex: canvasLatex, text: canvasText ?? "", strokes: strokes)
            }
        case .formula(let latex):
            MarkedFormula(latex: latex, text: "", strokes: strokes)
                .overlay { FormulaTermMark(latex: latex, term: hotTerm, fontSize: 22) }
        case .plot(let expression, let variable, let xMin, let xMax):
            if let graph = FunctionPlot.make(expression: expression, variable: variable, xMin: xMin, xMax: xMax) {
                CurveGraphView(graph: graph, session: graphs)
                    .frame(height: 220)
                    .overlay {
                        PlotPointMark(
                            expression: expression, variable: variable, xMin: xMin, xMax: xMax,
                            point: hot ? command.point : nil
                        )
                    }
            } else {
                MathView(latex: expression, fontSize: 20)
            }
        }
    }

    @ViewBuilder
    private var detached: some View {
        switch command.kind {
        case .highlight(let term):
            PenWord(text: term, mark: .underline)
        case .circle(let term):
            PenWord(text: term, mark: .circle)
        case .arrow(let from, let to):
            HStack(spacing: 8) {
                PenWord(text: from, mark: .underline)
                HandDrawnArrow()
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    .frame(width: 64, height: 22)
                PenWord(text: to, mark: .circle)
            }
        default:
            EmptyView()
        }
    }
}

/// The formula, or the question line, with each stroke sitting on its glyph.
struct MarkedFormula: View {
    var latex: String?
    var text: String
    var strokes: [SpeechMarkLayout.Stroke]
    var fontSize: Double = 22

    var body: some View {
        let formulaStrokes = strokes.filter(\.onFormula)
        let textStrokes = strokes.filter { !$0.onFormula }
        VStack(alignment: .leading, spacing: 8) {
            if let latex, !latex.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                MathView(latex: latex, fontSize: fontSize)
                    .fixedSize(horizontal: true, vertical: true)
                    .overlay {
                        SpeechStrokeOverlay(
                            strokes: formulaStrokes,
                            bounds: FormulaTerms.bounds(in: latex, fontSize: fontSize)
                        )
                    }
            }
            if !text.isEmpty, !textStrokes.isEmpty {
                Text(verbatim: text)
                    .font(.system(size: 17))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                    .overlay {
                        SpeechStrokeOverlay(strokes: textStrokes, bounds: SpeechMarkLayout.textBounds(text, fontSize: 17))
                    }
            }
        }
    }
}

/// Scales layout boxes onto the view and draws the pen there.
private struct SpeechStrokeOverlay: View {
    var strokes: [SpeechMarkLayout.Stroke]
    var bounds: MarkRect

    var body: some View {
        GeometryReader { proxy in
            let boxes = strokes.map {
                SpeechMarkLayout.placed(
                    rect: $0.rect,
                    bounds: bounds,
                    proposedWidth: Double(proxy.size.width),
                    proposedHeight: Double(proxy.size.height)
                )
            }
            ForEach(Array(boxes.enumerated()), id: \.offset) { index, box in
                let glyph = strokes[index].kind == .circle
                let width = glyph ? CGFloat(box.width) : max(CGFloat(box.width), 10)
                let height = glyph ? CGFloat(box.height) : max(CGFloat(box.height), 10)
                pen(strokes[index].kind)
                    .frame(width: width, height: height)
                    .position(x: CGFloat(box.x) + width / 2, y: CGFloat(box.y) + height / 2)
            }
        }
        .allowsHitTesting(false)
    }

    private func pen(_ kind: SpeechMarkLayout.Kind) -> some View {
        let style = StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
        return Group {
            switch kind {
            case .circle:
                HandDrawnCircle().stroke(Color.accentColor, style: style)
            case .underline:
                HandDrawnUnderline().stroke(Color.accentColor, style: style)
            case .arrow:
                HandDrawnArrow().stroke(Color.accentColor, style: style)
            }
        }
    }
}

/// A ring on the symbol inside the typeset formula. It fades with `term`.
private struct FormulaTermMark: View {
    var latex: String
    var term: String?
    var fontSize: Double

    var body: some View {
        GeometryReader { proxy in
            if let term, let box = FormulaTerms.box(for: term, in: latex, fontSize: fontSize) {
                let bounds = FormulaTerms.bounds(in: latex, fontSize: fontSize)
                let scaleX = proxy.size.width / CGFloat(max(bounds.width, 1))
                let scaleY = proxy.size.height / CGFloat(max(bounds.height, 1))
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .stroke(Color.accentColor, lineWidth: 1.5)
                    .frame(width: CGFloat(box.width) * scaleX, height: CGFloat(box.height) * scaleY)
                    .position(x: CGFloat(box.x + box.width / 2) * scaleX, y: CGFloat(box.y + box.height / 2) * scaleY)
            }
        }
        .allowsHitTesting(false)
    }
}

/// A dot on the curve at the x value the tutor is naming.
private struct PlotPointMark: View {
    var expression: String
    var variable: String
    var xMin: Double
    var xMax: Double
    var point: Double?

    var body: some View {
        GeometryReader { proxy in
            if let point, let box = PlotTerms.box(
                x: point, expression: expression, variable: variable, xMin: xMin, xMax: xMax,
                width: Double(proxy.size.width), height: Double(proxy.size.height)
            ) {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: box.width, height: box.height)
                    .position(x: box.x + box.width / 2, y: box.y + box.height / 2)
            }
        }
        .allowsHitTesting(false)
    }
}

/// The word, with the pen stroke appearing over it.
private struct PenWord: View {
    let text: String
    let mark: ExplanationScript.Mark.Style

    var body: some View {
        Text(verbatim: text)
            .font(.system(size: 22, weight: .medium))
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                GeometryReader { proxy in
                    HandDrawnMark(style: mark, rect: CGRect(origin: .zero, size: proxy.size), color: .accentColor)
                }
            }
    }
}

/// A slightly bowed arrow, trimmed like the other pen strokes.
struct HandDrawnArrow: Shape {
    func path(in rect: CGRect) -> Path {
        let y = rect.midY
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: y + 1))
        path.addCurve(
            to: CGPoint(x: rect.maxX - 8, y: y - 1),
            control1: CGPoint(x: rect.minX + rect.width * 0.35, y: y - 5),
            control2: CGPoint(x: rect.minX + rect.width * 0.6, y: y + 4)
        )
        path.move(to: CGPoint(x: rect.maxX - 12, y: y - 6))
        path.addLine(to: CGPoint(x: rect.maxX, y: y))
        path.addLine(to: CGPoint(x: rect.maxX - 12, y: y + 6))
        return path
    }
}

@MainActor
final class VoiceGraphSession: GraphControlling {
    var parameterValue = 0.0
    var areaEnd: Double?
    var runID = 0

    func setParameterValue(_ value: Double) { parameterValue = value }
    func setAreaEnd(_ value: Double) { areaEnd = value }
    func replayCar() { runID += 1 }
}
