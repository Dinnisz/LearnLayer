//
//  IllustrationStepPlayback.swift
//  LearnLayer
//

import Foundation

/// Discrete steps for animated algorithm premades: each index is the scene time
/// when that step has finished (step 0 is the initial state at t = 0).
struct IllustrationStepPlayback: Codable, Equatable {
    var boundaries: [Double]

    var stepCount: Int { boundaries.count }

    func time(atStep index: Int) -> Double {
        guard index >= 0, index < boundaries.count else { return 0 }
        return boundaries[index]
    }
}

extension Illustration {
    var hasStepPlayback: Bool { stepPlayback != nil && (stepPlayback?.stepCount ?? 0) > 0 }
}
