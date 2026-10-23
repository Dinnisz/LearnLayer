//
//  NotchAction.swift
//  LearnLayer
//

import Foundation

/// One thing the open notch offers. The list is data, so the view, the tooltips, the accessibility
/// labels and the tests all read the same rows.
struct NotchAction: Identifiable {
    enum ID: String, CaseIterable, Sendable {
        case today, reviews, weakSpots, turnOnAnywhere, captureArea, explainSelection, topics, brain, settings, askAboutExercise
    }

    let id: ID
    let symbol: String
    /// Key in `Localizable.xcstrings`.
    let labelKey: String
    var isEnabled = true
    /// A count shown next to the row; nil when there is nothing to count.
    var badge: Int?
    /// The single most useful thing to do right now (drawn in blue).
    var isPrimary = false
    var perform: () -> Void

    /// What the notch needs to know to decide the rows.
    struct Inputs: Equatable, Sendable {
        var todayCount = 0
        var reviewsDue = 0
        var weakSpotCount = 0
        /// ⌥-click in other apps isn't on yet.
        var offersAnywhere = true
        /// Text is selected in the reader.
        var hasReaderSelection = false
        var exerciseOpen = false
    }

    struct Handlers {
        var today: () -> Void = {}
        var reviews: () -> Void = {}
        var weakSpots: () -> Void = {}
        var turnOnAnywhere: () -> Void = {}
        var captureArea: () -> Void = {}
        var explainSelection: () -> Void = {}
        var openTopics: () -> Void = {}
        var openBrain: () -> Void = {}
        /// The "Open window" glyph: the LearnLayer window on the section it last showed.
        var openSettings: () -> Void = {}
        var askAboutExercise: () -> Void = {}
    }

    /// The rows the island shows today, in order. With an exercise open it is one row: asking about it
    /// (the model's follow-up questions are text and stay outside this list).
    static func catalog(inputs: Inputs, handlers: Handlers) -> [NotchAction] {
        if inputs.exerciseOpen {
            return [NotchAction(
                id: .askAboutExercise, symbol: "questionmark.bubble", labelKey: "Ask about this exercise",
                isPrimary: true, perform: handlers.askAboutExercise
            )]
        }
        var rows: [NotchAction] = [
            NotchAction(
                id: .today, symbol: "sun.max", labelKey: "Today",
                badge: inputs.todayCount > 0 ? inputs.todayCount : nil,
                isPrimary: inputs.todayCount > 0, perform: handlers.today
            ),
            NotchAction(
                id: .reviews, symbol: "rectangle.stack",
                labelKey: inputs.reviewsDue > 0 ? "Review today’s cards" : "No reviews due today",
                isEnabled: inputs.reviewsDue > 0, badge: inputs.reviewsDue > 0 ? inputs.reviewsDue : nil,
                perform: handlers.reviews
            ),
            NotchAction(
                id: .weakSpots, symbol: "chart.bar", labelKey: "Weak spots",
                isEnabled: inputs.weakSpotCount > 0, badge: inputs.weakSpotCount > 0 ? inputs.weakSpotCount : nil,
                perform: handlers.weakSpots
            ),
        ]
        if inputs.offersAnywhere {
            rows.append(NotchAction(
                id: .turnOnAnywhere, symbol: "cursorarrow.click", labelKey: "Turn on ⌥-click in any app",
                perform: handlers.turnOnAnywhere
            ))
        } else {
            rows.append(NotchAction(id: .captureArea, symbol: "viewfinder", labelKey: "Capture an area", perform: handlers.captureArea))
        }
        rows += [
            NotchAction(
                id: .explainSelection, symbol: "text.cursor", labelKey: "Explain selected text",
                isEnabled: inputs.hasReaderSelection || !inputs.offersAnywhere, perform: handlers.explainSelection
            ),
            NotchAction(id: .topics, symbol: "folder", labelKey: "Topics", perform: handlers.openTopics),
            NotchAction(id: .brain, symbol: "point.3.connected.trianglepath.dotted", labelKey: "Brain", perform: handlers.openBrain),
            NotchAction(id: .settings, symbol: "macwindow", labelKey: "Open window", perform: handlers.openSettings),
        ]
        return rows
    }

    /// Reads the study store and the island, as the view does.
    static func catalog(store: StudyStore, island: IslandState, handlers: Handlers) -> [NotchAction] {
        catalog(
            inputs: Inputs(
                todayCount: store.todayQueue().count,
                reviewsDue: store.reviewsDueToday,
                weakSpotCount: store.weakSpots.count,
                offersAnywhere: island.offersAnywhere,
                hasReaderSelection: island.reader?.selectionEnd != nil,
                exerciseOpen: island.question != nil
            ),
            handlers: handlers
        )
    }
}
