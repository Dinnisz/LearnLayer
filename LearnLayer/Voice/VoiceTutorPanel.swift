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
            revealed: session.revealed,
            drawingCount: session.reply?.drawing.count ?? 0,
            reduceMotion: reduceMotion
        )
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
                    ForEach(Array(reply.drawing.prefix(session.revealed).enumerated()), id: \.offset) { index, command in
                        VoiceDrawingRow(command: command, graphs: graphs)
                            .background { VoiceAnchor(id: "m\(index)") }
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

    var body: some View {
        switch command {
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
        case .formula(let latex):
            MathView(latex: latex, fontSize: 22)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .plot(let expression, let variable, let xMin, let xMax):
            if let graph = FunctionPlot.make(expression: expression, variable: variable, xMin: xMin, xMax: xMax) {
                CurveGraphView(graph: graph, session: graphs)
                    .frame(height: 220)
            } else {
                MathView(latex: expression, fontSize: 20)
            }
        }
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
