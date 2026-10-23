//
//  HomeRoute.swift
//  LearnLayer
//

import Foundation

/// Where a link or a button can send the student. `learnlayer://…` links parse to one of these;
/// the notch, the menu and error banners use the same values. Each one is a section of the LearnLayer window.
enum HomeRoute: String, CaseIterable, Hashable, Sendable {
    case today, topics, brain, reviews, account, plan, general, permissions, ai, data

    static let scheme = "learnlayer"

    /// The three sidebar groups of the LearnLayer window.
    enum Group: CaseIterable, Sendable {
        case study, account, settings

        /// Key in `Localizable.xcstrings`.
        var titleKey: String {
            switch self {
            case .study: "Study"
            case .account: "Account"
            case .settings: "Settings"
            }
        }

        var routes: [HomeRoute] { HomeRoute.allCases.filter { $0.group == self } }
    }

    var group: Group {
        switch self {
        case .today, .topics, .brain, .reviews: .study
        case .account, .plan: .account
        case .general, .permissions, .ai, .data: .settings
        }
    }

    /// Key in `Localizable.xcstrings` for the sidebar row.
    var titleKey: String {
        switch self {
        case .today: "Today"
        case .topics: "Topics"
        case .brain: "Brain"
        case .reviews: "Reviews"
        case .account: "Account"
        case .plan: "Plan & usage"
        case .general: "General"
        case .permissions: "Permissions"
        case .ai: "AI"
        case .data: "Data & Privacy"
        }
    }

    var systemImage: String {
        switch self {
        case .today: "sun.max"
        case .topics: "folder"
        case .brain: "point.3.connected.trianglepath.dotted"
        case .reviews: "rectangle.stack"
        case .account: "person.crop.circle"
        case .plan: "chart.bar.xaxis"
        case .general: "gearshape"
        case .permissions: "hand.raised"
        case .ai: "sparkles"
        case .data: "lock.shield"
        }
    }

    /// The Settings page a route shows, for the five that wrap a Settings tab.
    var settingsSection: SettingsSection? {
        switch self {
        case .general: .general
        case .plan: .plan
        case .ai: .ai
        case .permissions: .permissions
        case .data: .data
        default: nil
        }
    }

    /// The route that shows a Settings page; the inverse of `settingsSection`.
    init(_ section: SettingsSection) {
        switch section {
        case .general: self = .general
        case .plan: self = .plan
        case .ai: self = .ai
        case .permissions: self = .permissions
        case .data: self = .data
        }
    }

    /// ⌘1…⌘9 follow the sidebar order; the tenth row has no number.
    var shortcutDigit: Int? {
        guard let index = Self.allCases.firstIndex(of: self), index < 9 else { return nil }
        return index + 1
    }

    /// Unknown or old saved values fall back to Today.
    static func resolve(_ id: String?) -> HomeRoute { id.flatMap(HomeRoute.init(rawValue:)) ?? .today }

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
