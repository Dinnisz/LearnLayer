//
//  LearnLayerApp.swift
//  LearnLayer
//
//  Created by Dinis Gouveia Dos Santos on 10/9/26.
//

import SwiftUI

@main
struct LearnLayerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 1100, height: 800)
        .commands {
            ReaderCommands()
        }
    }
}
