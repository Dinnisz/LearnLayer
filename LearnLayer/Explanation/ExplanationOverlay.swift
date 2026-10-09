//
//  ExplanationOverlay.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Dims and blurs the page, lifts the clicked equation off it and slides it to
/// the left, then plays the explanation's steps: hand-drawn marks on the
/// equation, a question bubble by the cursor and a graph with a car.
struct ExplanationOverlay: View {
    let explanation: ActiveExplanation
    /// Set when the student asks to close; the overlay animates out, then calls `onClosed`.
    let isClosing: Bool
    let onRequestClose: () -> Void
    let onClosed: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isLifted = false
    @State private var showsSteps = false
    @State private var bubbleSize = CGSize(width: 280, height: 120)

    private let liftedScale: CGFloat = 1.5
    private let margin: CGFloat = 48

    private var animation: Animation {
        reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.55, dampingFraction: 0.82)
    }

    private var session: ExplanationSession { explanation.session }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                backdrop
                    .opacity(isLifted ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onRequestClose)

                if showsSteps, session.showsGraph, let graph = session.script?.graph {
                    let frame = graphFrame(in: geometry.size)
                    CurveGraphView(graph: graph, session: session)
                        .frame(width: frame.width, height: frame.height)
                        .shadow(color: .black.opacity(0.35), radius: 8, y: 2)
                        .position(x: frame.midX, y: frame.midY)
                        .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }

                equationCard
                    .frame(width: explanation.sourceFrame.width, height: explanation.sourceFrame.height)
                    .scaleEffect(isLifted ? liftedScale : 1)
                    .position(isLifted ? liftedCenter(in: geometry.size) : sourceCenter)
                    .opacity(reduceMotion && !isLifted ? 0 : 1)

                if showsSteps {
                    QuestionBubble(session: session)
                        .background(GeometryReader { bubble in
                            Color.clear
                                .onAppear { bubbleSize = bubble.size }
                                .onChange(of: bubble.size) { bubbleSize = bubble.size }
                        })
                        .offset(bubbleOffset(in: geometry.size))
                        .transition(.opacity.combined(with: .scale(scale: 0.95, anchor: .topLeading)))
                }
            }
            .animation(animation, value: session.showsGraph)
            .animation(.easeInOut(duration: 0.2), value: session.revealedSteps)
        }
        .onAppear {
            withAnimation(animation) { isLifted = true }
        }
        .task {
            // Ask the question once the equation has settled.
            try? await Task.sleep(for: .seconds(reduceMotion ? 0.25 : 0.6))
            withAnimation(.easeOut(duration: 0.25)) { showsSteps = true }
        }
        .onChange(of: isClosing) {
            guard isClosing else { return }
            session.cancel()
            withAnimation(animation) {
                isLifted = false
                showsSteps = false
            } completion: {
                onClosed()
            }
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
                .overlay(Color.black.opacity(0.62))
        }
    }

    private var equationCard: some View {
        let size = explanation.sourceFrame.size
        let marks = showsSteps ? session.marks : []
        return Image(nsImage: explanation.equation.image)
            .resizable()
            .interpolation(.high)
            .opacity(isLifted ? 1 : 0)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    let earlier = session.marksBeforeGroup
                    ForEach(Array(marks.enumerated()), id: \.element) { index, mark in
                        if let rect = explanation.equation.rect(of: mark.target, in: size) {
                            // New marks are drawn one after another, like a pen.
                            HandDrawnMark(style: mark.style, rect: rect, delay: Double(max(0, index - earlier)) * 0.45)
                        }
                    }
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { value in answer(at: value.location, in: size) })
            // A soft shadow keeps the white ink readable on light pages.
            .shadow(color: .black.opacity(isLifted ? 0.45 : 0), radius: isLifted ? 10 : 0, y: isLifted ? 3 : 0)
    }

    /// Clicking part of the lifted equation answers the question.
    private func answer(at location: CGPoint, in size: CGSize) {
        guard showsSteps, session.currentStep?.kind == .question || session.currentStep?.kind == .hint else { return }
        // The smallest piece under the click wins, so "a" beats "½at²".
        let hit = session.clickableTargets
            .compactMap { target in explanation.equation.rect(of: target, in: size).map { (target, $0) } }
            .filter { $0.1.insetBy(dx: -4, dy: -4).contains(location) }
            .min { $0.1.width * $0.1.height < $1.1.width * $1.1.height }?
            .0
        withAnimation(.easeInOut(duration: 0.2)) { session.answer(hit ?? "") }
    }

    /// Next to the cursor where the student clicked; under the equation once the graph is up.
    private func bubbleOffset(in size: CGSize) -> CGSize {
        let card = liftedFrame(in: size)
        var origin: CGPoint
        if session.showsGraph {
            origin = CGPoint(x: margin, y: card.maxY + 24)
        } else {
            origin = CGPoint(x: explanation.clickPoint.x + 18, y: explanation.clickPoint.y + 18)
            // Never cover the equation the student is reading.
            if CGRect(origin: origin, size: bubbleSize).intersects(card.insetBy(dx: -8, dy: -8)) {
                origin.y = card.maxY + 20
            }
        }
        origin.x = min(max(16, origin.x), size.width - bubbleSize.width - 16)
        origin.y = min(max(16, origin.y), size.height - bubbleSize.height - 16)
        return CGSize(width: origin.x, height: origin.y)
    }

    private var sourceCenter: CGPoint {
        CGPoint(x: explanation.sourceFrame.midX, y: explanation.sourceFrame.midY)
    }

    private var liftedWidth: CGFloat { explanation.sourceFrame.width * liftedScale }

    private func liftedCenter(in size: CGSize) -> CGPoint {
        CGPoint(x: margin + liftedWidth / 2, y: size.height / 2)
    }

    private func liftedFrame(in size: CGSize) -> CGRect {
        let center = liftedCenter(in: size)
        let liftedHeight = explanation.sourceFrame.height * liftedScale
        return CGRect(x: center.x - liftedWidth / 2, y: center.y - liftedHeight / 2, width: liftedWidth, height: liftedHeight)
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
    let session: ExplanationSession
    /// Frame in the reader's coordinates (origin top-left).
    let sourceFrame: CGRect
    /// Where the student clicked, in the same coordinates.
    let clickPoint: CGPoint
    /// The visible pages with the equation cut out, shown dimmed and blurred.
    let backdrop: NSImage
}
