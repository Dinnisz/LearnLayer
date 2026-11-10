//
//  AnswerLatexLanguageTests.swift
//  LearnLayerTests
//

import Foundation
import Testing
@testable import LearnLayer

/// The final answer's LaTeX is in the tutor's language like every other text: an English
/// solution of 2x² − 8 = 0 came back as "x=-2 \text{ou} x=2". No network.
@Suite
struct AnswerLatexLanguageTests {
    private func answerLatexRule(_ language: String) -> String? {
        let prompt = ProblemPrompt.system(language: language)
        guard let start = prompt.range(of: "\"answerLatex\": the final answer") else { return nil }
        let rest = prompt[start.lowerBound...]
        let end = rest.range(of: "- \"signTable\"")?.lowerBound ?? rest.endIndex
        return String(rest[..<end])
    }

    @Test func theAnswerLatexRuleNamesTheTutorLanguage() throws {
        let english = try #require(answerLatexRule("English"))
        #expect(english.contains("in English like every other"))
        #expect(english.contains(#"x=2 \text{ or } x=-2"#))
        let portuguese = try #require(answerLatexRule("Portuguese (Portugal)"))
        #expect(portuguese.contains("in Portuguese (Portugal) like every other"))
    }
}

/// An evidence item's source is named in the tutor's language: an English answer showed "Texto, l. 2".
@Suite
struct EvidenceSourceLanguageTests {
    @Test func theSourceRuleNamesTheTutorLanguage() {
        #expect(ProblemPrompt.system(language: "English").contains("\"source\": the text's name in English"))
    }
}
