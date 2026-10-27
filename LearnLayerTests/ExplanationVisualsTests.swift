import CoreGraphics
import Foundation
import Testing
@testable import LearnLayer

/// The mascot expands one step when asked, points where the plan says, adds visual
/// information to what it says, and does not just read the question back.
@Suite @MainActor
struct ExplanationVisualsTests {
    // MARK: Asking for one step

    @Test(arguments: [
        ("explica o ponto 1", 1), ("explica-me o passo 2", 2), ("não percebi o passo dois", 2),
        ("explain step 3", 3), ("o segundo passo", 2), ("Explica o 3.º passo", 3),
        ("second step please", 2), ("Passo nº 4", 4), ("o ponto três", 3),
    ])
    func aStepIsRecognisedFromTheWords(text: String, number: Int) {
        #expect(StepRequest.parse(text) == .number(number))
    }

    @Test func theLastStepIsRecognised() {
        #expect(StepRequest.parse("explica o último passo") == .last)
        #expect(StepRequest.parse("explain the last step") == .last)
    }

    @Test(arguments: ["explica passo a passo", "explain it step by step", "o que é a aceleração", "um passo de cada vez", ""])
    func wordsThatAreNotARequestForAStepAreIgnored(text: String) {
        #expect(StepRequest.parse(text) == nil)
    }

    @Test func aStepOutsideTheSolutionIsNotFound() {
        #expect(StepRequest.number(3).index(count: 4) == 2)
        #expect(StepRequest.number(5).index(count: 4) == nil)
        #expect(StepRequest.number(0).index(count: 4) == nil)
        #expect(StepRequest.last.index(count: 4) == 3)
        #expect(StepRequest.last.index(count: 0) == nil)
        #expect(StepRequest.number(1).index(count: 0) == nil)
    }

    @Test func theStepDirectiveExpandsOnlyThatStep() {
        let note = VoiceTutorDirective.stepDetail(number: 2, total: 5, text: "Isolar t", hasFigure: true)
        #expect(note.contains("step 2 of 5"))
        #expect(note.contains("ONLY that step"))
        #expect(note.contains("Isolar t"))
        #expect(note.contains("\"label\""))
        let without = VoiceTutorDirective.stepDetail(number: 1, total: 3, text: "x", hasFigure: false)
        #expect(without.contains("No figure is on screen"))
    }

    @Test func theDirectiveReachesTheUserMessageAndOnlyThere() {
        let note = VoiceTutorDirective.stepDetail(number: 1, total: 3, text: "Isolar t", hasFigure: false)
        let request = VoiceTutorPrompt.request(
            transcript: "explica o ponto 1", question: "F = ma", page: "", subject: nil, language: "pt-PT", directive: note
        )
        #expect(request.user.hasSuffix(note))
        #expect(!request.system.contains("Isolar t"))
        let plain = VoiceTutorPrompt.user(transcript: "explica", question: "F = ma", page: "", subject: nil)
        #expect(!plain.contains("Step to expand"))
    }

    // MARK: Pointing

    @Test func thePlanPointerBecomesAnInstructionOnlyWhenOn() {
        var plan = ExplanationPlanner.plan(PlannerInput(question: "q", kind: .exercise, adaptationsEnabled: false))
        #expect(VoiceTutorDirective.pointing(plan, hasFigure: true) == nil)
        plan.pointer = true
        #expect(VoiceTutorDirective.pointing(plan, hasFigure: true)?.contains("graph or figure first") == true)
        #expect(VoiceTutorDirective.pointing(plan, hasFigure: false)?.contains("labelled \"point\"") == true)
        #expect(VoiceTutorDirective.pointing(nil, hasFigure: true) == nil)
    }

    @Test func aVisualStudentGetsThePointerOn() {
        let plan = ExplanationPlanner.plan(PlannerInput(question: "q", kind: .exercise, visual: .more))
        #expect(plan.pointer)
        #expect(plan.voiceStyle == "pointing")
    }

    @Test func combiningNotesDropsTheEmptyOnes() {
        #expect(VoiceTutorDirective.combine([nil, ""]) == nil)
        #expect(VoiceTutorDirective.combine(["a", nil, "b"]) == "a\n\nb")
    }

    // MARK: What the mascot says

    @Test func theNarrationPointsAtTheFigureForAVisualPlan() {
        let said = MascotGuide.narration(step: "Isolamos t.", quotes: ["12 m/s"], hasFigure: true, pointer: true)
        #expect(said == "Olha para a figura. Isolamos t.")
    }

