//
//  StageScale.swift
//  LearnLayer
//

import SwiftUI

/// How much larger the question stage is drawn on a big screen. The stage is laid out for
/// the MacBook's 956-point-tall screen; a taller one (an external 1440p or 5K monitor) gets
/// the same picture, larger, instead of the work sitting small in its top-left corner.
/// At 956 points tall and below it is exactly 1, so the laptop looks as it always has.
enum StageScale {
    /// The height the stage's sizes were chosen for, in points.
    static let referenceHeight: CGFloat = 956
    /// Past this, lines would get long and the letters large: a 5K screen stops here.
    static let maximum: CGFloat = 1.6

    static func factor(height: CGFloat) -> CGFloat {
        guard height.isFinite, height > 0 else { return 1 }
        return min(maximum, max(1, height / referenceHeight))
    }
}

extension EnvironmentValues {
    /// The stage's `StageScale` factor; 1 everywhere else.
    @Entry var stageScale: CGFloat = 1
}

/// The system font at `size` times the stage's scale.
private struct StageFont: ViewModifier {
    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design
    let monospacedDigit: Bool

    @Environment(\.stageScale) private var scale

    func body(content: Content) -> some View {
        let font = Font.system(size: size * scale, weight: weight, design: design)
        content.font(monospacedDigit ? font.monospacedDigit() : font)
    }
}

/// A fixed frame (a number's circle, a mark) times the stage's scale.
private struct StageFrame: ViewModifier {
    let width: CGFloat?
    let height: CGFloat?

    @Environment(\.stageScale) private var scale

    func body(content: Content) -> some View {
        content.frame(width: width.map { $0 * scale }, height: height.map { $0 * scale })
    }
}

extension View {
    /// `.font(.system(size:weight:design:))`, larger on a big screen's stage (`StageScale`).
    func stageFont(
        size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default, monospacedDigit: Bool = false
    ) -> some View {
        modifier(StageFont(size: size, weight: weight, design: design, monospacedDigit: monospacedDigit))
    }

    /// `.frame(width:height:)`, larger on a big screen's stage (`StageScale`).
    func stageFrame(width: CGFloat? = nil, height: CGFloat? = nil) -> some View {
        modifier(StageFrame(width: width, height: height))
    }
}
