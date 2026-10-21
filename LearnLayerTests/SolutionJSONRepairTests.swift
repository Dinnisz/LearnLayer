import Foundation
import Testing
@testable import LearnLayer

/// A solution reply with a bracket slip is repaired instead of costing a second call.
@Suite @MainActor
struct SolutionJSONRepairTests {

    private static let wellFormed = #"""
    {"subject": "Física", "parts": [{"label": "1", "asks": "a", "hint": "h", "steps": ["um", "dois"], "uses": [], "answer": {"text": "B", "expression": null}}], "checks": []}
    """#

    @Test func anArrayThatWasNeverClosedBeforeTheNextKeyIsRepaired() throws {
        // "steps" lost its "]": the next key "uses" lands inside the array ("Unexpected character ':' in array").
        let broken = #"""
        {"subject": "Física", "parts": [{"label": "1", "asks": "a", "hint": "h", "steps": ["um", "dois", "uses": [], "answer": {"text": "B", "expression": null}}], "checks": []}
        """#
        #expect((try? JSONSerialization.jsonObject(with: Data(broken.utf8))) == nil)
        let decoded = try OpenRouterClient.decode(ProblemSolution.self, fromContent: broken)
        #expect(decoded.parts.count == 1)
        #expect(decoded.parts[0].steps == ["um", "dois"])
        #expect(decoded.parts[0].answer.text == "B")
    }

    @Test func aMismatchedBracketIsRepaired() throws {
        let objectClosedWithABracket = #"""
        {"subject": "Física", "parts": [{"label": "1", "asks": "a", "hint": "h", "steps": ["um"], "answer": {"text": "C", "expression": null]}], "checks": []}
        """#
        let decoded = try OpenRouterClient.decode(ProblemSolution.self, fromContent: objectClosedWithABracket)
        #expect(decoded.parts[0].answer.text == "C")
        let arrayClosedWithABrace = #"""
        {"subject": "Física", "parts": [{"label": "1", "asks": "a", "hint": "h", "steps": ["um", "dois"}, "answer": {"text": "D", "expression": null}}], "checks": []}
        """#
        let second = try OpenRouterClient.decode(ProblemSolution.self, fromContent: arrayClosedWithABrace)
        #expect(second.parts[0].steps == ["um", "dois"])
        #expect(second.parts[0].answer.text == "D")
    }

    @Test func validJSONAndTextInsideStringsAreLeftAlone() throws {
        #expect(SolutionJSON.closingSlippedBrackets(Self.wellFormed) == Self.wellFormed)
        let tricky = #"{"a": ["x: y", "]", "}"], "b": {"c": "[{"}}"#
        #expect(SolutionJSON.closingSlippedBrackets(tricky) == tricky)
        let decoded = try OpenRouterClient.decode(ProblemSolution.self, fromContent: Self.wellFormed)
        #expect(decoded.parts[0].steps == ["um", "dois"])
    }
}
