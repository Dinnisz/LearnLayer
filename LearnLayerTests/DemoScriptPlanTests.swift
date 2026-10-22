//
//  DemoScriptPlanTests.swift
//  LearnLayerTests
//

#if DEBUG
import Testing
@testable import LearnLayer

struct DemoScriptPlanTests {
    @Test func defaults() {
        let plan = DemoScriptPlan.parse(["LearnLayer", "-demoScript"])
        #expect(plan.stepSeconds == 4)
        #expect(plan.startDelay == 2)
        #expect(plan.speakAfterStep == nil)
        #expect(plan.language == nil)
    }

    @Test func readsValuesAndIgnoresBadOnes() {
        let plan = DemoScriptPlan.parse(["x", "-demoStepSeconds", "1.5", "-demoSpeakAfterStep", "2", "-demoLanguage", "pt"])
        #expect(plan.stepSeconds == 1.5)
        #expect(plan.speakAfterStep == 2)
        #expect(plan.language == "pt")
        let bad = DemoScriptPlan.parse(["x", "-demoStepSeconds", "abc", "-demoLanguage", "fr", "-demoSpeakAfterStep"])
        #expect(bad == DemoScriptPlan())
    }
}
#endif
