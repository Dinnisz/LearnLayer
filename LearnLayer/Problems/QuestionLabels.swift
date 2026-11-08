//
//  QuestionLabels.swift
//  LearnLayer
//

import Foundation

/// The label shapes and the judgement calls of question detection that need no PDF page,
/// so they can be tested on plain strings.
enum QuestionLabels {
    /// A numbered item with three or four levels ("1.2.1", "2.3.1.4"), at the start of a line and
    /// followed by a space or the end of the line. The trailing "." or ")" is part of the match.
    /// The label is the first group; the second is the question it belongs to ("1").
    static let nestedExpression = try! NSRegularExpression(
        pattern: #"(?m)^[ \t]*((\d{1,2})(?:\.\d{1,2}){2,3})[\.\)]?(?!\d)(?=[ \t\x{00A0}]|$)"#
    )

    /// "(1)   1.   2)   1o)   1.º)" followed by text, or alone on its line before a sentence.
    /// An ordinal mark after the number ("o", "º", "°") is how many Portuguese papers number items.
    /// A label with its marks glued on («6)(3.0)Seja», the text layer of a TeX paper) is one too.
    static let topPattern = #"(?m)^[ \t]*(\(?(\d{1,2})(?:[\.\)]|\.?[ºo°]\)))(?:[ \t]+(?=[\p{L}(\[])|[ \t]*\n(?=[ \t]*\p{Lu})|(?<=\))(?=\(\d{1,2}(?:[.,]\d{1,2})?\)))"#

    /// An ordinal label ("2o)") that sits after other text on its line, as the second column's
    /// number does when the text layer stores both columns on one line.
    static let midLineOrdinalExpression = try! NSRegularExpression(
        pattern: #"(?<=\s)((\d{1,2})[ºo°]\))(?:[ \t]+(?=[\p{L}(\[])|[ \t]*\n(?=[ \t]*\p{Lu}))"#
    )

    /// Words that introduce rows to match or gaps to fill, whose "(a)" lines are answered together.
    private static let optionsIntroduction = try! NSRegularExpression(
        pattern: #"(?i)coluna|associ|relacion|complet|lacuna|espa[cç]o|preench|selecion|assinal|ordene|match|fill|column|(?m)^[ \t]*\(\d\)"#
    )

    /// True when the text has a digit or an operator: a formula or a value, not words.
    static func isMathLike(_ text: String) -> Bool {
        text.unicodeScalars.contains { $0.properties.numericType != nil || "=<>≤≥+−×÷^√∑∫∞±/".unicodeScalars.contains($0) }
    }

    /// A name with arguments ("g(x)", "f'(x)") or anything math-like.
    static func isShortFormula(_ text: String) -> Bool {
        if isMathLike(text) { return true }
        // "|x|": an absolute value is a formula, however few letters it has.
        if text.filter({ $0 == "|" }).count >= 2 { return true }
        let scalars = Array(text.unicodeScalars)
        for (index, scalar) in scalars.enumerated() where scalar == "(" && index > 0 {
            if CharacterSet.letters.contains(scalars[index - 1]) || scalars[index - 1] == "'" { return true }
        }
        return false
    }

    /// Whether a "(a)" at the start of a line is a real part (an alínea) of the question above it,
    /// given what follows the label up to the next label and what the question says before it.
    /// `numbered`: the page numbers its questions "1.", "2.1.", "I.1)", so a short "(a)" may be
    /// a row to match or a gap to fill instead.
    static func isSubItem(body: String, instructions: String, numbered: Bool) -> Bool {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let opening = trimmed.first else { return false }
        let firstLine = trimmed.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: true).first.map(String.init) ?? trimmed
        let letters = trimmed.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        // A header row "(a) (b) (c) (d)": the next thing is another label.
        if firstLine.range(of: #"^\(?[a-h]\)(\s|$)"#, options: .regularExpression) != nil { return false }
        // A gap inside a sentence: "(a) , originando".
        if ",.;:".contains(opening) { return false }
        let range = NSRange(location: 0, length: (instructions as NSString).length)
        let introducesOptions = lettersAreOptions.firstMatch(in: instructions, range: range) != nil
        if introducesOptions { return false }
        // "(c) g(x)": a formula is a whole part, however few letters it has.
        if letters < 3 { return isShortFormula(firstLine) }
        if numbered, letters < 80, !isMathLike(firstLine) {
            return optionsIntroduction.firstMatch(in: instructions, range: range) == nil
        }
        return true
    }

    /// "For each letter, the number of the option": the letters are gaps to fill or rows to match.
    static let lettersAreOptions = try! NSRegularExpression(
        pattern: #"(?i)para cada letra|pour chaque lettre|for each letter|cada espaço|each gap|chaque espace"#
    )
}
