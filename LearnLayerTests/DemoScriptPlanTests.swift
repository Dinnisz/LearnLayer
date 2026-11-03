//
//  DemoScriptPlanTests.swift
//  LearnLayerTests
//

#if DEBUG
import Testing
@testable import LearnLayer

struct DemoScriptPlanTests {
    @Test func modeAndMenu() {
        let plan = DemoScriptPlan.parse(["LearnLayer", "-demoScript", "-demoMode", "solution", "-demoMenuSeconds", "3"])
        #expect(plan.mode == "solution")
        #expect(plan.menuSeconds == 3)
        #expect(DemoScriptPlan.parse(["-demoMode", "bogus"]).mode == "hint")
    }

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

    @Test func demoLanguageMapsToTheSettingsValue() {
        #expect(DemoScriptPlan.parse(["-demoLanguage", "en"]).languageSetting == "en")
        #expect(DemoScriptPlan.parse(["-demoLanguage", "pt"]).languageSetting == "pt-PT")
        #expect(DemoScriptPlan.parse(["-demoLanguage", "fr"]).languageSetting == nil)
        #expect(DemoScriptPlan.parse([]).languageSetting == nil)
        #expect(TutorLanguage.resolve(setting: "en", preferred: ["pt-PT"]) == .en)
        #expect(TutorLanguage.resolve(setting: "pt-PT", preferred: ["en-US"]) == .pt)
    }

    @Test func parsesOpenDelay() {
        #expect(DemoScriptPlan.parse(["-demoOpenDelay", "2.5"]).openDelay == 2.5)
        #expect(DemoScriptPlan.parse([]).openDelay == 0)
        #expect(DemoScriptPlan.parse(["-demoOpenDelay", "-1"]).openDelay == 0)
    }
}
#endif
