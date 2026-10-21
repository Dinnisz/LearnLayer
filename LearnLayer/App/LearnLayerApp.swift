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

        #if DEBUG
        Window("Mascot Demo", id: "mascot-demo") {
            MascotDemoView()
        }
        .defaultSize(width: 680, height: 420)
        #endif
    }
}
