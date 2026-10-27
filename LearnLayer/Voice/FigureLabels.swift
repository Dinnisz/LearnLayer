//
//  FigureLabels.swift
//  LearnLayer
//

import Foundation
import PDFKit

/// Labels on the question's figure that the tutor marks while it speaks: a point (B, C, D),
/// an angle (α), an option ((B)), an ion (H⁺, SO₄²⁻), a compartment. They are found in the
/// page's own text inside the question, so the circle lands on the printed label, not on a
/// look-alike letter of a formula.
enum FigureLabels {
    /// Words that, said just before a mark, mean the figure: "o ponto [[2]]B", "o ângulo [[7]]alfa".
    static let cueWords: Set<String> = [
        "ponto", "pontos", "ângulo", "angulo", "ângulos", "opção", "opcao", "opções", "alternativa",
        "figura", "esquema", "esquemas", "ião", "iao", "iões", "ioes", "compartimento", "vértice", "vertice",
        "reta", "recta", "segmento", "lado", "point", "angle", "option", "figure", "ion", "vertex", "line",
    ]

    /// True when the words said just before `utf16` in `spoken` (up to two) hold a cue word.
    static func saidAboutTheFigure(spoken: String, at utf16: Int?) -> Bool {
        guard let utf16 else { return false }
        let text = spoken as NSString
        let end = min(max(utf16, 0), text.length)
        let before = text.substring(to: end).lowercased()
        let words = before.split(whereSeparator: { !$0.isLetter }).suffix(3).map(String.init)
        return words.contains { cueWords.contains($0) }
    }

    private static let superscripts: [Character: Character] = [
        "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
        "+": "⁺", "-": "⁻", "−": "⁻",
    ]
    private static let subscripts: [Character: Character] = [
        "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
    ]
    private static let greek: [String: [String]] = [
        "α": ["α", "𝛼", "alfa", "alpha"], "β": ["β", "𝛽"], "θ": ["θ", "𝜃"], "γ": ["γ", "𝛾"],
        "alfa": ["α", "𝛼"], "alpha": ["α", "𝛼"], "beta": ["β", "𝛽"], "teta": ["θ", "𝜃"], "theta": ["θ", "𝜃"],
    ]