    @Test func theNarrationPointsAtTheDataOtherwise() {
        let said = MascotGuide.narration(step: "Isolamos t.", quotes: ["12 m/s", "3 s", "9 kg"], hasFigure: true, pointer: false)
        #expect(said == "Repara em «12 m/s» e «3 s». Isolamos t.")
        let figureless = MascotGuide.narration(step: "Isolamos t.", quotes: ["12 m/s"], hasFigure: false, pointer: true)
        #expect(figureless.hasPrefix("Repara em «12 m/s»."))
    }

    @Test func theNarrationNeverBecomesJustACue() {
        #expect(MascotGuide.narration(step: "Isolamos t.", quotes: [], hasFigure: false, pointer: false) == "Isolamos t.")
        #expect(MascotGuide.narration(step: " ", quotes: [], hasFigure: true, pointer: true) == "Olha para a figura.")
        let long = String(repeating: "x", count: 60)
        #expect(MascotGuide.narration(step: "Passo.", quotes: [long], hasFigure: false, pointer: false) == "Passo.")
    }

    @Test func aFigureIsPointedAtAsAWholeWhenTheStepAddsNothingOfItsOwn() throws {
        let compiled = CompiledIllustration(try JSONDecoder().decode(Illustration.self, from: Data(#"""
        {"title":"t","width":10,"height":6,"elements":[{"kind":"line","x":"0","y":"0","x2":"10","y2":"0"}]}
        """#.utf8)))
        #expect(FigureFocusRegion.region(of: compiled, step: 0) == nil)
        let whole = try #require(FigureFocusRegion.region(of: compiled, step: 0, wholeFigureFallback: true))
        #expect(whole == CGRect(x: 0, y: 0, width: 10, height: 6))
        // Shown as it is, not magnified.
        let canvas = CGSize(width: 200, height: 120)
        #expect(FigureFocusGeometry.zoom(on: CGRect(origin: .zero, size: canvas), in: canvas).isIdentity)
    }

    @Test func theMascotForgetsThePointerWhenTheStageCloses() {
        let controller = MascotController()
        controller.prefersFigure = true
        controller.releaseContentAnchor()
        #expect(!controller.prefersFigure)
    }

    @Test func aSmallDetailIsMagnifiedMoreThanBefore() {
        let canvas = CGSize(width: 400, height: 240)
        let zoom = FigureFocusGeometry.zoom(on: CGRect(x: 180, y: 100, width: 20, height: 12), in: canvas)
        #expect(zoom.scale > 1.6)
        #expect(zoom.scale <= FigureFocusGeometry.maximumZoom + 1e-9)
    }

    // MARK: Drawing

    @Test func aPlotPointCarriesItsLabel() throws {
        let json: [String: Any] = [
            "op": "plot", "expression": "x^2", "variable": "x", "xMin": -2, "xMax": 2, "point": 1, "label": "aqui v = 0",
        ]
        let command = try #require(VoiceDrawingCommand(json: json))
        #expect(command.label == "aqui v = 0")
        #expect(command.point == 1)
    }

    @Test func aLabelWithoutAPointOrOnAnotherMarkIsDropped() throws {
        let noPoint = try #require(VoiceDrawingCommand(json: ["op": "plot", "expression": "x", "label": "x"]))
        #expect(noPoint.label == nil)
        let circle = try #require(VoiceDrawingCommand(json: ["op": "circle", "term": "a", "label": "x"]))
        #expect(circle.label == nil)
        let long = try #require(VoiceDrawingCommand(json: [
            "op": "plot", "expression": "x", "point": 0, "label": String(repeating: "m", count: 90),
        ]))
        #expect(long.label?.count == 40)
    }

    @Test func theSchemaAndPromptAskForAnnotationsAndDetail() throws {
        let items = try #require(((VoiceTutorPrompt.schema["properties"] as? [String: Any])?["drawing"] as? [String: Any])?["items"] as? [String: Any])
        #expect((items["required"] as? [String])?.contains("label") == true)
        #expect((items["properties"] as? [String: Any])?["label"] != nil)
        let system = VoiceTutorPrompt.system(language: "Portuguese")
        #expect(system.contains("Do not just read the question back"))
        #expect(system.contains("Step to expand"))
    }
}
