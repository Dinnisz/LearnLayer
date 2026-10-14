//
//  VoiceMascotExerciseOverlay.swift
//  LearnLayer
//

import SwiftUI

/// The tutor orb in a corner of the exercise stage. Tap to start or stop Talk.
struct VoiceMascotExerciseOverlay: View {
    var session: VoiceTutorSession
    var orbSpace: Namespace.ID
    var isVisible: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mascotController) private var mascotController

    private let fontSize = 20.0
    @State private var dragOffset: CGSize = .zero

    private var mascot: MascotFrame {
        if let demo = mascotController?.demoFrame { return demo }
        return VoiceMascot.frame(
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

    private var alignment: Alignment {
        mascotController?.corner.alignment ?? .bottomTrailing
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: alignment) {
                Color.clear
                if mascotController?.confetti == true {
                    MascotConfettiView(active: isVisible)
                }
                Button(action: session.mascotTapped) {
                    Group {
                        if !perched {
                            VoiceMascotView(frame: mascot, isVisible: isVisible)
                                .orbGeometry(orbSpace)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: VoiceMascot.size, height: VoiceMascot.size)
                }
                .buttonStyle(.plain)
                .padding(12)
                .offset(dragOffset)
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { dragOffset = $0.translation }
                        .onEnded { value in
                            let point = CGPoint(
                                x: cornerPoint(in: geometry.size).x + value.translation.width,
                                y: cornerPoint(in: geometry.size).y + value.translation.height
                            )
                            mascotController?.snapCorner(in: geometry.size, at: point)
                            dragOffset = .zero
                        }
                )
                .accessibilityLabel(session.conversationActive ? "Parar conversa" : "Falar com o tutor")
            }
            .animation(mascot.animates ? .spring(duration: 0.45) : nil, value: perched)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: alignment)
            .allowsHitTesting(isVisible)
        }
    }

    private func cornerPoint(in size: CGSize) -> CGPoint {
        switch mascotController?.corner ?? .bottomTrailing {
        case .bottomTrailing: return CGPoint(x: size.width - 24, y: size.height - 24)
        case .bottomLeading: return CGPoint(x: 24, y: size.height - 24)
        case .topTrailing: return CGPoint(x: size.width - 24, y: 24)
        case .topLeading: return CGPoint(x: 24, y: 24)
        }
    }
}
