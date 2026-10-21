import Foundation
import Testing
@testable import LearnLayer

/// Only the asked question is sent and answered, even when the page prints other questions.
@Suite @MainActor
struct SolveScopeTests {

    private func solution(_ labels: [String]) throws -> ProblemSolution {
        let parts = labels.map { #"{"label": "\#($0)", "asks": "a", "hint": "h", "steps": [], "answer": {"text": "A", "expression": null}}"# }
        let json = #"{"subject": "Biologia e Geologia", "parts": [\#(parts.joined(separator: ","))]}"#
        return try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
    }

    @Test func aSolutionKeepsOnlyTheAskedQuestion() throws {
        let answered = try solution(["1", "2", "3", "4"])
        #expect(answered.restricted(to: ["1"]).parts.map(\.label) == ["1"])
        #expect(answered.restricted(to: ["2", "3"]).parts.map(\.label) == ["2", "3"])
        // Brackets are not part of the identity of a label.
        #expect(try solution(["2(a)", "2(b)", "3"]).restricted(to: ["2(a)", "2(b)"]).parts.count == 2)
        #expect(try solution(["a)", "b)"]).restricted(to: ["(b)"]).parts.map(\.label) == ["b)"])
    }

    @Test func aReplyThatMatchesNoLabelIsLeftWhole() throws {
        let answered = try solution(["x", "y"])
        #expect(answered.restricted(to: ["1"]).parts.count == 2)
        #expect(answered.restricted(to: []).parts.count == 2)
    }

    @Test func theRequestNamesOnlyTheAskedLabelsAndTellsTheModelToIgnoreTheRest() {
        let message = ProblemPrompt.user(groupText: "1. Pergunta um.", labels: ["1"], figureNote: nil)
        #expect(message.contains("Use exactly these labels for the parts, one part each: 1"))
        #expect(message.contains("Answer only these"))
    }
}
