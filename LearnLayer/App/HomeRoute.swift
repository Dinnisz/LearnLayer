//
//  HomeRoute.swift
//  LearnLayer
//

import Foundation

/// Where a link or a button can send the student. `learnlayer://…` links parse to one of these;
/// the notch, the menu and error banners will use the same values.
enum HomeRoute: String, CaseIterable, Hashable, Sendable {
    case today, topics, brain, reviews, account, plan, general, permissions, ai, data

    static let scheme = "learnlayer"

    /// What opening the route does today. The unified window (phase 4) will host all of them.
    enum Target: Equatable, Sendable {
        case settings(SettingsSection)
        case brain(BrainNavigator.Section)
        /// The floating review panels the notch opens.
        case panel(ReviewPanel)
    }

    enum ReviewPanel: Equatable, Sendable { case today, reviews }

    var target: Target {
        switch self {
        case .today: .panel(.today)
        case .reviews: .panel(.reviews)
        case .topics: .brain(.folders)
        case .brain: .brain(.brain)
        // There is no Account page yet; the Plan page holds the sign-in row.
        case .account, .plan: .settings(.plan)
        case .general: .settings(.general)
        case .permissions: .settings(.permissions)
        case .ai: .settings(.ai)
        case .data: .settings(.data)
        }
    }

    /// `learnlayer://settings/permissions`, `learnlayer://brain`, …
    var url: URL {
        switch self {
        case .general, .permissions, .ai, .data, .plan:
            URL(string: "\(Self.scheme)://settings/\(rawValue)")!
        default:
            URL(string: "\(Self.scheme)://\(rawValue)")!
        }
    }

    /// Parses a link. Nil for another scheme, an unknown place, or extra path parts.
    /// `learnlayer://settings` alone is General. Matching ignores case.
    static func parse(_ url: URL) -> HomeRoute? {
        guard url.scheme?.lowercased() == scheme, let host = url.host?.lowercased(), !host.isEmpty else { return nil }
        let path = url.pathComponents.filter { $0 != "/" }.map { $0.lowercased() }
        if host == "settings" {
            guard path.count <= 1 else { return nil }
            guard let name = path.first else { return .general }
            guard let route = HomeRoute(rawValue: name), [.general, .plan, .ai, .permissions, .data, .account].contains(route) else { return nil }
            return route
        }
        guard path.isEmpty else { return nil }
        // "folders" is the old name of topics.
        if host == "folders" { return .topics }
        guard let route = HomeRoute(rawValue: host), ![.general, .ai, .permissions, .data].contains(route) else { return nil }
        return route
    }
}
