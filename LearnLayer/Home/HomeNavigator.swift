//
//  HomeNavigator.swift
//  LearnLayer
//

import Foundation
import Observation

/// Which section the LearnLayer window shows. One shared value, saved in UserDefaults, so the notch,
/// ⌘, , links and the sidebar all agree and the window reopens where the student left it.
@MainActor @Observable
final class HomeNavigator {
    static let shared = HomeNavigator()
    static let defaultsKey = "homeRoute"

    /// Which list the Reviews section shows.
    enum ReviewsTab: Hashable, Sendable { case due, weakSpots }
    var reviewsTab: ReviewsTab = .due

    private let defaults: UserDefaults

    private(set) var route: HomeRoute {
        didSet { defaults.set(route.rawValue, forKey: Self.defaultsKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        route = Self.migratedRoute(defaults)
    }

    /// Shows a section. Topics and Brain also point the Brain screens at themselves.
    func select(_ newRoute: HomeRoute) {
        route = newRoute
        switch newRoute {
        case .topics: BrainNavigator.shared.showFolders()
        case .brain: BrainNavigator.shared.showBrain()
        default: break
        }
    }

    /// The saved section; the old per-window values (`settingsTab`) are used once if there is none yet.
    private static func migratedRoute(_ defaults: UserDefaults) -> HomeRoute {
        if let saved = defaults.string(forKey: defaultsKey) { return HomeRoute.resolve(saved) }
        if let tab = defaults.string(forKey: "settingsTab"), let old = SettingsSection(rawValue: tab) {
            switch old {
            case .general: return .general
            case .plan: return .plan
            case .ai: return .ai
            case .permissions: return .permissions
            case .data: return .data
            }
        }
        return .today
    }
}
