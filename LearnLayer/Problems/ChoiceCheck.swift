//
//  ChoiceCheck.swift
//  LearnLayer
//

import Foundation

/// Multiple-choice answers must name exactly one of the listed options. A
/// reply that hedges ("the closest is (C)"), names several letters or one
/// that isn't offered can't be trusted and goes to the stronger model.
enum ChoiceCheck {
    /// The option letters printed for the part `label` ("(A)"…"(D)"), from the
    /// group's text: its statement up to the next part. Empty when the part
    /// isn't multiple choice.
    static func options(for label: String, in text: String, labels: [String]) -> Set<Character> {
        let string = text as NSString
        func start(of label: String) -> Int? {
            let pattern = #"(?m)^[ \t]*"# + NSRegularExpression.escapedPattern(for: label) + #"[.)]?(?=[ \t\n])"#
            return (try? NSRegularExpression(pattern: pattern))?.firstMatch(in: text, range: NSRange(location: 0, length: string.length))?.range.location
        }
        var segment = text
        if let begin = start(of: label) {
            let end = labels.filter { $0 != label }.compactMap(start(of:)).filter { $0 > begin }.min() ?? string.length
            segment = string.substring(with: NSRange(location: begin, length: end - begin))
        } else if labels.count > 1 {
            return []
        }
        // Multiple choice when options start lines: "(A) …" or a row "(A) (B)
        // (C) (D)" (not "praia do Barril (B)" inside a sentence). Two columns
        // put the others mid-line, so all of them count then.
        let rows = matches(#"(?m)^[ \t]*((?:\([A-H]\)[ \t]*)+)"#, in: segment, whole: true)
        guard Set(rows.flatMap { matches(#"\(([A-H])\)"#, in: $0) }).count >= 2 else { return [] }
        return Set(matches(#"\(([A-H])\)"#, in: segment))
    }

    /// The option letters an answer names: "(B)", "Opção B", "B — …".
    static func letters(in answer: String) -> Set<Character> {
        Set(matches(#"\(([A-H])\)"#, in: answer)
            + matches(#"(?:[Oo]p[çc][ãa]o|[Oo]ption|[Dd]iagrama?|[Aa]lternativa|[Rr]esposta|[Aa]nswer)\s*:?\s*\(?([A-H])\b"#, in: answer)
            + matches(#"^\s*\(?([A-H])\)?(?=[\s.,:;—–-]|$)"#, in: answer))
    }

    /// "The closest is…", "none of the options…".
    static func isHedged(_ answer: String) -> Bool {
        let hedges = #"(?i)closest|none of the|none exactly|not exactly|mais próxim|aproxima-se mais|nenhuma das|nenhum dos|nenhuma opção|la plus proche|aucune des"#
        return answer.range(of: hedges, options: .regularExpression) != nil
    }

    /// Exactly one of the offered letters, without hedging (or not multiple choice).
    static func isUsable(_ answer: String, options: Set<Character>) -> Bool {
        guard !options.isEmpty else { return true }
        let named = letters(in: answer)
        return !isHedged(answer) && named.count == 1 && named.isSubset(of: options)
    }

    private static func matches(_ pattern: String, in text: String) -> [Character] {
        matches(pattern, in: text, whole: true).compactMap(\.first)
    }

    /// The first group of every match.
    private static func matches(_ pattern: String, in text: String, whole: Bool) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let string = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: string.length)).map {
            string.substring(with: $0.range(at: 1))
        }
    }
}
