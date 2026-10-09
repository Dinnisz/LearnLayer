//
//  ExplanationOverlay.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Dims and blurs the page, then lifts the clicked equation off the page and
/// slides it to the left.
struct ExplanationOverlay: View {
    let explanation: ActiveExplanation
    /// Set when the student asks to close; the overlay animates out, then calls `onClosed`.
    let isClosing: Bool
    let onRequestClose: () -> Void
    let onClosed: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var isLifted = false

    private let liftedScale: CGFloat = 1.5

    private var animation: Animation {
        reduceMotion ? .easeInOut(duration: 0.25) : .spring(response: 0.55, dampingFraction: 0.82)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .topLeading) {
                backdrop
                    .opacity(isLifted ? 1 : 0)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onRequestClose)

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
        .onChange(of: isClosing) {
            guard isClosing else { return }
            withAnimation(animation) { isLifted = false } completion: { onClosed() }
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
        Image(nsImage: explanation.equation.image)
            .resizable()
            .interpolation(.high)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .shadow(color: .black.opacity(isLifted ? 0.35 : 0), radius: isLifted ? 18 : 0, y: isLifted ? 10 : 0)
    }

    private var sourceCenter: CGPoint {
        CGPoint(x: explanation.sourceFrame.midX, y: explanation.sourceFrame.midY)
    }

    private func liftedCenter(in size: CGSize) -> CGPoint {
        let liftedWidth = explanation.sourceFrame.width * liftedScale
        return CGPoint(x: 48 + liftedWidth / 2, y: size.height / 2)
    }
}

/// The equation being explained and where it sat in the reader when clicked.
struct ActiveExplanation: Identifiable {
    let id = UUID()
    let equation: Equation
    /// Frame in the reader's coordinates (origin top-left).
    let sourceFrame: CGRect
    /// The visible pages with the equation cut out, shown dimmed and blurred.
    let backdrop: NSImage
}
