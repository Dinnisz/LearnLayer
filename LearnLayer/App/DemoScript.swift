//
//  DemoScript.swift
//  LearnLayer
//

#if DEBUG
import AppKit
import SwiftUI

/// What `-demoScript` was asked to do, read from the launch arguments.
struct DemoScriptPlan: Equatable {
    var startDelay: Double = 2
    var stepSeconds: Double = 4
    /// Click the mascot after this many steps are on screen; nil = after the last one.
    var speakAfterStep: Int?
    var language: String?
    /// Extra seconds the "What do you want to do?" menu stays before choosing.
    var menuSeconds: Double = 0
    /// `hint` (steps one by one) or `solution` (every step at once).
    var mode: String = "hint"
    /// Seconds the plain PDF page stays before the question opens.
    var openDelay: Double = 0

    /// The Settings › Language value `-demoLanguage` stands for ("en", "pt-PT"); nil when not given.
    var languageSetting: String? {
        switch language {
        case "en": return "en"
        case "pt": return "pt-PT"
        default: return nil
        }
    }

    static func parse(_ arguments: [String]) -> DemoScriptPlan {
        func value(_ flag: String) -> String? {
            guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
            return arguments[index + 1]
        }
        var plan = DemoScriptPlan()
        if let seconds = value("-demoStepSeconds").flatMap(Double.init), seconds >= 0 { plan.stepSeconds = seconds }
        if let step = value("-demoSpeakAfterStep").flatMap(Int.init), step >= 0 { plan.speakAfterStep = step }
        if let seconds = value("-demoMenuSeconds").flatMap(Double.init), seconds >= 0 { plan.menuSeconds = seconds }
        if let seconds = value("-demoOpenDelay").flatMap(Double.init), seconds >= 0 { plan.openDelay = seconds }
        if let mode = value("-demoMode"), ["hint", "solution"].contains(mode) { plan.mode = mode }
        if let language = value("-demoLanguage"), ["en", "pt"].contains(language) { plan.language = language }
        return plan
    }
}

/// Scripted run for screen recording. Launch with `-openQuestion <paper> <label> -demoScript`.
/// No synthetic events: it calls what the "next step" control and a click on the mascot call.
/// Steps come in every `-demoStepSeconds` (default 4), the mascot speaks after step
/// `-demoSpeakAfterStep` (default: the last), then the window stays open.
enum DemoScript {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-demoScript") }

    @MainActor
    static func runIfRequested(reader: ReaderModel, voice: VoiceTutorSession) async {
        guard isRequested else { return }
        await OpenQuestionLaunch.waitUntilFinished()
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-costCap"), index + 1 < arguments.count {
            OpenRouterClient.costCap = Double(arguments[index + 1])
        }
        let plan = DemoScriptPlan.parse(arguments)
        if let setting = plan.languageSetting {
            // Settings › Language for this run, so the narration voice and the written language agree.
            UserDefaults.standard.set(setting, forKey: TutorLanguage.settingKey)
            print("demoScript: language set to \(setting)")
        }
        guard let session = reader.question?.session as? QuestionSession else {
            fputs("demoScript: no open question (use -openQuestion <paper> <label>)\n", stderr)
            return
        }
        try? await Task.sleep(for: .seconds(plan.startDelay))

        // The same entry as "Give me a hint", then the → control, step by step.
        try? await Task.sleep(for: .seconds(plan.menuSeconds))
        if session.mode == nil { session.choose(plan.mode == "solution" ? .solution : .hint) }
        if plan.mode == "solution" {
            // Every step is already on screen; let it settle, then the mascot walks them.
            try? await Task.sleep(for: .seconds(plan.stepSeconds))
        }
        let total = session.totalSteps
        let speakAfter = min(plan.speakAfterStep ?? total, total)
        var spoke = false
        func speak() async {
            spoke = true
            let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            // Same call as a click on the mascot (QuestionOverlay).
            let started = session.mascotClicked(reduceMotion: reduceMotion) { [weak voice, weak session] step in
                guard let text = session?.spokenStepText(step) else { return }
                await voice?.narrate(text)
            }
            guard started else { return }
            for _ in 0..<6000 where session.isGuiding {
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        if speakAfter == 0 { await speak() }
        while plan.mode != "solution", session.currentStep < total {
            session.nextStep()
            try? await Task.sleep(for: .seconds(plan.stepSeconds))
            if !spoke, session.currentStep >= speakAfter { await speak() }
        }
        if !spoke { await speak() }
        print("demoScript: done")
        fflush(stdout)
    }
}
#endif
