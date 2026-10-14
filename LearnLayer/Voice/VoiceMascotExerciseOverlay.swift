//
//  VoiceMascotExerciseOverlay.swift
//  LearnLayer
//

import SwiftUI

/// The tutor orb in a corner of the exercise stage. Tap to start or stop Talk.
struct VoiceMascotExerciseOverlay: View {
    var session: VoiceTutorSession
    var orbSpace: Namespace.ID

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let fontSize = 20.0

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

    private var perched: Bool {
        session.mascotPerchesOnCanvas(fontSize: fontSize, reduceMotion: reduceMotion)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottomTrailing) {
                Color.clear
                Button(action: session.mascotTapped) {
                    Group {
                        if !perched {
                            VoiceMascotView(frame: mascot)
                                .orbGeometry(orbSpace)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: VoiceMascot.size, height: VoiceMascot.size)
                }
                .buttonStyle(.plain)
                .padding(12)
                .accessibilityLabel(session.conversationActive ? "Parar conversa" : "Falar com o tutor")
            }
            .animation(mascot.animates ? .spring(duration: 0.45) : nil, value: perched)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .bottomTrailing)
            .allowsHitTesting(true)
        }
    }
}
