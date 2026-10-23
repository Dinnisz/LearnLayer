//
//  LearnLayerApp.swift
//  LearnLayer
//
//  Created by Dinis Gouveia Dos Santos on 10/9/26.
//

import SwiftUI

@main
struct LearnLayerApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 1100, height: 800)
        .commands {
            ReaderCommands()
        }

        Settings {
            SettingsView()
        }

        // Disciplinas and Cérebro: a prototype on sample data, opened from the notch pill.
        Window("Folders & Brain", id: "brain") {
            BrainRootView()
        }
        .defaultSize(width: 1180, height: 760)

        #if DEBUG
        Window("Mascot Demo", id: "mascot-demo") {
            MascotDemoView()
        }
        .defaultSize(width: 680, height: 420)
        #endif
    }
}
