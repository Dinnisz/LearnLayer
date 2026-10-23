//
//  OnboardingModel.swift
//  LearnLayer
//

import Observation
import SwiftUI

/// Everything the card's views read and change: the flow (through the coordinator), the chosen
/// language and colour, the voice. It saves a choice the moment it is made, so Back never loses one.
@MainActor @Observable
final class OnboardingModel {
    static let nameKey = "profile.name"
    static let attributionKey = "profile.attribution"
    static let planKey = "plan.selected"

    let coordinator: OnboardingCoordinator
    let voice: OnboardingVoice
    let permissions: PermissionMonitor
    @ObservationIgnored private let defaults: UserDefaults

    var language: OnboardingClips.Language
    var name: String { didSet { defaults.set(name, forKey: Self.nameKey) } }
    var attribution: String? {
        didSet { defaults.set(attribution, forKey: Self.attributionKey) }
    }
    var color: MascotColor {
        didSet { MascotColor.store(color, in: defaults) }
    }
    var isConfirmingSkipAll = false

    init(
        coordinator: OnboardingCoordinator,
        voice: OnboardingVoice? = nil,
        permissions: PermissionMonitor = .shared,
        defaults: UserDefaults = .standard,
        language: OnboardingClips.Language = OnboardingPresentation.initialLanguage(preferred: Locale.preferredLanguages)
    ) {
        self.coordinator = coordinator
        self.voice = voice ?? OnboardingVoice(defaults: defaults)
        self.permissions = permissions
        self.defaults = defaults
        self.language = language
        name = defaults.string(forKey: Self.nameKey) ?? ""
        attribution = defaults.string(forKey: Self.attributionKey)
        color = MascotColor.stored(in: defaults)
    }

    var state: OnboardingState { coordinator.state }
    var step: OnboardingStep { state.current }
    var locale: Locale { OnboardingPresentation.locale(for: language) }

    func send(_ event: OnboardingEvent) { coordinator.send(event) }

    func next() { send(.next) }
    func back() { send(.back) }

    func skip() {
        if OnboardingPresentation.skipEndsFlow(state) { isConfirmingSkipAll = true } else { send(.skip) }
    }

    func choose(language new: OnboardingClips.Language) {
        language = new
        AppPreferences.standard.language = OnboardingPresentation.preference(for: new)
        speakCurrent()
    }

    func choose(plan: String) { defaults.set(plan, forKey: Self.planKey) }

    /// Plays this screen's line.
    func speakCurrent() { voice.play(step.rawValue, language: language) }
}
