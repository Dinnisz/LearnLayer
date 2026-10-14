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
    @Namespace private var orbSpace

    private let fontSize = 22.0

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

    /// True while the orb sits over the stroke being said. With Reduce Motion, or
    /// when the mark has nothing on a formula, it stays in the header.
    private var perched: Bool {
        guard VoiceMascot.travels(mascot), let reply = session.reply, let lit = session.activeMarks.last else { return false }
        let presented = VoiceCheckPlan.presentedFormula(drawing: reply.drawing, question: session.question, spoken: reply.spoken)
        return VoiceCanvasPlan.drawsOnFormula(lit, drawing: reply.drawing, presented: presented, spoken: reply.spoken, fontSize: fontSize)
    }

    var body: some View {
        if session.phase != .idle {
            VStack(alignment: .leading, spacing: 14) {
                header
                content
                controls
            }
            .animation(mascot.animates ? .spring(duration: 0.45) : nil, value: perched)
            .animation(mascot.animates ? .spring(duration: 0.45) : nil, value: session.activeMarks.last)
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
                    VoiceCanvas(
                        reply: reply,
                        question: session.question,
                        started: session.startedMarks,
                        active: session.activeMarks,
                        cues: session.activeCues,
                        graphs: graphs,
                        orb: perched ? mascot : nil,
                        orbSpace: orbSpace,
                        band: mascot.animates ? VoiceMascot.perchBand : 0,
                        fontSize: fontSize
                    )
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
                .frame(width: VoiceMascot.size, height: VoiceMascot.size)
                .overlay {
                    if !perched {
                        VoiceMascotView(frame: mascot)
                            .orbGeometry(orbSpace)
                            .allowsHitTesting(false)
                    }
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
