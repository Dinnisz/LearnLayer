//
//  OpenSettingsButton.swift
//  LearnLayer
//

import SwiftUI

/// "Open Settings…": opens the LearnLayer window on a Settings page (AI, where the key lives, by default).
struct OpenSettingsButton: View {
    var route: HomeRoute = .ai
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Settings…") {
            // Views in a floating panel have no scene environment; the reader window registers its own.
            let openers = WindowRouter.registered ?? WindowRouter.Openers(home: { openWindow(id: WindowRouter.homeWindowID) })
            WindowRouter.showHome(route, openers: openers)
        }
    }
}
