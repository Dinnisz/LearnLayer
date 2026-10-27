//
//  OptionFigures.swift
//  LearnLayer
//

import Foundation

/// When a multiple-choice item's options are drawings, the figure transcription lists
/// what each option shows, one line per letter ("(A): the field lines point inwards").
/// The spoken turn gets that list so the mascot can name each wrong option's own flaw.
nonisolated enum OptionFigures {
    /// The prompt rule both the solver and the figure reader follow.
    static let transcriptionRule = """
        When the options (A)–(D) are themselves drawings, graphs, diagrams or images, \
        describe EVERY option separately, one line each, starting with its letter: \
        "(A): <what it shows>", "(B): …", in order. For each, say the features that decide \
        whether it is right (direction, sign, shape, labels, values, what is connected), so \
        a reader who cannot see it can tell the options apart. Never merge two options \
        into one line.
        """

    /// Letter → description, in letter order, from lines like "(A): …", "A) …", "Opção B – …".
    static func parse(_ figure: String?) -> [(letter: String, text: String)] {
        guard let figure, !figure.isEmpty else { return [] }
        let pattern = #"^\s*(?:[-•*]\s*)?(?:op(?:ç|c)[aã]o|option)?\s*\(?([A-E])\)?\s*[:\-–—.)]\s*(.+)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines, .caseInsensitive]) else { return [] }
        let ns = figure as NSString
        var found: [String: String] = [:]
        for match in regex.matches(in: figure, range: NSRange(location: 0, length: ns.length)) {
            let letter = ns.substring(with: match.range(at: 1)).uppercased()
            let text = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            if found[letter] == nil, !text.isEmpty { found[letter] = text }
        }
        // A lone "A." could be prose; two or more letters make it an option list.
        guard found.count >= 2 else { return [] }
        return found.keys.sorted().map { ($0, found[$0]!) }
    }

    /// The block added to the voice turn's work context, or nil when there is no option list.
    static func contextBlock(_ figure: String?) -> String? {
        let options = parse(figure)
        guard !options.isEmpty else { return nil }
        let lines = options.map { "(\($0.letter)): \($0.text)" }
        return "Options as drawn (for each wrong option, name its own flaw from this list):\n"
            + lines.joined(separator: "\n")
    }
}
