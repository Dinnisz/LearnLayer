//
//  NotchAction.swift
//  LearnLayer
//

import Foundation

/// One thing the open notch offers. The list is data, so the view, the tooltips, the accessibility
/// labels and the tests all read the same rows. No counts and no badges.
struct NotchAction: Identifiable {
    enum ID: String, CaseIterable, Sendable {
        case captureScreen, captureArea, explainSelection, openWindow, documents, memory, askAboutExercise
    }

    let id: ID
    let symbol: String
    /// Key in `Localizable.xcstrings`.
    let labelKey: String
    var isEnabled = true
    /// The single most useful thing to do right now (drawn in blue).
    var isPrimary = false
    var perform: () -> Void

    /// What the notch needs to know to decide the rows.
    struct Inputs: Equatable, Sendable {
        /// ⌥-click in other apps isn't on yet.
        var offersAnywhere = true
        /// Text is selected in the reader.
        var hasReaderSelection = false
        var exerciseOpen = false
    }

    struct Handlers {
        var captureScreen: () -> Void = {}
        var captureArea: () -> Void = {}
        var explainSelection: () -> Void = {}
        var openWindow: () -> Void = {}
        var openDocuments: () -> Void = {}
        var openMemory: () -> Void = {}
        var askAboutExercise: () -> Void = {}
    }

    /// Six glyphs: four ways to ask, then Documents and Memory. With an exercise open it is one row.
    static func catalog(inputs: Inputs, handlers: Handlers) -> [NotchAction] {
        if inputs.exerciseOpen {
            return [NotchAction(
                id: .askAboutExercise, symbol: "questionmark.bubble", labelKey: "Ask about this exercise",
                isPrimary: true, perform: handlers.askAboutExercise
            )]
        }
        return [
            NotchAction(
                id: .captureScreen, symbol: "camera.viewfinder",
                labelKey: inputs.offersAnywhere ? "Turn on ⌥-click in any app" : "Capture the screen",
                perform: handlers.captureScreen
            ),
            NotchAction(id: .openWindow, symbol: "macwindow", labelKey: "Open window", perform: handlers.openWindow),
            NotchAction(id: .captureArea, symbol: "viewfinder", labelKey: "Capture an area", perform: handlers.captureArea),
            NotchAction(
                id: .explainSelection, symbol: "text.cursor", labelKey: "Explain selected text",
                isEnabled: inputs.hasReaderSelection || !inputs.offersAnywhere, perform: handlers.explainSelection
            ),
            NotchAction(id: .documents, symbol: "folder", labelKey: "Documents", perform: handlers.openDocuments),
            NotchAction(id: .memory, symbol: "point.3.connected.trianglepath.dotted", labelKey: "Memory", perform: handlers.openMemory),
        ]
    }

    /// Reads the island, as the view does. Counts are not part of the notch.
    static func catalog(island: IslandState, handlers: Handlers) -> [NotchAction] {
        catalog(
            inputs: Inputs(
                offersAnywhere: island.offersAnywhere,
                hasReaderSelection: island.reader?.selectionEnd != nil,
                exerciseOpen: island.question != nil
            ),
            handlers: handlers
        )
    }
}
