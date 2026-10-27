//
//  HomeLaunch.swift
//  LearnLayer
//

import Foundation
import SwiftUI

/// `-homeRoute <memory|documents|account|plan|general|permissions|ai|data>` opens the LearnLayer
/// window on that section, for screenshots. The old names (today, topics, brain, reviews, folders)
/// still resolve. The old `-settingsShot <general|plan|ai|permissions|data>` still works.
/// The parser is always compiled (so it can be tested); only the code that acts on it is DEBUG-only.
enum HomeLaunch {
    static func parse(_ arguments: [String]) -> HomeRoute? {
        for flag in ["-homeRoute", "-settingsShot"] {
            guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { continue }
            let value = arguments[i + 1]
            if let route = HomeRoute.named(value) { return route }
        }
        return nil
    }

    /// `-forceAppearance light|dark` pins the LearnLayer window's appearance, for screenshots. Only DEBUG acts on it.
    enum Appearance: String, Sendable { case light, dark }

    static func parseAppearance(_ arguments: [String]) -> Appearance? {
        guard let i = arguments.firstIndex(of: "-forceAppearance"), i + 1 < arguments.count else { return nil }
        return Appearance(rawValue: arguments[i + 1].lowercased())
    }

    static var requestedRoute: HomeRoute? { parse(ProcessInfo.processInfo.arguments) }

    #if DEBUG
    static var forcedColorScheme: ColorScheme? {
        switch parseAppearance(ProcessInfo.processInfo.arguments) {
        case .light: .light
        case .dark: .dark
        case nil: nil
        }
    }
    #endif
}
