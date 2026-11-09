import Foundation
import Testing
@testable import LearnLayer

/// The mascot's lesson on the 3D figure: beats that show it, what the controller makes of them,
/// and what the lesson is told about the figure.
@Suite @MainActor
struct LessonFigure3DTests {

    @Test func aBeatOnTheFigureRaisesItWithItsPart() throws {
        let json = #"""
        {"beats": [
          {"kind": "explain", "say": "O 1 kΩ e o 2 kΩ estão em série.", "show": [
            {"op": "highlight", "on": "figure3d", "label": "R2", "option": null, "quote": null, "box": null, "note": null, "step": null, "mistake": null, "why": null},
            {"op": "highlight", "step": 1}]},
          {"kind": "explain", "say": "Lê o valor no enunciado.", "show": [{"op": "circle", "label": "2 kΩ"}]}]}
        """#
        let lesson = try MascotLesson.decode(from: json).sanitized()
        #expect(lesson.beats.count == 2)
        #expect(lesson.beats[0].show.contains { $0.isOnFigure3D })
        let figure = try #require(LessonFigure3D(shows: lesson.beats[0].show))
        #expect(figure == LessonFigure3D(highlight: "R2"))
        #expect(LessonFigure3D(shows: lesson.beats[1].show) == nil)

        let controller = MascotController()
        #expect(!controller.figure3DFocus.isExplaining)
        controller.lessonFigure3D = figure
        #expect(controller.figure3DFocus.isExplaining)
        #expect(controller.figure3DFocus.hooks == Figure3DStepHooks(highlight: "R2", assembleUpTo: nil))
        controller.lessonFigure3D = nil
        #expect(!controller.figure3DFocus.isExplaining)
    }

    /// The lesson's JSON stays as long as before: the figure adds no field to every mark (round of 5 Nov,
    /// two extra fields cut DeepSeek off at its token cap and sent the lesson to Sonnet).
    @Test func theSchemaAddsNoFieldPerMark() throws {
        let schema = MascotLessonPrompt.schema
        let beats = try #require(schema["properties"] as? [String: Any])["beats"] as? [String: Any]
        let beat = try #require((beats?["items"] as? [String: Any])?["properties"] as? [String: Any])
        let show = try #require((beat["show"] as? [String: Any])?["items"] as? [String: Any])
        #expect((show["required"] as? [String])?.count == 10)
    }

    @Test func theLessonIsToldTheFiguresParts() throws {
        let circuit = try #require(Figure3DSpec(premade: PremadeFigure.sample(CircuitSpec.generic, #"""
        {"netlist": {"terminals": ["a", "b"], "components": [
          {"id": "R1", "kind": "resistor", "from": "a", "to": "m", "value": 1000},
          {"id": "R2", "kind": "resistor", "from": "m", "to": "b", "value": 2000}]}}
        """#)))
        let text = circuit.lessonDescription
        #expect(text.contains("R1: resistor 1 kΩ, a → m"))
        #expect(text.contains("Terminals: a, b"))
        let washer = try #require(Figure3DSpec(premade: PremadeFigure.sample(GenericSolid.premadeType,
            #"{"kind":"revolution","f":"x","g":"x^2","axis":"x","k":-1,"a":0,"b":1}"#)))
        #expect(washer.lessonDescription.contains("section (one cross-section halfway"))
        let message = MascotLessonPrompt.user(doubt: nil, question: "Q", options: [:], optionLetters: [], subject: nil,
                                              work: "Step 1", hasPicture: true, figure3D: text)
        #expect(message.contains("A 3D FIGURE of this question"))
        #expect(message.contains("\"on\": \"figure3d\""))
        #expect(!MascotLessonPrompt.user(doubt: nil, question: "Q", options: [:], optionLetters: [], subject: nil,
                                         work: "Step 1", hasPicture: true).contains("3D FIGURE"))
    }

    /// The volume lesson of 8 Nov raised the solid on three of seven beats: each part rises once,
    /// and a beat that would show again what was already shown leaves the figure in its place.
    @Test func theFigureRisesOnlyWhenItShowsSomethingNew() throws {
        let json = #"""
        {"beats": [
          {"kind": "explain", "say": "The curve is the top edge.", "show": [{"op": "highlight", "on": "figure3d", "label": "curve"}]},
          {"kind": "explain", "say": "Each strip becomes a disc.", "show": [{"op": "highlight", "on": "figure3d", "label": "section"}]},
          {"kind": "explain", "say": "Again, the disc.", "show": [{"op": "highlight", "on": "figure3d", "label": "section"}]},
          {"kind": "explain", "say": "The area is pi x.", "show": [{"op": "highlight", "step": 2}]},
          {"kind": "explain", "say": "Add the discs.", "show": [{"op": "highlight", "on": "figure3d", "label": "surface"}]},
          {"kind": "explain", "say": "The curve again.", "show": [{"op": "highlight", "on": "figure3d", "label": "curve"}]}]}
        """#
        let beats = try MascotLesson.decode(from: json).sanitized().beats
        let picker = LessonFigurePicker(plan: [], partIDs: ["curve", "section", "surface"])
        let raised = beats.map { picker.figure(for: $0, step: nil)?.start.highlight }
        #expect(raised == ["curve", "section", nil, nil, "surface", nil])
    }

    @Test func aCircuitReductionStillRisesOnEachStepThatJoinsParts() throws {
        let json = #"{"beats": [{"kind": "explain", "say": "R1 and R2 are in series.", "show": [{"op": "highlight", "step": 1}]}]}"#
        let beat = try #require(MascotLesson.decode(from: json).sanitized().beats.first)
        let picker = LessonFigurePicker(plan: ["R1,R2", "R1,R2", "R1,R2,R3"], partIDs: ["R1", "R2", "R3"])
        #expect(picker.figure(for: beat, step: 0)?.end == LessonFigure3D(highlight: "R1,R2"))
        #expect(picker.figure(for: beat, step: 0) == nil)
        #expect(picker.figure(for: beat, step: 1) == nil)
        #expect(picker.figure(for: beat, step: 2)?.start == LessonFigure3D(highlight: "R1,R2,R3", join: "R1,R2"))
    }

    @Test func theLessonIsAskedForAFewFigureBeatsOnly() {
        let message = MascotLessonPrompt.user(doubt: nil, question: "Q", options: [:], optionLetters: [], subject: nil,
                                              work: "Step 1", hasPicture: false, figure3D: "Parts: curve, section")
        #expect(message.contains("usually 2 or 3 beats"))
        #expect(!message.contains("about half of the beats"))
    }
}
