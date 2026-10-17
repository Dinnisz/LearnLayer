//
//  ReadingAnswerCheck.swift
//  LearnLayer
//

import Foundation

/// A fast answer that only points at lines, tells the student to do the work,
/// says the excerpt is missing, or skips items an open question asked for,
/// is sent to the strong model once.
enum ReadingAnswerCheck {
    /// `hasOptions` is a multiple-choice part. Those answers are a letter, not a paragraph.
    /// `question` is what was asked (`part.asks`, or the printed stem). Empty skips the item count.
    static func needsEscalation(answer: String, hasOptions: Bool, question: String = "") -> Bool {
        if hasOptions { return false }
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if delegatesToTheReader(trimmed) { return true }
        if claimsTheSourceIsMissing(trimmed) { return true }
        if citesLinesWithoutContent(trimmed) { return true }
        let words = trimmed.split { !$0.isLetter && !$0.isNumber }.filter { $0.contains(where: \.isLetter) }
        if words.count < 4 { return true }
        if let requested = requestedCount(in: question),
           concreteItemCount(in: trimmed, category: requested.category) < requested.count {
            return true
        }
        return false
    }

    /// "O aluno deve identificar…", "deve comparar-se…", "the student should",
    /// "you should identify", "el alumno debe", "l'élève doit", "der Schüler soll".
    private static func delegatesToTheReader(_ answer: String) -> Bool {
        let folded = fold(answer)
        let patterns = [
            #"\bo aluno deve\b"#,
            #"\ba aluna deve\b"#,
            #"\bos alunos devem\b"#,
            #"\bas alunas devem\b"#,
            #"\bdeve identificar\b"#,
            #"\bdevem identificar\b"#,
            #"\bdeve comparar-se\b"#,
            #"\bthe student should\b"#,
            #"\byou should (identify|compare|find|name)\b"#,
            #"\bel alumno debe\b"#,
            #"\bla alumna debe\b"#,
            #"\blos alumnos deben\b"#,
            #"\bl'eleve doit\b"#,
            #"\bles eleves doivent\b"#,
            #"\bder schuler soll\b"#,
            #"\bdie schulerin soll\b"#,
            #"\bdeve basear-se\b"#,
            #"\bdevem basear-se\b"#,
            #"\bshould be based\b"#,
            #"\bmust be based\b"#,
            #"\bdebe basarse\b"#,
            #"\bdoit se baser\b"#,
            #"\bsoll basieren\b"#,
        ]
        return patterns.contains { folded.range(of: $0, options: .regularExpression) != nil }
    }

    /// "não se encontram no excerto", "not in the excerpt", "ne figure pas", "nicht im Text".
    private static func claimsTheSourceIsMissing(_ answer: String) -> Bool {
        let folded = fold(answer)
        let patterns = [
            #"\bnao se encontram? no (?:excerto|texto|documento|trecho|passage)\b"#,
            #"\bnao esta disponivel\b"#,
            #"\bnot in the (?:provided )?(?:excerpt|text|passage)\b"#,
            #"\bnot available\b"#,
            #"\bno se encuentra\b"#,
            #"\bno esta disponible\b"#,
            #"\bne figure pas\b"#,
            #"\bnicht im text\b"#,
            #"\bnicht verfugbar\b"#,
        ]
        return patterns.contains { folded.range(of: $0, options: .regularExpression) != nil }
    }

