import Foundation
import Testing
@testable import LearnLayer

/// The complex plane labels the plotted number with its coordinates and guides to the axes.
@Suite @MainActor
struct ComplexPlaneLabelTests {

    @Test func theComplexPlaneLabelsTheNumberWithItsCoordinatesAndDrawsGuidesToTheAxes() throws {
        let json = #"""
        {"kind": "complexPlane", "points": [{"x": 1, "y": 2, "text": "z", "answer": false}, {"x": -3, "y": 4, "text": "z²", "answer": true}], "radius": null}
        """#
        let template = try JSONDecoder().decode(IllustrationTemplate.self, from: Data(json.utf8))
        let built = template.compile(language: "Portuguese (Portugal)")
        let points = built.elements.filter { $0.kind == .point }
        #expect(points.count == 2)
        #expect(points.compactMap(\.text).contains("z (1; 2)"))
        #expect(points.compactMap(\.text).contains("z² (−3; 4)"))
        // Two dashed guides for each point (to the real and to the imaginary axis).
        let guides = built.elements.filter { $0.kind == .line && $0.dashed == true }
        #expect(guides.count == 4)
        // The answer's guides appear with the answer.
        #expect(guides.filter { $0.visible == "revealed" }.count == 2)
        let answer = try #require(points.first { $0.text == "z² (−3; 4)" })
        #expect(answer.visible == "revealed")
    }

    @Test func aNumberOnAnAxisHasOnlyOneGuideAndNamelessPointsGetCoordinates() throws {
        let json = #"{"kind": "complexPlane", "points": [{"x": 0, "y": 3, "text": null, "answer": false}], "radius": null}"#
        let template = try JSONDecoder().decode(IllustrationTemplate.self, from: Data(json.utf8))
        let built = template.compile(language: "English")
        #expect(built.elements.filter { $0.kind == .line && $0.dashed == true }.count == 1)
        #expect(built.elements.first { $0.kind == .point }?.text == "(0, 3)")
    }

    @Test func theComplexPlaneIsToldToIncludeTheDerivedNumber() {
        #expect(IllustrationPrompt.system(language: "English").contains("z²"))
    }
}
