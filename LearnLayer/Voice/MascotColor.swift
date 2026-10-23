//
//  MascotColor.swift
//  LearnLayer
//

import SwiftUI

/// The mascot's body colour. Colour only: the app's accent stays the system blue.
/// Apple's system hues in their dark variants, so they sit on black like system UI.
/// Green and orange are left out on purpose: the orb already tints green (right) and
/// orange (wrong) for feedback, and a green or orange body would hide that signal.
enum MascotColor: String, CaseIterable, Identifiable, Sendable {
    case blue, purple, pink, teal, graphite

    static let storageKey = "mascot.color"
    static let `default` = MascotColor.blue

    var id: String { rawValue }

    /// Hex without the `#`.
    var hex: UInt32 {
        switch self {
        case .blue: 0x0A84FF
        case .purple: 0xBF5AF2
        case .pink: 0xFF375F
        case .teal: 0x6AC4DC
        case .graphite: 0x98989D
        }
    }

    var color: Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    var title: LocalizedStringKey {
        switch self {
        case .blue: "Blue"
        case .purple: "Purple"
        case .pink: "Pink"
        case .teal: "Teal"
        case .graphite: "Graphite"
        }
    }

    /// An unknown or empty stored value keeps the default.
    static func resolved(_ stored: String?) -> MascotColor {
        stored.flatMap(MascotColor.init(rawValue:)) ?? .default
    }

    static func stored(in defaults: UserDefaults = .standard) -> MascotColor {
        resolved(defaults.string(forKey: storageKey))
    }

    static func store(_ color: MascotColor, in defaults: UserDefaults = .standard) {
        defaults.set(color.rawValue, forKey: storageKey)
    }
}

private struct MascotTintKey: EnvironmentKey {
    static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    /// Overrides the stored mascot colour for the views below (a preview, a picker swatch).
    /// Nil follows the choice saved in Settings.
    var mascotTint: Color? {
        get { self[MascotTintKey.self] }
        set { self[MascotTintKey.self] = newValue }
    }
}
