//
//  CodeBlockView.swift
//  LearnLayer
//

import SwiftUI

/// Syntax colours for code blocks: VS Code's Dark+ and Light+ themes.
///
/// The one exception to the white/black + system blue rule (council verdict,
/// 2026-10-21): the colours stay inside a code block, where they match the
/// editor the student writes in. Every other part of the panel keeps the
/// single blue accent.
enum CodeTheme {
    struct RGB: Equatable {
        var red: Double
        var green: Double
        var blue: Double

        init(_ hex: UInt32) {
            red = Double((hex >> 16) & 0xFF) / 255
            green = Double((hex >> 8) & 0xFF) / 255
            blue = Double(hex & 0xFF) / 255
        }

        var color: Color { Color(.sRGB, red: red, green: green, blue: blue) }

        /// WCAG relative luminance.
        var luminance: Double {
            func channel(_ value: Double) -> Double {
                value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
        }

        func contrast(with other: RGB) -> Double {
            let light = max(luminance, other.luminance), dark = min(luminance, other.luminance)
            return (light + 0.05) / (dark + 0.05)
        }
    }

    static func rgb(_ kind: CodeToken.Kind, dark: Bool) -> RGB {
        switch (kind, dark) {
        case (.plain, true): RGB(0xD4D4D4)
        case (.keyword, true): RGB(0x569CD6)
        case (.string, true): RGB(0xCE9178)
        case (.number, true): RGB(0xB5CEA8)
        case (.comment, true): RGB(0x6A9955)
        case (.type, true): RGB(0x4EC9B0)
        case (.function, true): RGB(0xDCDCAA)
        case (.plain, false): RGB(0x1F1F1F)
        case (.keyword, false): RGB(0x0000FF)
        case (.string, false): RGB(0xA31515)
        case (.number, false): RGB(0x098658)
        case (.comment, false): RGB(0x008000)
        case (.type, false): RGB(0x267F99)
        case (.function, false): RGB(0x795E26)
        }
    }

    static func background(dark: Bool) -> RGB { dark ? RGB(0x1E1E1E) : RGB(0xFFFFFF) }

    static func border(dark: Bool) -> Color { dark ? .white.opacity(0.1) : .black.opacity(0.12) }

    /// The tokens as one coloured string.
    static func attributed(_ tokens: [CodeToken], dark: Bool) -> AttributedString {
        var result = AttributedString()
        for token in tokens {
            var run = AttributedString(token.text.replacingOccurrences(of: "\t", with: "    "))
            run.foregroundColor = rgb(token.kind, dark: dark).color
            result += run
        }
        return result
    }
}

/// A program as an editor shows it: monospaced, every line and indent kept,
/// coloured by token. A long line scrolls sideways rather than wrapping, so
/// the indentation always reads true.
struct CodeBlockView: View {
    let block: CodeBlock
    var fontSize: CGFloat = 13

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.stageScale) private var stageScale

    var body: some View {
        let dark = colorScheme == .dark
        ScrollView(.horizontal, showsIndicators: false) {
            Text(CodeTheme.attributed(block.tokens, dark: dark))
                .stageFont(size: fontSize, design: .monospaced)
                .lineSpacing(fontSize * 0.25 * stageScale)
                .fixedSize(horizontal: true, vertical: true)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CodeTheme.background(dark: dark).color)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(CodeTheme.border(dark: dark), lineWidth: 1)
        )
    }
}

/// A text that may hold code: the prose drawn as the caller draws it, each
/// code block as a `CodeBlockView`. Text without code is passed straight
/// through, so it looks exactly as before.
struct ProseAndCode<Prose: View>: View {
    let text: String
    var fontSize: CGFloat = 13
    var spacing: CGFloat = 8
    @ViewBuilder let prose: (String) -> Prose

    var body: some View {
        let segments = CodeText.segments(text)
        if segments.contains(where: \.isCode) {
            VStack(alignment: .leading, spacing: spacing) {
                ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                    switch segment {
                    case .prose(let line): prose(line)
                    case .code(let block): CodeBlockView(block: block, fontSize: fontSize)
                    }
                }
            }
        } else {
            prose(text)
        }
    }
}