    /// "nas linhas 23 a 27" with no quotation and almost no other words.
    private static func citesLinesWithoutContent(_ answer: String) -> Bool {
        let lineWord = #"(?i)\b(linhas?|lines?|versos?|verses?|líneas?|lineas?|zeilen)\b"#
        guard answer.range(of: lineWord, options: .regularExpression) != nil,
              answer.range(of: #"\d"#, options: .regularExpression) != nil else { return false }
        if hasQuotation(answer) { return false }
        let stripped = answer.replacingOccurrences(
            of: #"(?i)\b(linhas?|lines?|versos?|verses?|líneas?|lineas?|zeilen)\s*\d+\s*(?:\s*(?:a|to|–|-|—)\s*\d+)?\b"#,
            with: " ", options: .regularExpression
        )
        let words = stripped.split { !$0.isLetter }.filter { $0.count > 2 }
        return words.count < 8
    }

    /// "duas sensações", "three examples", "2 causas". Line numbers are not a request.
    private static func requestedCount(in question: String) -> (count: Int, category: String)? {
        let folded = fold(question)
        guard !folded.isEmpty else { return nil }
        let words = "duas|dois|two|deux|zwei|tres|three|trois|drei|quatro|four|quatre|vier|cinco|five|cinq|funf"
        let pattern = "\\b(\(words)|[2-5])\\s+([a-z]{4,})\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(folded.startIndex..., in: folded)
        for match in regex.matches(in: folded, range: range) {
            guard match.numberOfRanges > 2,
                  let numberRange = Range(match.range(at: 1), in: folded),
                  let nounRange = Range(match.range(at: 2), in: folded) else { continue }
            let noun = String(folded[nounRange])
            if isLineNoun(noun) { continue }
            guard let count = numberValue(String(folded[numberRange])) else { continue }
            return (count, noun)
        }
        return nil
    }

    /// Pieces separated by "e" / "and" / "y" / "et" / "und" or a comma, ignoring the asked-for category.
    private static func concreteItemCount(in answer: String, category: String) -> Int {
        var text = fold(answer)
        text = text.replacingOccurrences(
            of: #"(?i)\b(linhas?|lines?|versos?|verses?|lineas?|zeilen)\s*\d+\s*(?:\s*(?:a|to|–|-|—)\s*\d+)?"#,
            with: " ", options: .regularExpression
        )
        let separators = [#"\s*,\s*"#, #"\s*;\s*"#, #"\s+e\s+"#, #"\s+and\s+"#, #"\s+y\s+"#, #"\s+et\s+"#, #"\s+und\s+"#]
        for separator in separators {
            text = text.replacingOccurrences(of: separator, with: " | ", options: .regularExpression)
        }
        return text.components(separatedBy: " | ").filter { chunk in
            contentWords(chunk).contains { word in
                !ignoredWords.contains(word) && !isCategory(word, category)
            }
        }.count
    }

    private static func contentWords(_ text: String) -> [String] {
        text.split { !$0.isLetter }.map(String.init).filter { $0.count >= 4 }
    }

    private static func isCategory(_ word: String, _ category: String) -> Bool {
        guard category.count >= 4, word.count >= 4 else { return false }
        let stem = category.prefix(5)
        return word.hasPrefix(stem) || category.hasPrefix(word.prefix(5))
    }

    private static func isLineNoun(_ noun: String) -> Bool {
        ["linha", "line", "linea", "zeile", "verso", "verse"].contains { noun.hasPrefix($0) }
    }

    private static func numberValue(_ token: String) -> Int? {
        if let value = Int(token), (2...5).contains(value) { return value }
        let values = [
            "duas": 2, "dois": 2, "two": 2, "deux": 2, "zwei": 2,
            "tres": 3, "three": 3, "trois": 3, "drei": 3,
            "quatro": 4, "four": 4, "quatre": 4, "vier": 4,
            "cinco": 5, "five": 5, "cinq": 5, "funf": 5,
        ]
        return values[token]
    }

    private static let ignoredWords: Set<String> = [
        "aluno", "aluna", "alunos", "alunas", "student", "students", "eleve", "eleves",
        "schuler", "schulerin", "reader", "lecteur",
        "deve", "devem", "debe", "deben", "should", "must", "soll", "sollen", "doit", "doivent",
        "identificar", "identifique", "identify", "identifier", "identifizieren",
        "comparar", "compare", "comparer",
        "linhas", "linha", "lines", "line", "lineas", "zeilen", "versos", "verso", "verses",
        "texto", "text", "texte", "passage", "excerto", "excerpt",
        "seguintes", "seguinte", "following", "identificadas", "identificada", "identified",
        "duas", "dois", "tres", "two", "three", "four", "five", "quatro", "cinco",
        "deux", "trois", "quatre", "cinq", "zwei", "drei", "vier", "funf",
        "presentes", "presente", "present",
    ]

    private static func hasQuotation(_ answer: String) -> Bool {
        let patterns = [
            #"«[^»]{8,}»"#,
            #"“[^”]{8,}”"#,
            #""[^"]{8,}""#,
            #"'[^']{8,}'"#,
        ]
        return patterns.contains { answer.range(of: $0, options: .regularExpression) != nil }
    }

    private static func fold(_ text: String) -> String {
        let stripped = String(text.decomposedStringWithCanonicalMapping.unicodeScalars.filter {
            !CharacterSet.nonBaseCharacters.contains($0)
        })
        return stripped
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
            .lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
    }
}
