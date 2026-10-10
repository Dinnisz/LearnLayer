//
//  IslandState.swift
//  LearnLayer
//

import Observation

/// What the notch island knows: whether it is open, and the window the
/// student is reading in (for "Ask about selection").
@Observable
final class IslandState {
    var isExpanded = false
    weak var reader: ReaderModel?
    /// The exam question open right now, if any: the island then offers to ask about it.
    weak var question: QuestionSession?
    /// ⌥-click in other apps isn't on yet: the island offers to turn it on.
    var offersAnywhere = true

    /// How many rows the open island shows, to size it.
    var rowCount: Int {
        if let question { return 1 + min(3, question.followUps.count) }
        return offersAnywhere ? 4 : 3
    }
}
