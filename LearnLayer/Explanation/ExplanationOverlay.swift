//
//  ExplanationOverlay.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Dims and blurs the page, lifts the clicked equation off it and slides it to
/// the left, then plays the explanation's steps: hand-drawn marks on the
/// equation and a graph with a car on the right.
struct ExplanationOverlay: View {
    let explanation: ActiveExplanation
    /// Set when the student asks to close; the overlay animates out, then calls `onClosed`.
    let isClosing: Bool
    let onRequestClose: () -> Void
    let onClosed: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isLifted = false
    @State private var revealedSteps = 0

    private let liftedScale: CGFloat = 1.5
    private let margin: CGFloat = 48

    private var animation: Animation {
        reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.55, dampingFraction: 0.82)
    }

    private var steps: ArraySlice<ExplanationScript.Step> {
        explanation.script.steps.prefix(revealedSteps)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                backdrop
                    .opacity(isLifted ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onRequestClose)

                if let motion = explanation.script.motion, steps.contains(where: { $0.showsGraph == true }) {
                    let frame = graphFrame(in: geometry.size)
                    MotionGraphView(motion: motion, acceleration: motion.a)
                        .frame(width: frame.width, height: frame.height)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
                        .position(x: frame.midX, y: frame.midY)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }

                equationCard
                    .frame(width: explanation.sourceFrame.width, height: explanation.sourceFrame.height)
                    .scaleEffect(isLifted ? liftedScale : 1)
                    .position(isLifted ? liftedCenter(in: geometry.size) : sourceCenter)
                    .opacity(reduceMotion && !isLifted ? 0 : 1)
            }
        }
        .onAppear {
            withAnimation(animation) { isLifted = true }
        }
        .task { await playSteps() }
        .onChange(of: isClosing) {
            guard isClosing else { return }
            withAnimation(animation) {
                isLifted = false
                revealedSteps = 0
            } completion: {
                onClosed()
            }
        }
    }

    /// Mock pacing for roadmap step 3: reveal each step in turn.
    private func playSteps() async {
        try? await Task.sleep(for: .seconds(0.7))
        for _ in explanation.script.steps.indices {
            guard !isClosing, !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.3)) { revealedSteps += 1 }
            try? await Task.sleep(for: .seconds(0.9))
        }
    }

    @ViewBuilder
    private var backdrop: some View {
        if reduceTransparency {
            Color.black
        } else {
            Image(nsImage: explanation.backdrop)
                .resizable()
                .blur(radius: 3, opaque: true)
                .overlay(Color.black.opacity(0.4))
        }
    }

    private var equationCard: some View {
        let size = explanation.sourceFrame.size
        let marks = Array(Set(steps.flatMap { $0.marks ?? [] }))
        return Image(nsImage: explanation.equation.image)
            .resizable()
            .interpolation(.high)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(marks, id: \.self) { mark in
                        if let rect = explanation.equation.rect(of: mark.target, in: size) {
                            HandDrawnMark(style: mark.style, rect: rect)
                        }
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
            .shadow(color: .black.opacity(isLifted ? 0.35 : 0), radius: isLifted ? 18 : 0, y: isLifted ? 10 : 0)
    }

    private var sourceCenter: CGPoint {
        CGPoint(x: explanation.sourceFrame.midX, y: explanation.sourceFrame.midY)
    }

    private var liftedWidth: CGFloat { explanation.sourceFrame.width * liftedScale }

    private func liftedCenter(in size: CGSize) -> CGPoint {
        CGPoint(x: margin + liftedWidth / 2, y: size.height / 2)
    }

    private func graphFrame(in size: CGSize) -> CGRect {
        let minX = margin + liftedWidth + 40
        let width = max(220, size.width - minX - margin)
        let height = min(size.height - 2 * margin, width * 0.8)
        return CGRect(x: minX, y: (size.height - height) / 2, width: width, height: height)
    }
}

/// The equation being explained and where it sat in the reader when clicked.
struct ActiveExplanation: Identifiable {
    let id = UUID()
    let equation: Equation
    let script: ExplanationScript
    /// Frame in the reader's coordinates (origin top-left).
    let sourceFrame: CGRect
    /// The visible pages with the equation cut out, shown dimmed and blurred.
    let backdrop: NSImage
}
