//
//  VoiceCanvasSupport.swift
//  LearnLayer
//

import SwiftUI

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
