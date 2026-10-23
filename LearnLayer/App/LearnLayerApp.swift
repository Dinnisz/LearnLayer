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
            HomeCommands()
        }

        // The one LearnLayer window: study, account and settings. Opened by ⌘, , links and the notch.
        Window("LearnLayer", id: WindowRouter.homeWindowID) {
            HomeWindowView()
        }
        .defaultSize(width: 1100, height: 720)

        #if DEBUG
        Window("Mascot Demo", id: "mascot-demo") {
            MascotDemoView()
        }
        .defaultSize(width: 680, height: 420)
        #endif
    }
}
