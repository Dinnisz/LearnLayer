//
//  VoiceTutorInlineView.swift
//  LearnLayer
//

import SwiftUI

/// Tutor speech and marks inline in the exercise panel, without a separate card.
struct VoiceTutorInlineView: View {
    var session: VoiceTutorSession
    var orbSpace: Namespace.ID

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mascotController) private var mascotController
    @State private var graphs = VoiceGraphSession()

    private let fontSize = 20.0

    private var mascot: MascotFrame {
        VoiceMascot.frame(
            phase: session.phase,
            speaking: session.speaking,
            level: session.level,
            focus: session.focusMark,
            drawingCount: session.reply?.drawing.count ?? 0,
            reduceMotion: reduceMotion,
            transient: mascotController?.transient,
            writing: session.speaking && !session.activeMarks.isEmpty
        )
    }

    private var perched: Bool {
        session.mascotPerchesOnCanvas(fontSize: fontSize, reduceMotion: reduceMotion)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if session.phase == .listening, !session.partial.isEmpty {
                Text(verbatim: session.partial)
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            } else if session.phase == .thinking {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("A pensar…").font(.system(size: 15)).foregroundStyle(.white.opacity(0.65))
                }
            }
            if let notice = session.notice {
                Text(verbatim: notice)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let reply = session.reply, session.phase == .presenting || session.conversationActive {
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
                    traces: true,
                    fontSize: fontSize
                )
                .animation(mascot.animates ? .spring(duration: 0.45) : nil, value: perched)
                .animation(mascot.animates ? .spring(duration: 0.45) : nil, value: session.activeMarks.last)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
