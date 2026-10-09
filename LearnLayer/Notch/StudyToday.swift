//
//  StudyToday.swift
//  LearnLayer
//

import Observation

/// What the notch pill shows. Mock values until student memory and spaced
/// repetition arrive (roadmap step 7).
@Observable
final class StudyToday {
    var subject = "Physics"
    var reviewsDue = 3
}
