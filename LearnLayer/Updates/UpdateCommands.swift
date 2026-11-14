//
//  UpdateCommands.swift
//  LearnLayer
//

import SwiftUI

/// LearnLayer › Check for Updates…, under About. Hidden when updates are off (Debug, or no feed and key).
struct UpdateCommands: Commands {
    @ObservedObject private var updater = SoftwareUpdater.shared

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            if updater.isAvailable {
                Button("Check for Updates…") { updater.checkForUpdates() }
                    .disabled(!updater.canCheckForUpdates)
            }
        }
    }
}
