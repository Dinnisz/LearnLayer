//
//  DataMigration.swift
//  LearnLayer
//

import Foundation

/// Reading other apps (⌥-click) needs LearnLayer outside the App Sandbox.
/// Its data then lives in the user's Library instead of the sandbox
/// container: review cards, saved solutions and settings are copied over
/// once, so nothing is lost. The container is left as it was.
enum DataMigration {
    static func moveOutOfSandboxContainerIfNeeded() {
        // Still sandboxed: nothing moves.
        guard ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] == nil,
              let bundleID = Bundle.main.bundleIdentifier
        else { return }
        let fileManager = FileManager.default
        let home = fileManager.homeDirectoryForCurrentUser
        let container = home.appendingPathComponent("Library/Containers/\(bundleID)/Data/Library", isDirectory: true)
        guard fileManager.fileExists(atPath: container.path) else { return }

        // Files: every item the new folder doesn't have yet.
        let oldFolder = container.appendingPathComponent("Application Support/LearnLayer", isDirectory: true)
        let newFolder = home.appendingPathComponent("Library/Application Support/LearnLayer", isDirectory: true)
        if let items = try? fileManager.contentsOfDirectory(at: oldFolder, includingPropertiesForKeys: nil) {
            try? fileManager.createDirectory(at: newFolder, withIntermediateDirectories: true)
            for item in items {
                let target = newFolder.appendingPathComponent(item.lastPathComponent)
                if !fileManager.fileExists(atPath: target.path) {
                    try? fileManager.copyItem(at: item, to: target)
                }
            }
        }

        // Settings: values not set here yet.
        let oldPreferences = container.appendingPathComponent("Preferences/\(bundleID).plist")
        if let data = try? Data(contentsOf: oldPreferences),
           let values = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] {
            let defaults = UserDefaults.standard
            for (key, value) in values where defaults.object(forKey: key) == nil && !key.hasPrefix("NS") {
                defaults.set(value, forKey: key)
            }
        }
    }
}
