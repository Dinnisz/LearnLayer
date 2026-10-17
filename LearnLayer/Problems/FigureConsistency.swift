//
//  FigureConsistency.swift
//  LearnLayer
//

import Foundation

/// The figure transcription and the answer have to describe the same curve.
/// "f' touches the axis at −1 and stays below" cannot sit next to an answer
/// that says f' changes sign there.
enum FigureConsistency {
    /// A sentence naming the clash, or nil when the two agree (or either is silent).
    static func disagreement(figure: String, answer: String) -> String? {
        let fig = fold(figure)
        let ans = fold(answer)
        guard ans.range(of: #"\b(mud\w* de sinal|chang\w* sign|troc\w* de sinal)\b"#, options: .regularExpression) != nil else {
            return nil
        }
        // The figure already says the curve crosses or changes sign: no clash.
        if fig.range(of: #"\b(mud\w* de sinal|chang\w* sign|troc\w* de sinal|cross\w*|atravess\w*|corta\w*)\b"#, options: .regularExpression) != nil {
            return nil
        }
        let touches = fig.range(of: #"\b(touch\w*|toca\w*|tangenc\w*)\b"#, options: .regularExpression) != nil
        let stays = fig.range(of: #"\b(stays below|stays above|permanece abaixo|permanece acima|mantem-se abaixo|mantem-se acima)\b"#, options: .regularExpression) != nil
            || fig.contains("until the origin") || fig.contains("ate a origem") || fig.contains("ate aa origem")
        guard touches, stays else { return nil }
        return "figure says the curve only touches and stays on one side, but the answer says it changes sign"
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
    }
}
