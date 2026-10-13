//
//  ReaderCommands.swift
//  LearnLayer
//

import SwiftUI

extension FocusedValues {
    @Entry var reader: ReaderModel?
    @Entry var voiceTutor: VoiceTutorSession?
}

/// File › Open… and the zoom items in the View menu.
struct ReaderCommands: Commands {
    @FocusedValue(\.reader) private var reader
    @FocusedValue(\.voiceTutor) private var voiceTutor

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Open…") { reader?.isImporterPresented = true }
                .keyboardShortcut("o")
                .disabled(reader == nil)
        }

        CommandGroup(before: .toolbar) {
            Button("Zoom In") { reader?.zoomIn() }
                .keyboardShortcut("+")
                .disabled(reader?.hasDocument != true)
            Button("Zoom Out") { reader?.zoomOut() }
                .keyboardShortcut("-")
                .disabled(reader?.hasDocument != true)
            Button("Zoom to Fit") { reader?.zoomToFit() }
                .keyboardShortcut("0")
                .disabled(reader?.hasDocument != true)
            Divider()
            Button("Talk to the Tutor") { voiceTutor?.toggleFromButton() }
                .keyboardShortcut("m", modifiers: [.option])
                .disabled(voiceTutor == nil || reader?.hasDocument != true)
        }
    }
}
