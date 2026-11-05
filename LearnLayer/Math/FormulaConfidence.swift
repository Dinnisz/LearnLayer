//
//  FormulaConfidence.swift
//  LearnLayer
//

import Foundation
import SwiftMath

/// Whether a formula read on the Mac is sure enough to show without the cloud's reading.
enum FormulaConfidence {
    /// The least sure token of a reading that is shown.
    static let minLogprob = -1.0

    /// - latex: the cleaned LaTeX.
    /// - referenceText: the text the formula should come from; its digits bound the formula's.
    static func accepts(_ latex: String, reading: FormulaReader.Reading, referenceText: String?) -> Bool {
        guard reading.minLogprob >= minLogprob,
              balanced(latex, open: "(", close: ")"), balanced(latex, open: "{", close: "}"),
              typesets(latex) else { return false }
        if let referenceText, referenceText.contains(where: { $0.isASCII && $0.isNumber }) {
            return digits(latex, within: referenceText)
        }
        return true
    }

    static func balanced(_ latex: String, open: Character, close: Character) -> Bool {
        var depth = 0
        for character in latex {
            if character == open { depth += 1 } else if character == close {
                depth -= 1
                if depth < 0 { return false }
            }
        }
        return depth == 0
    }

    /// SwiftMath parses it, with the app's own commands (\sen, \arctg…).
    static func typesets(_ latex: String) -> Bool {
        MathSymbols.register()
        var error: NSError?
        return MTMathListBuilder.build(fromString: LatexText.normalized(latex), error: &error) != nil && error == nil
    }

    /// Every digit of the formula is in the text, as many times or more.
    static func digits(_ latex: String, within text: String) -> Bool {
        var available: [Character: Int] = [:]
        for character in text where character.isASCII && character.isNumber { available[character, default: 0] += 1 }
        for character in latex where character.isASCII && character.isNumber {
            guard let count = available[character], count > 0 else { return false }
            available[character] = count - 1
        }
        return true
    }
}
