//
//  SettingsDebugStates.swift
//  LearnLayer
//

import Foundation

/// DEBUG-only launch arguments that force a state for screenshots without touching the
/// Keychain or macOS privacy settings. In Release every answer is the real one.
enum SettingsDebugStates {
    #if DEBUG
    private static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }
    /// `-settingsForceNoKey`: the AI tab shows the no-key state (and "Add Key…").
    static var forcesNoKey: Bool { has("-settingsForceNoKey") }
    /// `-settingsForceAddingKey`: with no key, the field is already revealed.
    static var forcesAddingKey: Bool { has("-settingsForceAddingKey") }
    /// `-settingsForcePermissionsDenied`: both permissions read "Not allowed".
    static var forcesPermissionsDenied: Bool { has("-settingsForcePermissionsDenied") }
    #else
    static var forcesNoKey: Bool { false }
    static var forcesAddingKey: Bool { false }
    static var forcesPermissionsDenied: Bool { false }
    #endif
}
