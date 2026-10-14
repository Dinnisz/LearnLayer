//
//  MathCheck.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import SwiftMath
import SwiftUI

/// Debug-only: every formula in the saved solutions (and in the paper
/// evaluation's reports with `-evalDir`) through the renderer: which can't
/// be typeset as written, which can't after `LatexText.normalized`, which are
/// prose, and which readable fallbacks lost a digit. No model call.
/// Launch with `-mathCheck`; the report goes to the temporary folder and stdout.
enum MathCheck {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-mathCheck") }

    static func run() {
        var files: [URL] = []
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            files.append(support.appendingPathComponent("LearnLayer/solutions.json"))
        }
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-evalDir"), index + 1 < arguments.count {
            files.append(URL(fileURLWithPath: arguments[index + 1]).appendingPathComponent("out/solutions.json"))
        }
        var strings: Set<String> = []
        for file in files {
            guard let data = try? Data(contentsOf: file), let json = try? JSONSerialization.jsonObject(with: data) else { continue }
            collect(json, into: &strings)
        }
        var rawFailures: [String] = [], newFailures: [String] = [], prose = 0, lostDigits: [String] = []
        // `-mathSamples`: only the drawn samples below.
        if ProcessInfo.processInfo.arguments.contains("-mathSamples") { strings = [] }
        for latex in strings.sorted() where !latex.isEmpty {
            if !renders(MathView.withAccents(latex)) { rawFailures.append(latex) }
            if LatexText.isProse(latex) {
                prose += 1
                if digits(LatexText.unicode(latex)) != digits(latex) { lostDigits.append(latex) }
                continue
            }
            if !renders(MathView.withAccents(LatexText.normalized(latex))) {
                newFailures.append(latex)
                if digits(LatexText.unicode(latex)) != digits(latex) { lostDigits.append(latex) }
            }
        }
        var lines = [
            "# Math check", "",
            "\(strings.count) formulas · fail as written \(rawFailures.count) · fail after normalizing \(newFailures.count) (shown as Unicode) · prose \(prose) · fallbacks that lost a digit \(lostDigits.count)",
            "", "## Still failing (with their readable fallback)",
        ]
        lines += newFailures.map { "- `\($0)` → \(LatexText.unicode($0))" }
        lines += ["", "## Lost digits"] + lostDigits.map { "- `\($0)` → \(LatexText.unicode($0))" }
        lines += ["", "## Failed as written (before)"] + rawFailures.prefix(60).map { "- `\($0)`" }
        // A few formulas drawn as the panel draws them, 420 points wide, to look at.
        let samples = [
            // A factorial is a close delimiter, so `4!\times` typesets. The
            // assertion is the comma: `4!,\,\times` (punctuation, a spacing
            // command, then a binary operator). Both go through the renderer.
            #"5\times 4!\times 4!"#,
            #"5\times 4!,\,\times 4!"#,
            #"n;\ \times m"#,
            #"\text{Decrescente em }]-\infty,0]\text{; crescente em }[0,3[\text{; m\'inimo relativo }4-e^{3}\text{ em }x=0"#,
            #"\text{Só } C \text{ está à distância } |OP| \text{ de } O \text{ e acima de } P"#,
            #"\text{Não é contínua em }x=3:\ -\tfrac{9}{2}\neq\tfrac{1}{6}"#,
            #"\lim_{x\to3^-}f(x)=-\tfrac92,\quad \lim_{y\to0^+}\frac{e^{y}-1}{y}\cdot\frac{1}{y+6}=\tfrac16"#,
            #"\text{Baltasar debate-se entre o desejo de uma vida plena e útil e a impossibilidade de a concretizar, pois a mutilação física e a pobreza o impedem.}"#,
            #"\begin{array}{c|ccc} x & -\infty & 0 & 3\\ \hline f' & - & 0 & + \\ f & \searrow & 4-e^3 & \nearrow \end{array}"#,
        ]
        let view = VStack(alignment: .leading, spacing: 18) {
            ForEach(samples, id: \.self) { MathView(latex: $0, fontSize: 22) }
        }
        .frame(width: 420)
        .padding(20)
        .background(Color(white: 0.15))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        if let image = renderer.cgImage {
            try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?
                .write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("MathCheck.png"))
        }
        let report = lines.joined(separator: "\n") + "\n"
        print(report)
        try? report.write(to: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("MathCheck.md"), atomically: true, encoding: .utf8)
        NSApp.terminate(nil)
    }

    /// Every "latex" and "answerLatex" string in a solution file.
    private static func collect(_ json: Any, into strings: inout Set<String>) {
        if let dictionary = json as? [String: Any] {
            for (key, value) in dictionary {
                if key == "latex" || key == "answerLatex", let text = value as? String { strings.insert(text) }
                collect(value, into: &strings)
            }
        } else if let array = json as? [Any] {
            for value in array { collect(value, into: &strings) }
        }
    }

    private static func renders(_ latex: String) -> Bool {
        // Written first, so a renderer assertion names the formula that caused it.
        if let handle = FileHandle(forWritingAtPath: "/tmp/mathcheck-last.txt") ?? {
            FileManager.default.createFile(atPath: "/tmp/mathcheck-last.txt", contents: nil)
            return FileHandle(forWritingAtPath: "/tmp/mathcheck-last.txt")
        }() {
            handle.truncateFile(atOffset: 0)
            handle.write(Data(latex.utf8))
            handle.synchronizeFile()
        }
        // As written, some formulas assert inside the typesetter instead of
        // returning an error. Count those as not rendering; normalization
        // removes the spacing that trips it.
        if LatexText.wouldTripTypesetter(latex) { return false }
        MathSymbols.register()
        let math = MTMathImage(latex: MathView.resolvingColors(latex), fontSize: 20, textColor: .white, labelMode: .display, textAlignment: .center)
        let (error, image) = math.asImage()
        return error == nil && image != nil
    }

    /// The digits of a formula (colours aside), which a fallback must keep.
    private static func digits(_ text: String) -> String {
        let plain = text.replacingOccurrences(of: #"\\(?:color|textcolor)\{[^{}]*\}"#, with: "", options: .regularExpression)
        let small = Dictionary(uniqueKeysWithValues: zip("⁰¹²³⁴⁵⁶⁷⁸⁹₀₁₂₃₄₅₆₇₈₉", "01234567890123456789"))
        return String(plain.compactMap { character -> Character? in
            if let digit = small[character] { return digit }
            return character.isASCII && character.isNumber ? character : nil
        }.sorted())
    }
}
#endif
