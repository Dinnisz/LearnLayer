//
//  ReaderCommands.swift
//  LearnLayer
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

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
            Button("Open…") {
                if let reader {
                    reader.isImporterPresented = true
                } else {
                    // No reader open (e.g. from the LearnLayer window): pick a PDF, then a reader opens for it.
                    let panel = NSOpenPanel()
                    panel.allowedContentTypes = [.pdf]
                    panel.allowsMultipleSelection = false
                    if panel.runModal() == .OK, let url = panel.url { DocumentInbox.shared.receive([url]) }
                }
            }
            .keyboardShortcut("o")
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
                .disabled(voiceTutor == nil || reader?.hasDocument != true)
        }
    }
}
