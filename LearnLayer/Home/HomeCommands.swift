//
//  HomeCommands.swift
//  LearnLayer
//

import SwiftUI

/// ⌘, opens the LearnLayer window at Settings › General, in place of the system Settings window.
struct HomeCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings…") {
                WindowRouter.showSettings(openers: WindowRouter.Openers(home: { openWindow(id: WindowRouter.homeWindowID) }))
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}
