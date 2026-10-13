//
//  ListeningDetection.swift
//  LearnLayer
//

import Foundation

/// A listening item whose recording is not printed on the page.
/// Foundation only, so the cues can be checked without the session.
enum ListeningDetection {
    /// True when `text` (the question, plus the page it sits on) is a listening
    /// item and the spoken words are not printed. `subject` is the paper's
    /// name ("English listening", "Inglês"), which the questions alone omit.
    static func isWithoutSource(_ text: String, subject: String? = nil) -> Bool {
        let foldedText = folding(text)
        if let subject, isListeningLabel(folding(subject)) {
            return !hasSpokenSource(foldedText, original: text)
        }
        guard isListeningItem(foldedText) else { return false }
        return !hasSpokenSource(foldedText, original: text)
    }

    private static func folding(_ text: String) -> String {
        text.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en")).lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: "‘", with: "'")
    }

    /// The paper's name, not a sentence. "English listening" counts; "English" does not.
    private static func isListeningLabel(_ folded: String) -> Bool {
        if folded.range(of: #"\blistening\b"#, options: .regularExpression) != nil { return true }
        if folded.contains("compreensao") && folded.contains("oral") { return true }
        if folded.contains("comprehension") && folded.contains("oral") { return true }
        if folded.contains("document sonore") { return true }
        return false
    }

    private static func isListeningItem(_ folded: String) -> Bool {
        if hasListeningHeading(folded) { return true }
        if folded.contains("compreensao do oral") || folded.contains("compreensao oral") { return true }
        if folded.contains("listening comprehension") || folded.contains("oral comprehension") { return true }
        if folded.contains("you will hear") || folded.contains("you are going to hear") { return true }
        if folded.contains("you will listen") || folded.contains("you are going to listen") { return true }
        if folded.contains("you'll hear") || folded.contains("youll hear") { return true }
        if folded.contains("vous allez entendre") || folded.contains("vous allez ecouter")
            || folded.contains("comprehension orale") || folded.contains("comprehension de l'oral")
            || folded.contains("document sonore") {
            return true
        }
        // "listen to the", not "listening to" (a story about someone listening).
        if folded.range(of: #"\blisten to (the|a|this)\b"#, options: .regularExpression) != nil { return true }
        if folded.range(of: #"\b(the|this) recording\b"#, options: .regularExpression) != nil { return true }
        if folded.range(of: #"\b(the audio|o audio|audio \d|faixa \d|track \d)\b"#, options: .regularExpression) != nil { return true }

        let aboutTheRecording = folded.contains("texto") || folded.contains("vezes") || folded.contains("gravac")
            || folded.contains("dialogo") || folded.contains("audio")
        let willHear = folded.contains("vai ouvir") || folded.contains("vais ouvir") || folded.contains("ira ouvir")
            || folded.contains("vao ouvir")
        if willHear && aboutTheRecording { return true }
        let listenPortuguese = folded.range(of: #"\b(ouca|oucam|escuta|escutem)\b"#, options: .regularExpression) != nil
        if listenPortuguese && aboutTheRecording { return true }
        // "écoutez" alone is an ordinary verb; with the recording it is the instruction.
        let ecoutez = folded.range(of: #"\becoutez\b"#, options: .regularExpression) != nil
        let aboutFrench = folded.contains("document") || folded.contains("enregistrement")
            || folded.contains("dialogue") || folded.contains("texte")
        return ecoutez && aboutFrench
    }

    /// A heading, not a word inside a sentence. "She was listening to music" has neither.
    private static func hasListeningHeading(_ folded: String) -> Bool {
        let lines = folded.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        for line in lines {
            if line == "listening" || line == "english listening" || line == "listening comprehension" { return true }
            if line.range(of: #"(english|ingles)\s+listening"#, options: .regularExpression) != nil { return true }
            if line.range(of: #"listening\s+(comprehension|section|paper|test)"#, options: .regularExpression) != nil { return true }
            if line.range(of: #"^(part|parte|grupo|group|section)\b.*\blistening\b"#, options: .regularExpression) != nil {
                return true
            }
            if line.range(of: #"^(part|parte|grupo|group|section)\b"#, options: .regularExpression) != nil,
               line.contains("compreensao"), line.contains("oral") {
                return true
            }
        }
        return false
    }

    /// A printed transcript or a dialogue with several speaker turns.
    private static func hasSpokenSource(_ folded: String, original: String) -> Bool {
        if folded.contains("transcri") || folded.contains("transcript") || folded.contains("tape script") || folded.contains("guiao") {
            return true
        }
        let turns = original.components(separatedBy: "\n").filter { line in
            line.range(of: #"^\s*[A-Z][A-Za-zÀ-ÿ'’-]{1,20}\s*:"#, options: .regularExpression) != nil
        }
        return turns.count >= 4
    }
}
