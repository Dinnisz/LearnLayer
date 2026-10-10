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
}
