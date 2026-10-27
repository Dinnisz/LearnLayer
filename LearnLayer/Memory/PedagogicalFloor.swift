//
//  PedagogicalFloor.swift
//  LearnLayer
//
//  An exercise never opens on the full solution. One tap reveals it.
//  An explicit "mostra tudo" is the only way past that.
//

import Foundation

enum PedagogicalFloor {
    /// Phrases that mean the student asked for the whole solution, in Portuguese or English.
    static let fullRevealPhrases = [
        "mostra tudo", "mostra-me tudo", "mostrame tudo", "mostrar tudo",
        "mostra a resolução", "mostra a resolucao", "resolução completa", "resolucao completa",
        "show me everything", "show everything", "show the full solution",
    ]

    static func requestsFullReveal(_ utterance: String, standing: [String] = []) -> Bool {
        let haystack = ([utterance] + standing).joined(separator: "\n")
        let folded = fold(haystack)
        return fullRevealPhrases.contains { folded.contains(fold($0)) }
    }

    /// Exercises start on a hint. The full solution is the next tap, unless they asked for all of it.
    static func reveal(kind: ExplanationKind, utterance: String, standing: [String] = []) -> (hintFirst: Bool, reveal: String) {
        if requestsFullReveal(utterance, standing: standing) { return (false, "inline") }
        if kind == .exercise { return (true, "on_tap") }
        return (false, "inline")
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_PT"))
            .replacingOccurrences(of: "-", with: " ")
    }
}
