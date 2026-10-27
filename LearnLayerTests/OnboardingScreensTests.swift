import Foundation
import SwiftUI
import Testing
@testable import LearnLayer

@Suite @MainActor
struct OnboardingScreensTests {
    private func freshDefaults() -> UserDefaults {
        let name = "onboarding-screens-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func catalogStrings() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(json?["strings"] as? [String: Any])
    }

    private func portuguese(_ entry: Any?) -> String? {
        let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any]
        let pt = localizations?["pt-PT"] as? [String: Any]
        return (pt?["stringUnit"] as? [String: Any])?["value"] as? String
    }

    // MARK: Step mapping

    @Test func dotsMarkTheCurrentStepAndThePastOnes() {
        var state = OnboardingState.fresh()
        state = OnboardingFlow.reduce(state, .next).0
        state = OnboardingFlow.reduce(state, .next).0
        let dots = OnboardingPresentation.dots(state)
        #expect(dots.count == 9)
        #expect(dots.map(\.isCurrent) == [false, false, true, false, false, false, false, false, false])
        #expect(dots.filter(\.isPast).count == 2)
        let position = OnboardingPresentation.position(state)
        #expect(position.index == 3 && position.total == 9)
    }

    @Test func backSkipAndPrimaryFollowTheStep() {
        let first = OnboardingState.fresh()
        #expect(!OnboardingPresentation.canGoBack(first))
        #expect(OnboardingPresentation.skipEndsFlow(first))
        var middle = first
        middle.current = .talk
        #expect(OnboardingPresentation.canGoBack(middle))
        #expect(!OnboardingPresentation.skipEndsFlow(middle))
        #expect(OnboardingPresentation.canSkip(middle))
        var last = first
        last.current = .done
        #expect(!OnboardingPresentation.canSkip(last))
        #expect(OnboardingPresentation.hasNotNow(.mic))
        #expect(!OnboardingPresentation.hasNotNow(.talk))
    }

    @Test func debugArgumentsPickAStepOrReset() {
        #expect(OnboardingPresentation.debugStep(arguments: ["app", "-onboardingStep", "look"]) == .look)
        #expect(OnboardingPresentation.debugStep(arguments: ["app", "-onboardingStep", "nope"]) == nil)
        #expect(OnboardingPresentation.debugStep(arguments: ["app", "-onboardingStep"]) == nil)
        #expect(OnboardingPresentation.debugReset(arguments: ["app", "-onboardingReset"]))
        #expect(!OnboardingPresentation.debugReset(arguments: ["app"]))
    }

    @Test func portugueseOfAnyRegionStartsInEuropeanPortuguese() {
        #expect(OnboardingPresentation.initialLanguage(preferred: ["pt-BR", "en"]) == .pt)
        #expect(OnboardingPresentation.initialLanguage(preferred: ["pt"]) == .pt)
        #expect(OnboardingPresentation.initialLanguage(preferred: ["en-GB"]) == .en)
        #expect(OnboardingPresentation.initialLanguage(preferred: []) == .en)
        #expect(OnboardingPresentation.locale(for: .pt).identifier.hasPrefix("pt"))
        #expect(OnboardingPresentation.preference(for: .pt) == .portuguese)
    }

    @Test func modelSavesChoicesAsTheyAreMade() {
        let defaults = freshDefaults()
        let coordinator = OnboardingCoordinator(store: OnboardingStore(defaults: defaults), actions: .init(requestPermission: { _ in }, relaunch: {}))
        let model = OnboardingModel(coordinator: coordinator, defaults: defaults, language: .en)
        model.name = "Rita"
        model.attribution = "Friend"
        model.color = .teal
        model.choose(plan: "free")
        #expect(defaults.string(forKey: OnboardingModel.nameKey) == "Rita")
        #expect(defaults.string(forKey: OnboardingModel.attributionKey) == "Friend")
        #expect(defaults.string(forKey: OnboardingModel.planKey) == "free")
        #expect(MascotColor.stored(in: defaults) == .teal)
        // The first step's Skip asks before ending the flow; a later one just skips.
        model.skip()
        #expect(model.isConfirmingSkipAll)
        #expect(model.step == .welcome)
        model.isConfirmingSkipAll = false
        model.next()
        model.skip()
        #expect(model.step == .mic)
        #expect(model.state.status(.language) == .skipped)
        #expect(model.state.status(.mic) == .pending)
        #expect(model.state.status(.welcome) == .done)
    }

    // MARK: Talk key

    @Test func chordIsControlPlusOptionOnly() {
        #expect(TalkChord.isHeld(control: true, option: true, command: false, shift: false))
        #expect(!TalkChord.isHeld(control: false, option: true, command: false, shift: false))
        #expect(!TalkChord.isHeld(control: true, option: false, command: false, shift: false))
        #expect(!TalkChord.isHeld(control: true, option: true, command: true, shift: false))
        #expect(!TalkChord.isHeld(control: true, option: true, command: false, shift: true))
        #expect(TalkChord.isHeld([.maskControl, .maskAlternate]))
        #expect(!TalkChord.isHeld([.maskAlternate]))
        #expect(!TalkChord.isHeld([.maskControl, .maskAlternate, .maskCommand]))
        #expect(TalkChord.isHeld(NSEvent.ModifierFlags([.control, .option])))
        #expect(!TalkChord.isHeld(NSEvent.ModifierFlags([.option])))
        #expect(TalkChord.holdDelay == .milliseconds(120))
    }

    @Test func aBriefChordNeverOpensTheMicAndAHoldBeginsOnceAndEndsOnce() async throws {
        let center = NotificationCenter()
        let tracker = TalkChordTracker(delay: .milliseconds(40), center: center)
        var events: [String] = []
        let begin = center.addObserver(forName: .talkChordBegan, object: nil, queue: .main) { _ in events.append("begin") }
        let end = center.addObserver(forName: .talkChordEnded, object: nil, queue: .main) { _ in events.append("end") }
        defer { center.removeObserver(begin); center.removeObserver(end) }

        tracker.update(held: true)
        tracker.update(held: false)
        try await Task.sleep(for: .milliseconds(150))
        #expect(events.isEmpty)

        tracker.update(held: true)
        tracker.update(held: true)
        // Wait for the delay to pass (a busy machine can be late), not a fixed time.
        for _ in 0..<100 where events.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(events == ["begin"])
        #expect(tracker.isActive)
        tracker.update(held: false)
        tracker.update(held: false)
        #expect(events == ["begin", "end"])
        #expect(!tracker.isActive)
    }

    // MARK: Mascot colour

    @Test func mascotColoursAreTheFiveFromThePlanAndBlueIsTheDefault() {
        #expect(MascotColor.allCases.map(\.rawValue) == ["blue", "purple", "pink", "teal", "graphite"])
        #expect(MascotColor.allCases.map(\.hex) == [0x0A84FF, 0xBF5AF2, 0xFF375F, 0x6AC4DC, 0x98989D])
        #expect(MascotColor.default == .blue)
        #expect(MascotColor.resolved(nil) == .blue)
        #expect(MascotColor.resolved("green") == .blue)
        #expect(MascotColor.resolved("pink") == .pink)
    }

    @Test func mascotColourPersistsAcrossLaunches() {
        let defaults = freshDefaults()
        #expect(MascotColor.stored(in: defaults) == .blue)
        MascotColor.store(.purple, in: defaults)
        #expect(defaults.string(forKey: "mascot.color") == "purple")
        #expect(MascotColor.stored(in: defaults) == .purple)
        // A different launch reads the same suite.
        #expect(MascotColor.resolved(defaults.string(forKey: MascotColor.storageKey)) == .purple)
    }

    // MARK: URL scheme

    @Test func ourLinksAreHandledAndDocumentsAreNot() {
        var opened = 0
        let openers = WindowRouter.Openers(home: { opened += 1 }, raisesWindow: false)
        let navigator = HomeNavigator(defaults: freshDefaults())
        func handle(_ text: String) -> Bool {
            WindowRouter.handle(URL(string: text)!, navigator: navigator, openers: openers)
        }
        #expect(HomeRoute.parse(URL(string: "learnlayer://settings/permissions")!) == .permissions)
        #expect(handle("learnlayer://reviews"))
        #expect(opened == 1)
        #expect(navigator.route == .memory)
        #expect(!handle("https://example.com/learnlayer://settings"))
        #expect(!handle("file:///tmp/a.pdf"))
        // Ours but unknown: swallowed, so it is not mistaken for a document, and it opens nothing.
        #expect(handle("learnlayer://nowhere"))
        #expect(opened == 1)
        #expect(navigator.route == .memory)
    }

    @Test func infoPlistRegistersTheScheme() throws {
        let types = try #require(Bundle(for: OnboardingModel.self).object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        #expect(schemes.contains(HomeRoute.scheme))
    }

    // MARK: Copy

    @Test func everyOnboardingStringHasEuropeanPortugueseAndNoExamWording() throws {
        let strings = try catalogStrings()
        let keys = [
            "Hi! I’m LearnLayer.", "I explain any question step by step, with voice and strokes. Takes 2 minutes.",
            "Which language should we use?", "First, can I hear you?", "This is how you talk to me",
            "Three permissions", "Try it on a question", "Pick a colour", "Choose your plan", "You’re all set.",
            "You’re all set, %@.", "Skip", "Back", "Start", "Continue", "Use for free", "Start learning",
            "How did you hear about us? (optional)", "Mascot colour", "Show the introduction again",
            "Blue", "Purple", "Pink", "Teal", "Graphite", "Coming soon", "Step %lld of %lld",
            "This lets me hear Control + Option in any app. I only watch these two keys, never what you type.",
            "Hold Control and Option together, say hi, then let go. I’m listening the whole time you hold them. Once you allow it in the next step, it works in any app.",
        ]
        for key in keys {
            let text = try #require(portuguese(strings[key]), "no pt-PT for “\(key)”")
            #expect(!text.isEmpty)
            #expect(!key.lowercased().contains("exam"), "exam wording in “\(key)”")
            #expect(!text.lowercased().contains("exame"), "exam wording in “\(text)”")
        }
        #expect(portuguese(strings["Hi! I’m LearnLayer."]) == "Olá! Sou o LearnLayer.")
        #expect(portuguese(strings["This lets me see the part of the screen you choose."])?.contains("ecrã") == true)
        // European forms: "tu", never "você"; "Temas" is for topics.
        let brazilian = ["tela", "você", "usuário", "arquivo", "salvar", "configurações", "mouse", "celular"]
        for key in keys {
            let text = portuguese(strings[key])?.lowercased() ?? ""
            for word in brazilian { #expect(!text.contains(word), "“\(key)” reads Brazilian: \(word)") }
        }
        let notch = portuguese(strings["Hover the notch for documents and memory."])?.lowercased() ?? ""
        #expect(notch.contains("documentos") && notch.contains("memória"))
        #expect(!notch.contains("exame"))
    }

    // MARK: Voice clips

    @Test func everyStepAndTheTalkReplyHaveAPortugueseAndAnEnglishClip() throws {
        let bundle = Bundle(for: OnboardingModel.self)
        #expect(OnboardingClips.clipIDs.count == OnboardingStep.allCases.count + 1)
        for id in OnboardingClips.clipIDs {
            for language in OnboardingClips.Language.allCases {
                let url = try #require(OnboardingClips.url(id, language, bundle: bundle), "missing clip \(OnboardingClips.fileName(id, language))")
                let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int ?? 0
                #expect(size > 2_000, "\(url.lastPathComponent) is empty")
            }
        }
    }

    @Test func clipLanguageFollowsTheLocale() {
        #expect(OnboardingClips.language(forLocale: "pt-PT") == .pt)
        #expect(OnboardingClips.language(forLocale: "pt-BR") == .pt)
        #expect(OnboardingClips.language(forLocale: "en-US") == .en)
        #expect(OnboardingClips.fileName("welcome", .pt) == "onboarding_welcome_pt")
    }

    @Test func muteIsRemembered() {
        let defaults = freshDefaults()
        let voice = OnboardingVoice(defaults: defaults)
        #expect(!voice.isMuted)
        voice.isMuted = true
        #expect(OnboardingVoice(defaults: defaults).isMuted)
    }
}
