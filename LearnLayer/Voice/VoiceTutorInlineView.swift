//
//  VoiceTutorInlineView.swift
//  LearnLayer
//

import SwiftUI

/// The tutor's marks inline in the exercise panel, with no card and no text: what the
/// student says and what the tutor says are heard, not written. The mascot shows when it is
/// listening or thinking.
struct VoiceTutorInlineView: View {
    var session: VoiceTutorSession
    var orbSpace: Namespace.ID
    /// What the stage already shows (statement, steps, answer): the tutor highlights it there
    /// and writes only what is new.
    var onScreen: [String] = []

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mascotController) private var mascotController
    @AppStorage(AppPreferences.mascotKey) private var mascotOn = true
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
            transient: mascotController?.transient
        )
    }

    private var perched: Bool {
        session.mascotPerchesOnCanvas(fontSize: fontSize, reduceMotion: reduceMotion)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                    graphs: graphs,
                    spans: session.markSpans,
                    orb: mascotOn && perched ? mascot : nil,
                    orbSpace: orbSpace,
                    band: mascotOn && mascot.animates ? VoiceMascot.perchBand : 0,
                    traces: true,
                    onScreen: onScreen,
                    fontSize: fontSize
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
