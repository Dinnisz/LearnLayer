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
        // The one LearnLayer window: study, account and settings. It comes first so it is the
        // window opened at launch; ⌘, , links and the notch bring it back.
        Window("LearnLayer", id: WindowRouter.homeWindowID) {
            HomeWindowView()
        }
        .defaultSize(width: 1100, height: 720)
        .commands {
            ReaderCommands()
            HomeCommands()
            UpdateCommands()
        }

        // PDF readers open only for a document (Finder, Open…, a study card). They are not
        // restorable (see PDFReaderView): restoring used to bring back every reader open at quit.
        WindowGroup(id: WindowRouter.readerWindowID) {
            ContentView()
        }
        .defaultSize(width: 1100, height: 800)

        #if DEBUG
        Window("Mascot Demo", id: "mascot-demo") {
            MascotDemoView()
        }
        .defaultSize(width: 680, height: 420)
        #endif
    }
}
