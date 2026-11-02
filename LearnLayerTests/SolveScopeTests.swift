import Foundation
import PDFKit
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

    private func answered(_ parts: [(label: String, answer: String)]) throws -> ProblemSolution {
        let items = parts.map {
            #"{"label": "\#($0.label)", "asks": "a", "hint": "h", "steps": [], "answer": {"text": "\#($0.answer)", "expression": null}}"#
        }
        let json = #"{"subject": "Matemática A", "parts": [\#(items.joined(separator: ","))]}"#
        return try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
    }

    private let romanGroup = ["3", "3(i)", "3(ii)", "3(iii)", "3(iv)"]

    @Test func aClickedPartShowsOnlyItsOwnAnswerFromTheGroupSolution() throws {
        let group = try answered([("3(i)", "contínua"), ("3(ii)", "crescente"), ("3(iii)", "mínimo 0"), ("3(iv)", "[0, +∞[")])
        let part = try #require(QuestionSession.part("3(iii)", in: group, groupLabels: romanGroup, allowsCombined: true))
        #expect(part.label == "3(iii)")
        #expect(part.answer.text == "mínimo 0")
        #expect(QuestionSession.showsAlone("3(iii)", in: group, groupLabels: romanGroup))
        // The model may drop the question number from the labels.
        let bare = try answered([("(i)", "contínua"), ("(ii)", "crescente"), ("(iii)", "mínimo 0"), ("(iv)", "[0, +∞[")])
        #expect(QuestionSession.part("3(iii)", in: bare, groupLabels: romanGroup, allowsCombined: true)?.answer.text == "mínimo 0")
        #expect(QuestionSession.part("3(ii)", in: bare, groupLabels: romanGroup, allowsCombined: true)?.answer.text == "crescente")
    }

    @Test func aCombinedGroupAnswerIsNotShownForOnePart() throws {
        let combined = try answered([("3", "(i) contínua (ii) crescente (iii) mínimo 0 (iv) [0, +∞[")])
        #expect(!QuestionSession.showsAlone("3(iii)", in: combined, groupLabels: romanGroup))
        #expect(QuestionSession.part("3(iii)", in: combined, groupLabels: romanGroup, allowsCombined: false) == nil)
        // A group answered as one part, freshly, still shows that part.
        #expect(QuestionSession.part("3(iii)", in: combined, groupLabels: romanGroup, allowsCombined: true) != nil)
    }

    @Test func theRequestNamesOnlyTheAskedLabelsAndTellsTheModelToIgnoreTheRest() {
        let message = ProblemPrompt.user(groupText: "1. Pergunta um.", labels: ["1"], figureNote: nil)
        #expect(message.contains("Use exactly these labels for the parts, one part each: 1"))
        #expect(message.contains("Answer only these"))
    }

    // MARK: A clicked part is solved alone (one call solved (i)–(iv) for a click on (i): $0.11)

    @Test func aClickedPartIsSolvedAloneWithTheGroupAsContext() {
        #expect(QuestionSession.solveLabels(clicked: "3(i)", partLabels: romanGroup) == ["3(i)"])
        #expect(QuestionSession.solveLabels(clicked: "2.2", partLabels: ["2.1", "2.2", "2.3"]) == ["2.2"])
        // A clicked statement still asks for its parts; "1" is not the statement of "10".
        #expect(QuestionSession.solveLabels(clicked: "3", partLabels: romanGroup) == romanGroup)
        #expect(QuestionSession.solveLabels(clicked: "1", partLabels: ["1", "10"]) == ["1"])
        #expect(QuestionSession.solveLabels(clicked: "4", partLabels: ["4"]) == ["4"])
        #expect(QuestionSession.solveLabels(clicked: "4", partLabels: ["4.1", "4.2"]) == ["4.1", "4.2"])
    }

    @Test func theSessionAsksOnlyForTheClickedPartButKeepsTheGroup() {
        let groupText = "3. Seja f(x) = x/(1+x^2).\n(i) Estude a continuidade.\n(ii) Estude a monotonia.\n(iii) Calcule os extremos.\n(iv) Indique o contradomínio."
        let question = ExamQuestion(
            label: "3(i)", group: "3", pageIndex: 0, labelBounds: .zero, bounds: .zero,
            text: "(i) Estude a continuidade.", groupText: groupText, groupLabels: romanGroup
        )
        let session = QuestionSession(question: question)
        #expect(session.partLabels == romanGroup)
        #expect(session.solveLabels == ["3(i)"])
        // The whole statement still goes along, marked as context, under its own saved key.
        #expect(session.requestText.hasPrefix(groupText))
        #expect(session.requestText.hasSuffix(QuestionSession.onlyPartNote("3(i)")))
        let message = ProblemPrompt.user(groupText: session.requestText, labels: session.solveLabels, figureNote: nil)
        #expect(message.contains("one part each: 3(i)."))
        #expect(message.contains("do not solve"))
    }

    @Test func aPartSolveHasASmallerBudgetAndCappedThinking() {
        #expect(ProblemPrompt.maxTokens(labels: ["3(i)"]) == 7000)
        #expect(ProblemPrompt.maxTokens(labels: ["3(i)", "3(ii)"]) == 16000)
        let cap = ProblemPrompt.reasoningCap
        // A model that must think: a solve's cap, else the old quarter of the budget.
        #expect(OpenRouterClient.reasoning(budget: nil, required: true, maxTokens: 16000, cap: cap)["max_tokens"] as? Int == cap)
        #expect(OpenRouterClient.reasoning(budget: nil, required: true, maxTokens: 16000)["max_tokens"] as? Int == 4000)
        #expect(OpenRouterClient.reasoning(budget: nil, required: true, maxTokens: 2000, cap: cap)["max_tokens"] as? Int == 1024)
        // A chosen budget stays within the cap; no budget leaves thinking off.
        #expect(OpenRouterClient.reasoning(budget: 8000, required: false, maxTokens: 7000, cap: cap)["max_tokens"] as? Int == cap)
        #expect(OpenRouterClient.reasoning(budget: 1500, required: false, maxTokens: 7000, cap: cap)["max_tokens"] as? Int == 1500)
        #expect(OpenRouterClient.reasoning(budget: nil, required: false, maxTokens: 7000, cap: cap)["enabled"] as? Bool == false)
    }

    @Test func aFlattenedFractionIsReadOnceFromThePicture() {
        let flattened = ProblemPrompt.user(groupText: "3. Seja f(x) =\narcsen x 1+x2", labels: ["3(i)"], figureNote: nil)
        #expect(flattened.contains(ProblemPrompt.flattenedFractionRule))
        #expect(flattened.contains("\\frac{\\arcsin x}{1+x^2}") && flattened.contains("\\arcsin\\frac{x}{1+x^2}"))
        let clean = ProblemPrompt.user(groupText: "2.1. Calcule o limite da função no ponto a.", labels: ["2.1"], figureNote: nil)
        #expect(!clean.contains(ProblemPrompt.flattenedFractionRule))
        // The transcription rule spells out both groupings, with explicit braces.
        #expect(QuestionTranscription.structureRule.contains("explicit braces"))
    }

    @Test func aCleanOnePageQuestionGoesWithoutItsPicture() {
        func question(_ groupText: String) -> ExamQuestion {
            ExamQuestion(
                label: "2.1", group: "2", pageIndex: 0, labelBounds: .zero, bounds: .zero,
                text: groupText, groupText: groupText, groupLabels: ["2.1"]
            )
        }
        let page = PDFPage()
        #expect(QuestionPages.textSuffices(for: question("2.1. Calcule o limite da função no ponto a."), pages: [page]))
        // The picture still goes when the text can't say it all.
        #expect(!QuestionPages.textSuffices(for: question("2.1. Observe a figura 1 e calcule a área."), pages: [page]))
        #expect(!QuestionPages.textSuffices(for: question("2.1. Seja f(x) =\narcsen x 1+x2"), pages: [page]))
        #expect(!QuestionPages.textSuffices(for: question("2.1. Calcule o limite da função no ponto a."), pages: [page, PDFPage()]))
    }
}
