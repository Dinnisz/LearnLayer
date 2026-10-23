import Foundation
import Testing
@testable import LearnLayer

/// Phase 5: accessibility helpers, the debug appearance flag and the European Portuguese word list.
@Suite @MainActor
struct PolishAccessibilityTests {
    private func catalog() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("LearnLayer/Resources/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
        return try #require(json?["strings"] as? [String: Any])
    }

    private func portuguese(_ entry: Any?) -> String? {
        let localizations = (entry as? [String: Any])?["localizations"] as? [String: Any]
        let unit = (localizations?["pt-PT"] as? [String: Any])?["stringUnit"] as? [String: Any]
        return unit?["value"] as? String
    }

    @Test func noCatalogStringReadsBrazilian() throws {
        let words = ["tela", "mouse", "você", "baixar", "arquivo", "celular", "equipe", "usuário", "salvar", "deletar"]
        for (key, entry) in try catalog() {
            guard let text = portuguese(entry) else { continue }
            for word in words {
                let pattern = "(?<![\\p{L}])" + NSRegularExpression.escapedPattern(for: word) + "(?![\\p{L}])"
                #expect(text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) == nil,
                        "“\(key)” reads Brazilian: \(word)")
            }
        }
    }

    @Test func upgradeSaysChangePlan() throws {
        #expect(portuguese(try catalog()["Upgrade"]) == "Mudar de plano")
    }

    @Test func stepCounterHasBothNumbersInPortuguese() throws {
        #expect(portuguese(try catalog()["Step %lld of %lld"]) == "Passo %lld de %lld")
    }

    @Test func onboardingPositionIsOneBasedOutOfTheTotal() {
        let state = OnboardingState.fresh()
        let position = OnboardingPresentation.position(state)
        #expect(position.index == state.index + 1)
        #expect(position.total == state.steps.count)
    }

    @Test func increaseContrastBrightensSecondaryTextButNeverPastOpaque() {
        #expect(OnboardingPresentation.secondaryOpacity(0.62, increaseContrast: false) == 0.62)
        #expect(OnboardingPresentation.secondaryOpacity(0.62, increaseContrast: true) > 0.62)
        #expect(OnboardingPresentation.secondaryOpacity(0.95, increaseContrast: true) == 1)
    }

    @Test func onlyListeningAndSpeakingAreAnnounced() {
        for mode in NotchMode.allCases {
            let announced = mode.announcement != nil
            #expect(announced == (mode == .listening || mode == .speaking), "\(mode)")
        }
    }

    @Test func forceAppearanceParsesLightAndDark() {
        #expect(HomeLaunch.parseAppearance(["app", "-forceAppearance", "light"]) == .light)
        #expect(HomeLaunch.parseAppearance(["app", "-forceAppearance", "DARK"]) == .dark)
        #expect(HomeLaunch.parseAppearance(["app", "-forceAppearance", "sepia"]) == nil)
        #expect(HomeLaunch.parseAppearance(["app", "-forceAppearance"]) == nil)
        #expect(HomeLaunch.parseAppearance([]) == nil)
    }
}
