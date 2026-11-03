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

    // MARK: Lens

    @Test func theLensIsCentredOnItsTargetAndCoversItWhole() {
        let target = CGRect(x: 200, y: 100, width: 120, height: 20)
        let stage = CGRect(x: 0, y: 0, width: 1000, height: 600)
        let lens = StepFocusGeometry.lens(for: target, scale: 1.7, in: stage)
        #expect(abs(lens.midX - target.midX) < 0.001 && abs(lens.midY - target.midY) < 0.001)
        #expect(lens.contains(target))
        let pad = StepFocusGeometry.lensPadding
        #expect(abs(lens.width - (target.width + 2 * pad.width) * 1.7) < 0.001)
        #expect(abs(lens.height - (target.height + 2 * pad.height) * 1.7) < 0.001)
        // With no stage it is simply centred.
        let free = StepFocusGeometry.lens(for: target, scale: 2, in: .null)
        #expect(abs(free.midX - target.midX) < 0.001 && abs(free.midY - target.midY) < 0.001)
    }

    @Test func aLensNearAnEdgeIsMovedInsideTheStageNotCut() {
        let stage = CGRect(x: 12, y: 12, width: 800, height: 500)
        // "the local maxima and…" at the stage's left edge, and a spot at its bottom-right corner.
        for target in [CGRect(x: 0, y: 20, width: 260, height: 18), CGRect(x: 760, y: 480, width: 60, height: 30)] {
            let lens = StepFocusGeometry.lens(for: target, scale: 2.4, in: stage)
            #expect(stage.contains(lens), "the lens is never clipped by the stage")
            #expect(lens.width > target.width && lens.height > target.height, "and keeps its size")
        }
        // Larger than the stage: shrunk to it, still inside.
        let huge = StepFocusGeometry.lens(for: CGRect(x: 100, y: 100, width: 600, height: 300), scale: 2.4, in: stage)
        #expect(stage.contains(huge))
    }

    @Test func theZoomAnchorCarriesTheTargetToTheLensCentre() {
        let target = CGRect(x: 10, y: 30, width: 200, height: 20)
        for scale: CGFloat in [1.7, 2.4] {
            let stage = CGRect(x: 40, y: 0, width: 700, height: 400)
            let lens = StepFocusGeometry.lens(for: target, scale: scale, in: stage)
            let p = StepFocusGeometry.zoomAnchor(target: target, lens: lens, scale: scale)
            // scaleEffect about p moves a point x to p + scale * (x - p).
            let mapped = CGPoint(x: p.x + scale * (target.midX - p.x), y: p.y + scale * (target.midY - p.y))
            #expect(abs(mapped.x - lens.midX) < 0.001 && abs(mapped.y - lens.midY) < 0.001)
        }
        // An unmoved lens magnifies about the target's own centre.
        let centred = StepFocusGeometry.lens(for: target, scale: 2, in: .null)
        let p = StepFocusGeometry.zoomAnchor(target: target, lens: centred, scale: 2)
        #expect(abs(p.x - target.midX) < 0.001 && abs(p.y - target.midY) < 0.001)
    }

    @Test func aFocusChipNeverLandsOnTheLens() {
        // A small figure crop with a lens round its minimum that spills past the crop on every side
        // but the top: before, the chip sat just above the scaled spot and on the lens' top edge.
        let crop = CGRect(x: 110, y: 110, width: 345, height: 250)
        let spot = CGRect(x: 260, y: 270, width: 70, height: 50)
        let lens = StepFocusGeometry.lens(for: spot, scale: 2.4, in: CGRect(x: 0, y: 0, width: 1400, height: 900))
        let note = "minimum near x = 3"
        for region in [lens, spot] {
            let place = StepFocusMarks.placement(note: note, arrow: false, region: region, bounds: crop, avoiding: lens)
            #expect(!place.box.isNull)
            #expect(!place.box.intersects(lens), "the chip is clear of the lens")
        }
        // Without a lens the old choice stands: under the spot when the room is free.
        let plain = StepFocusMarks.placement(note: note, arrow: false, region: spot, bounds: CGRect(x: 0, y: 0, width: 800, height: 600))
        #expect(plain.side == .below)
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
