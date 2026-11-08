//
//  SolutionLanguageCheck.swift
//  LearnLayer
//

import Foundation

/// An answer written partly in another language than the tutor's (Settings): a cheaper model
/// sometimes titles its steps in Portuguese, Brazilian at that ("Área da arruela"), under English
/// notes. Read by the app from the words themselves; such an answer goes to the stronger model.
enum SolutionLanguageCheck {
    /// Fields in the other language before the answer is sent on (one stray title is tolerated).
    static let minimumFlagged = 2

    /// True when at least `minimumFlagged` of the texts the student reads are in the other language.
    static func mismatch(_ solution: ProblemSolution, language: TutorLanguage) -> Bool {
        var flagged = 0
        for part in solution.parts {
            for text in texts(of: part) where isOtherLanguage(text, tutor: language) {
                flagged += 1
                if flagged >= minimumFlagged { return true }
            }
        }
        return false
    }

    /// What the student reads in a part; not `asks`, which may restate the exam in its own language.
    static func texts(of part: ProblemSolution.Part) -> [String] {
        var texts = [part.topic ?? "", part.hint, part.answer.text] + part.steps + (part.followUps ?? [])
        for card in part.cards ?? [] {
            texts += [card.title, card.note ?? "", card.say ?? ""]
        }
        return texts.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Portuguese words that are not English ("do", "no", "a", "e" are both, or maths).
    private static let portugueseWords: Set<String> = [
        "da", "das", "de", "dos", "na", "nas", "nos", "em", "ou", "para", "por", "que", "com", "uma", "não", "são",
        "é", "entre", "qual", "quando", "então", "como", "pelo", "pela", "também", "sobre", "isso", "este", "esta",
        "temos", "onde", "porque", "cada", "logo", "seja", "dado", "valor", "calcular", "calcula-se",
    ]

    /// English words that are not Portuguese ("for" is: "se x for positivo").
    private static let englishWords: Set<String> = [
        "the", "of", "and", "is", "are", "to", "with", "from", "this", "that", "we", "by", "then", "which", "into",
        "its", "be", "find", "use", "gives", "where",
    ]

    /// A field mostly in the other language: two of its words give it away.
    static func isOtherLanguage(_ text: String, tutor: TutorLanguage) -> Bool {
        let words = Self.words(in: text)
        guard !words.isEmpty else { return false }
        var score = 0
        for (index, word) in words.enumerated() {
            let lower = word.lowercased()
            switch tutor {
            case .en:
                // "de Moivre", "de Morgan": a name, not Portuguese.
                if lower == "de", index + 1 < words.count, words[index + 1].first?.isUppercase == true { continue }
                if portugueseWords.contains(lower) {
                    score += 1
                } else if lower.contains(where: { "ãõç".contains($0) })
                            || ((index == 0 || word.first?.isLowercase == true) && lower.contains(where: { "áéíóúâêôà".contains($0) })) {
                    // An accented word, not a name inside a sentence ("l'Hôpital", "Poincaré").
                    score += 1
                }
            case .pt:
                if englishWords.contains(lower) { score += 1 }
            }
            if score >= 2 { return true }
        }
        return false
    }

    /// The words outside quotations ("…", “…”, «…») and maths ($…$, \(…\), \text{…}).
    private static func words(in text: String) -> [String] {
        var plain = text
        for pattern in [#""[^"]*""#, #"“[^”]*”"#, #"«[^»]*»"#, #"\$[^$]*\$"#, #"\\\(.*?\\\)"#, #"\\[a-zA-Z]+\{[^}]*\}"#] {
            plain = plain.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        return plain.components(separatedBy: CharacterSet.letters.union(CharacterSet(charactersIn: "-'")).inverted)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-'")) }
            .filter { !$0.isEmpty }
    }
}