    /// Ways a label may be written in the page's text, most specific first.
    /// "H +" → "H+", "H⁺", "H"; "SO4" → "SO4", "SO₄", "SO"; "(B)" → "(B)", "B)", "B".
    static func variants(of term: String) -> [String] {
        var raw = term.trimmingCharacters(in: .whitespacesAndNewlines)
        raw = raw.replacingOccurrences(of: "^", with: "").replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "{", with: "").replacingOccurrences(of: "}", with: "")
            .replacingOccurrences(of: "\\alpha", with: "α").replacingOccurrences(of: "\\beta", with: "β")
            .replacingOccurrences(of: "\\theta", with: "θ")
        let compact = raw.filter { !$0.isWhitespace }
        guard !compact.isEmpty else { return [] }
        var out: [String] = []
        func add(_ s: String) { if !s.isEmpty, !out.contains(s) { out.append(s) } }
        add(raw)
        add(compact)
        let bare = compact.filter { $0 != "(" && $0 != ")" }
        if compact.hasPrefix("("), compact.hasSuffix(")") { add("\(bare))") }
        if let names = greek[bare.lowercased()] { names.forEach(add) }
        // The letters, then digits written as subscripts and a trailing charge as superscripts.
        let letters = String(bare.prefix { $0.isLetter })
        let rest = bare.dropFirst(letters.count)
        if !letters.isEmpty, !rest.isEmpty {
            var digits = String(rest.prefix { $0.isNumber })
            var charge = String(rest.dropFirst(digits.count))
            // "SO42-": the last digit before a charge is the charge's size.
            if charge.isEmpty == false, charge.allSatisfy({ "+-−".contains($0) }), digits.count >= 2 {
                charge = String(digits.removeLast()) + charge
            } else if charge.isEmpty, digits.isEmpty == false, rest.last.map({ "+-−".contains($0) }) == true {
                charge = String(rest.last!)
            }
            let sub = String(digits.compactMap { subscripts[$0] })
            let sup = String(charge.compactMap { superscripts[$0] })
            add(letters + sub + sup)
            add(letters + digits + charge)
            add(letters + sub)
            add(letters + digits)
            add(letters)
        }
        add(bare)
        return out
    }

    /// Where `term` is printed inside `bounds` on `page` (PDF points, origin bottom-left).
    /// A label printed on its own (spaces or line breaks around it) wins over the same
    /// letters inside a word or a formula of the text.
    static func rectOnPage(of term: String, page: PDFPage, within bounds: CGRect) -> CGRect? {
        guard let text = page.string.map({ $0 as NSString }) else { return nil }
        for variant in variants(of: term) {
            var best: (score: Int, rect: CGRect)?
            var range = NSRange(location: 0, length: text.length)
            while range.length > 0 {
                let found = text.range(of: variant, options: [.literal], range: range)
                guard found.location != NSNotFound else { break }
                defer {
                    let next = found.location + max(found.length, 1)
                    range = NSRange(location: next, length: max(0, text.length - next))
                }
                let score = isolation(of: found, in: text, variant: variant)
                guard score > 0, let selection = page.selection(for: found) else { continue }
                let rect = selection.bounds(for: page)
                guard !rect.isEmpty, bounds.intersects(rect) else { continue }
                if best == nil || score > best!.score { best = (score, rect.intersection(bounds)) }
                if score >= 3 { break }
            }
            if let best { return best.rect }
        }
        return nil
    }

    /// 3: between spaces on a short line (a figure's labels); 2: between spaces in running text;
    /// 1: not inside a word; 0: part of a word.
    static func isolation(of range: NSRange, in text: NSString, variant: String) -> Int {
        func char(at index: Int) -> Character? {
            guard index >= 0, index < text.length else { return nil }
            return Character(text.substring(with: NSRange(location: index, length: 1)))
        }
        let before = char(at: range.location - 1)
        let after = char(at: NSMaxRange(range))
        let wordy: (Character?) -> Bool = { $0.map { $0.isLetter || $0.isNumber } ?? false }
        if wordy(before) || wordy(after) { return 0 }
        let lone: (Character?) -> Bool = { $0 == nil || $0!.isWhitespace || $0!.isNewline }
        guard lone(before) && lone(after) else { return 1 }
        let line = text.lineRange(for: range)
        let words = text.substring(with: line).split(whereSeparator: { $0.isWhitespace })
        return words.count <= 4 && words.allSatisfy { $0.count <= 4 } ? 3 : 2
    }

    /// `rectOnPage` where an equation of the page is drawn at `size` (origin top-left).
    static func rect(of term: String, in equation: Equation, size: CGSize) -> CGRect? {
        let bounds = equation.boundsOnPage
        guard bounds.width > 0, bounds.height > 0,
              let onPage = rectOnPage(of: term, page: equation.page, within: bounds) else { return nil }
        let sx = size.width / bounds.width, sy = size.height / bounds.height
        return CGRect(x: (onPage.minX - bounds.minX) * sx, y: (bounds.maxY - onPage.maxY) * sy,
                      width: onPage.width * sx, height: onPage.height * sy)
    }

    /// The label a mark points at on the figure, when it has one: a circle's or a
    /// highlight's term, an arrow's end. Nil for formulas and plots.
    static func label(of command: VoiceDrawingCommand) -> String? {
        switch command.kind {
        case .circle(let term), .highlight(let term): return term
        case .arrow(_, let to): return to
        default: return nil
        }
    }

    /// True when the mark belongs on the figure rather than on `latex`.
    static func goesOnThePage(_ command: VoiceDrawingCommand, latex: String?, spoken: String) -> Bool {
        guard label(of: command) != nil else { return false }
        if case .arrow = command.kind { return true }
        return SpeechMarkLayout.namesSomethingElse(command, latex: latex ?? "", spoken: spoken)
    }
}
