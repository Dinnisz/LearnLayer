//
//  HomeLaunch.swift
//  LearnLayer
//

import Foundation

/// `-homeRoute <today|topics|brain|reviews|account|plan|general|permissions|ai|data>` opens the LearnLayer
/// window on that section, for screenshots. The old `-settingsShot <general|plan|ai|permissions|data>` still works.
/// The parser is always compiled (so it can be tested); only the code that acts on it is DEBUG-only.
enum HomeLaunch {
    static func parse(_ arguments: [String]) -> HomeRoute? {
        for flag in ["-homeRoute", "-settingsShot"] {
            guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { continue }
            let value = arguments[i + 1].lowercased()
            if let route = HomeRoute(rawValue: value) { return route }
        }
        return nil
    }

    static var requestedRoute: HomeRoute? { parse(ProcessInfo.processInfo.arguments) }
}
