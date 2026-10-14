//
//  FlowLayoutTests.swift
//  LearnLayerTests
//

import AppKit
import SwiftUI
import Testing
@testable import LearnLayer

/// A note's flow laid out by SwiftUI itself: every word and formula inside
/// the size the flow reported, so nothing spills below it and gets cut.
@Suite @MainActor struct FlowLayoutTests {
    private final class Frames {
        var flow: CGSize = .zero
        var items: [Int: CGRect] = [:]
    }

    private struct Flow: View {
        let widths: [CGFloat]
        let frames: Frames

        var body: some View {
            FlowLayout(spacing: 3, lineSpacing: 4) {
                ForEach(Array(widths.enumerated()), id: \.offset) { index, width in
                    Color.white
                        .frame(width: width, height: 12)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("flow")) } action: { frames.items[index] = $0 }
                }
            }
            .coordinateSpace(.named("flow"))
            .onGeometryChange(for: CGSize.self) { $0.size } action: { frames.flow = $0 }
        }
    }

    private func lay(_ widths: [CGFloat], in width: CGFloat) -> Frames {
        let frames = Frames()
        let view = VStack(alignment: .leading, spacing: 0) {
            Flow(widths: widths, frames: frames)
            Spacer(minLength: 0)
        }
        .frame(width: width, height: 120, alignment: .topLeading)
        let host = NSHostingView(rootView: view)
        host.frame = CGRect(x: 0, y: 0, width: width + 40, height: 120)
        let window = NSWindow(contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            let until = Date().addingTimeInterval(0.05)
            while Date() < until {
                RunLoop.main.run(mode: .default, before: until)
            }
        }
        host.layoutSubtreeIfNeeded()
        window.contentView = nil
        window.close()
        return frames
    }

    private func expectInside(_ frames: Frames, count: Int, _ context: String) {
        #expect(frames.items.count == count, "\(context)")
        for (index, frame) in frames.items {
            #expect(frame.maxY <= frames.flow.height + 0.5, "item \(index) below the flow, \(context)")
            #expect(frame.maxX <= frames.flow.width + 0.5, "item \(index) right of the flow, \(context)")
        }
    }

    /// A line that fills its width exactly, at widths off the pixel grid:
    /// it stays one line, the one the flow measured.
    @Test func aFullLineStaysTheLineItWasMeasuredAs() {
        for eighth in [1, 2, 3, 5, 6, 7] {
            let width = 102 + CGFloat(eighth) / 8
            let widths: [CGFloat] = [40.25, 30.25, width - 40.25 - 30.25 - 6]
            let frames = lay(widths, in: width)
            expectInside(frames, count: widths.count, "at \(width)")
            #expect(Set(frames.items.values.map { $0.minY.rounded() }).count == 1, "one line at \(width)")
        }
    }

    /// Wrapped lines, each below the last and all inside the flow.
    @Test func wrappedLinesStayInsideTheFlow() {
        let widths: [CGFloat] = [40.25, 30.25, 26.125, 50.5, 12.375, 33.75, 61.125]
        for width: CGFloat in [70.3, 96.6, 128.45, 151.9] {
            let frames = lay(widths, in: width)
            expectInside(frames, count: widths.count, "at \(width)")
            #expect(frames.items.values.allSatisfy { $0.maxX <= width + 0.5 }, "wider than the column at \(width)")
        }
    }
}
