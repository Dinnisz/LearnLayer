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
            // With no box behind it, a soft shadow keeps it clear of the blurred page.
            .shadow(color: .black.opacity(0.7), radius: 4)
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
/// The formula drawn once into an image, which SwiftUI can size exactly.
private struct MathLabel: View {
    let latex: String
    let fontSize: CGFloat

    var body: some View {
        if let image = Self.render(latex, fontSize: fontSize) {
            Image(nsImage: image)
        } else {
            // LaTeX the renderer can't read: show the source rather than nothing.
            Text(verbatim: latex)
                .font(.system(size: fontSize * 0.8, design: .monospaced))
                .foregroundStyle(.white)
        }
    }

    private static var cache: [String: NSImage] = [:]

    static func render(_ latex: String, fontSize: CGFloat) -> NSImage? {
        let key = "\(fontSize)|\(latex)"
        if let cached = cache[key] { return cached }
        let math = MTMathImage(latex: latex, fontSize: fontSize, textColor: .white, labelMode: .display, textAlignment: .center)
        let (error, image) = math.asImage()
        guard error == nil, let image else { return nil }
        cache[key] = image
        return image
    }
}
#endif
