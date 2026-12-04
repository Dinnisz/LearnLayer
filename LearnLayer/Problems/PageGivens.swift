//
//  PageGivens.swift
//  LearnLayer
//

import Foundation

/// The data a sheet prints once for every question ("Considere g = 10 m s⁻²" in its header): a
/// captured area that leaves it out still gets it, so the solver never assumes g = 9,8 when the
/// sheet says otherwise. Read from the whole page; only lines the capture doesn't already hold.
nonisolated enum PageGivens {
    /// The given-data lines of `page` that aren't in `question`, at most `limit` of them.
    static func lines(in page: String, question: String, limit: Int = 8) -> [String] {
        let inQuestion = squeezed(question)
        var found: [String] = []
        for raw in page.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.count <= 200, isGiven(line) else { continue }
            let key = squeezed(line)
            guard !key.isEmpty, !inQuestion.contains(key), !found.map(squeezed).contains(key) else { continue }
            found.append(line)
            if found.count == limit { break }
        }
        return found
    }

    /// "Considere g = 10 m s-2", "Use g = 10 m/s²", "Dados: c = 3,0 × 10⁸ m/s", "Take g = 9.8 N/kg".
    static func isGiven(_ line: String) -> Bool {
        let folded = line.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt"))
        let assignment = #"[A-Za-zΑ-ω][A-Za-z0-9_Α-ω]{0,3}\s*[=≈]\s*-?\d"#
        guard folded.range(of: assignment, options: .regularExpression) != nil else { return false }
        let lead = #"^\s*(\(?[a-z0-9]{1,3}[\).]\s*)?(considere|considera|considerar|admita|admite|use|usa|utilize|tome|toma|dados?|constantes?|consider|take|assume|given|data|where)\b"#
        let gravity = #"(^|[^a-z])g\s*[=≈]\s*\d"#
        return folded.range(of: lead, options: .regularExpression) != nil
            || folded.range(of: gravity, options: .regularExpression) != nil
    }

    /// The text to add to the request, or nil when there is nothing to add.
    static func note(_ lines: [String]) -> String? {
        guard !lines.isEmpty else { return nil }
        return "\n\nData printed elsewhere on the same page (outside the captured area; use these values, "
            + "not textbook defaults):\n" + lines.joined(separator: "\n")
    }

    private static func squeezed(_ text: String) -> String {
        text.lowercased().filter { !$0.isWhitespace }
    }
}
