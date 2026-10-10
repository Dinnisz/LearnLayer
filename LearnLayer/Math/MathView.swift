//
//  MathView.swift
//  LearnLayer
//

import AppKit
import SwiftUI

#if canImport(SwiftMath)
import SwiftMath
#endif

/// A typeset LaTeX formula in white, with \color{accent}{…} in the system
/// accent blue and \color{second}{…} in a soft white. Until the SwiftMath
/// package is added, it falls back to the LaTeX source as plain text.
struct MathView: View {
    let latex: String
    var fontSize: CGFloat = 20

    var body: some View {
        #if canImport(SwiftMath)
        MathLabel(latex: Self.resolvingColors(latex), fontSize: fontSize)
            .fixedSize()
        #else
        Text(verbatim: latex)
            .font(.system(size: fontSize * 0.8, design: .monospaced))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
        #endif
    }

    /// Our colour names, as the hex colours the renderer understands.
    static func resolvingColors(_ latex: String) -> String {
        let accent = NSColor.controlAccentColor.usingColorSpace(.sRGB) ?? .systemBlue
        let hex = String(
            format: "#%02X%02X%02X",
            Int(accent.redComponent * 255), Int(accent.greenComponent * 255), Int(accent.blueComponent * 255)
        )
        return latex
            .replacingOccurrences(of: "\\color{accent}", with: "\\color{\(hex)}")
            .replacingOccurrences(of: "\\color{second}", with: "\\color{#B8B8B8}")
            .replacingOccurrences(of: "\\textcolor{accent}", with: "\\color{\(hex)}")
            .replacingOccurrences(of: "\\textcolor{second}", with: "\\color{#B8B8B8}")
    }
}

#if canImport(SwiftMath)
private struct MathLabel: NSViewRepresentable {
    let latex: String
    let fontSize: CGFloat

    func makeNSView(context: Context) -> MTMathUILabel {
        let label = MTMathUILabel()
        label.labelMode = .display
        label.textAlignment = .center
        configure(label)
        return label
    }

    func updateNSView(_ label: MTMathUILabel, context: Context) {
        configure(label)
    }

    private func configure(_ label: MTMathUILabel) {
        label.latex = latex
        label.fontSize = fontSize
        label.textColor = .white
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: MTMathUILabel, context: Context) -> CGSize? {
        nsView.intrinsicContentSize
    }
}
#endif
