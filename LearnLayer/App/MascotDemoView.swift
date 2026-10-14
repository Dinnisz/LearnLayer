//
//  MascotDemoView.swift
//  LearnLayer
//

#if DEBUG
import SwiftUI

/// Cycles mascot poses for visual QA. Launch with `-mascotDemo`.
struct MascotDemoView: View {
    @State private var index = 0
    @State private var level = 0.55
    @Namespace private var orbSpace

    private let samples: [MascotFrame] = [
        VoiceMascot.demoFrame(presence: .idle, expression: .happy, transient: nil, aim: .rest, level: 0.2),
        VoiceMascot.demoFrame(presence: .listening, expression: .curious, transient: nil, aim: .rest, level: 0.7),
        VoiceMascot.demoFrame(presence: .thinking, expression: .curious, transient: nil, aim: .rest, level: 0.3),
        VoiceMascot.demoFrame(presence: .speaking, expression: .focused, transient: nil, aim: .rest, level: 0.65),
        VoiceMascot.demoFrame(presence: .speaking, expression: .focused, transient: nil, aim: .mark(0), level: 0.5),
        VoiceMascot.demoFrame(presence: .speaking, expression: .focused, transient: nil, aim: .mark(1), level: 0.5, writing: true, shape: .pen),
        VoiceMascot.demoFrame(presence: .speaking, expression: .focused, transient: nil, aim: .mark(0), level: 0.5, shape: .arrow),
        VoiceMascot.demoFrame(presence: .idle, expression: .happy, transient: .correct, aim: .rest, level: 0.4),
        VoiceMascot.demoFrame(presence: .idle, expression: .curious, transient: .wrong, aim: .rest, level: 0.35),
        VoiceMascot.demoFrame(presence: .thinking, expression: .curious, transient: .hint, aim: .rest, level: 0.3),
    ]

    var body: some View {
        ZStack {
            Color.black.opacity(0.88).ignoresSafeArea()
            VStack(spacing: 18) {
                Text(verbatim: label(for: samples[index]))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
                VoiceMascotView(frame: samples[index], isVisible: true)
                    .orbGeometry(orbSpace)
                    .scaleEffect(2.4)
                    .frame(width: 120, height: 120)
                Text("Auto-cycles every 2.5s")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.45))
            }
        }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.5))
                index = (index + 1) % samples.count
                level = 0.25 + 0.6 * Double((index * 3) % 10) / 10
            }
        }
    }

    private func label(for frame: MascotFrame) -> String {
        switch frame.shape {
        case .pen: return "pen: writing and underlining"
        case .arrow: return "arrow: pointing"
        case .orb: break
        }
        if frame.writing { return "writing" }
        if let transient = frame.transient {
            switch transient {
            case .correct: return "correct"
            case .wrong: return "wrong"
            case .hint: return "hint"
            }
        }
        switch frame.presence {
        case .idle: return frame.aim == .rest ? "idle" : "pointing"
        case .listening: return "listening"
        case .thinking: return "thinking"
        case .speaking: return "speaking"
        }
    }
}

enum MascotDemo {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-mascotDemo") }
}
#endif
