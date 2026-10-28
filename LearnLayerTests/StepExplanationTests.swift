import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// Each step is explained, not read back: the model's own spoken "say", the key words it
/// highlights in the question and the spot it focuses in the crop.
@Suite @MainActor
struct StepExplanationTests {
    private let statement = "Um carro parte do repouso com v0 = 12 m/s e acelera com a = 2 m/s² durante t = 5 s."

    private func decode(_ cards: String) throws -> ProblemSolution {
        let json = #"{"subject":"Física","parts":[{"label":"1","asks":"v?","hint":"h","steps":[],"answer":"22 m/s","uses":[],"cards":"# + cards + #"}]}"#
        return try JSONDecoder().decode(ProblemSolution.self, from: Data(json.utf8))
    }

    // MARK: Schema

    @Test func theCardsSchemaAsksForSayHighlightAndFocus() throws {
        let part = try #require(((ProblemPrompt.schema["properties"] as? [String: Any])?["parts"] as? [String: Any])?["items"] as? [String: Any])
        let cards = try #require((part["properties"] as? [String: Any])?["cards"] as? [String: Any])
        let card = try #require(cards["items"] as? [String: Any])
        let required = try #require(card["required"] as? [String])
        for key in ["say", "highlight", "focus"] { #expect(required.contains(key)) }
        let system = ProblemPrompt.system(language: "Portuguese")
        #expect(system.contains("\"say\""))
        #expect(system.contains("never repeat \"title\""))
        #expect(system.contains("\"highlight\""))
        #expect(system.contains("\"focus\""))
        // A step that reads from a figure must point at it; values printed there are not "quotes".
        #expect(system.contains("MUST have a \"focus\""))
        #expect(system.contains("do not recite the procedure"))
    }

    @Test func aCropStartingWithASubItemIsThatSubItem() {
        func label(_ text: String) -> String {
            ExamQuestion(screen: ScreenQuestion(text: text, frame: .zero, appName: "Test", bundleID: nil, hasImage: true, method: "region")).label
        }
        #expect(label("8.2. Qual dos diagramas seguintes") == "8.2")
        #expect(label("4.1) Qual das equações") == "4.1")
        #expect(label("4. Na Figura 2, está representado") == "4")
        #expect(label("Questão 3 – Escolha a afirmação") == "3")
    }

    @Test func theSpokenLanguageFollowsTheRequest() {
        #expect(ProblemPrompt.system(language: "English").contains("2–3 short spoken sentences in English"))
        #expect(ProblemPrompt.system(language: "Portuguese").contains("in Portuguese"))
    }

    // MARK: Decoding

    @Test func sayHighlightAndFocusDecode() throws {
        let part = try #require(decode(#"""
        [{"title":"Dados","say":"Repara que parte do repouso.","highlight":["do repouso"],
          "focus":{"x":0.1,"y":0.2,"w":0.3,"h":0.1,"mark":"circle","note":"v₀","on":"question"}}]
        """#).parts.first)
        let card = try #require(part.cards?.first)
        #expect(card.say == "Repara que parte do repouso.")
        #expect(card.highlight == ["do repouso"])
        #expect(card.focus == .init(x: 0.1, y: 0.2, w: 0.3, h: 0.1, mark: "circle", note: "v₀", on: "question"))
    }

    @Test func oldAnswersWithoutTheNewFieldsStillDecode() throws {
        let card = try #require(decode(#"[{"title":"Lei","latex":"v=v_0+at"}]"#).parts.first?.cards?.first)
        #expect(card.say == nil && card.highlight == nil && card.focus == nil)
    }

    @Test func aMangledFocusIsDroppedNotTheCard() throws {
        let card = try #require(decode(#"[{"title":"Lei","say":"Porque sim.","focus":{"x":"left"}}]"#).parts.first?.cards?.first)
        #expect(card.focus == nil)
        #expect(card.say == "Porque sim.")
    }

    // MARK: Underlines

    @Test func highlightedWordsAreUnderlinedAlongsideTheData() throws {
        let part = try #require(decode(#"""
        [{"title":"Dados","quotes":["v0 = 12 m/s"],"highlight":["do repouso","v0 = 12 m/s","inventado"]}]
        """#).parts.first)
        #expect(part.stepQuotes == [["v0 = 12 m/s"]])
        #expect(part.stepMarks == [["v0 = 12 m/s", "do repouso", "inventado"]])
        let colors = StatementQuotes.palette(steps: part.stepMarks, statement: statement)
        let marks = StatementQuotes.underlines(steps: part.stepMarks, step: 0, statement: statement, colors: colors)
        #expect(marks.map(\.quote) == ["v0 = 12 m/s", "do repouso"], "a word the statement does not hold is dropped")
    }

    // MARK: Focus geometry

    @Test func theFocusBoxIsKeptInsideTheCropAndNeverTooSmall() throws {
        let size = CGSize(width: 400, height: 200)
        let tiny = try #require(StepFocusGeometry.rect(.init(x: 0.5, y: 0.5, w: 0, h: 0, mark: nil, note: nil, on: nil), in: size))
        #expect(tiny.width >= 400 * StepFocusGeometry.minimumShare - 0.001)
        #expect(tiny.height >= 200 * StepFocusGeometry.minimumShare - 0.001)
        let edge = try #require(StepFocusGeometry.rect(.init(x: 0.9, y: 0.95, w: 0.5, h: 0.5, mark: nil, note: nil, on: nil), in: size))
        #expect(CGRect(origin: .zero, size: size).contains(edge))
        #expect(StepFocusGeometry.rect(.init(x: 1.4, y: 0.2, w: 0.1, h: 0.1, mark: nil, note: nil, on: nil), in: size) == nil)
        #expect(StepFocusGeometry.rect(.init(x: .nan, y: 0.2, w: 0.1, h: 0.1, mark: nil, note: nil, on: nil), in: size) == nil)
    }

    @Test func theZoomGrowsASmallSpotButStaysInsideTheCrop() {
        let size = CGSize(width: 400, height: 200)
        let small = CGRect(x: 100, y: 50, width: 60, height: 30)
        let zoom = StepFocusGeometry.zoom(for: small, in: size)
        #expect(zoom > 1.5 && zoom <= StepFocusGeometry.maximumZoom)
        let whole = StepFocusGeometry.scaled(CGRect(origin: .zero, size: size), by: StepFocusGeometry.zoom(for: CGRect(origin: .zero, size: size), in: size))
        #expect(whole.width <= size.width)
        let scaled = StepFocusGeometry.scaled(small, by: 2)
        #expect(scaled.midX == small.midX && scaled.midY == small.midY && scaled.width == 120)
    }

    // MARK: Speech

    #if DEBUG
    private func session(_ cards: String) throws -> QuestionSession {
        let solution = try decode(cards)
        let session = QuestionSession(question: ExamQuestion(
            label: "1", group: "1", pageIndex: 0, labelBounds: .zero, bounds: .zero, text: statement, groupText: statement
        ))
        session.debugShow(solution)
        session.debugOpen(.solution)
        return session
    }

    @Test func theMascotSaysTheExplanationNotTheWrittenStep() throws {
        let session = try session(#"""
        [{"title":"Dados","note":"Os dados do enunciado.","latex":"","quotes":["v0 = 12 m/s"],
          "say":"Parte do repouso, por isso começa parado e só a aceleração o faz ganhar velocidade."},
         {"title":"Velocidade","note":"Somar.","latex":"v = 12 + 2 \\cdot 5 = 22","quotes":["t = 5 s"]}]
        """#)
        let said = try #require(session.spokenStepText(0))
        #expect(said.hasPrefix("Parte do repouso"))
        #expect(!said.contains("Os dados do enunciado"))
        #expect(session.narratedStep(0, pointer: true) == said, "an explanation needs no cue before it")
        // A step with no `say` (an older answer) is read from its card, with its cue.
        #expect(session.spokenStepText(1) == "Velocidade. Somar.")
        #expect(session.narratedStep(1, pointer: false)?.contains("t = 5 s") == true)
    }

    @Test func aBlankSayFallsBackToTheCard() throws {
        let session = try session(#"[{"title":"Dados","note":"Os dados.","say":"   "}]"#)
        #expect(session.spokenStepText(0) == "Dados. Os dados.")
        #expect(!session.hasSpokenExplanation(0))
    }
    #endif
}
