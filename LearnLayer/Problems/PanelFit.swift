//
//  PanelFit.swift
//  LearnLayer
//

import Foundation

/// How far a short window may shrink the solution so it fits.
/// The stage check's mat-2.2 answer was 340 pt in 284 pt: a 0.89 floor still
/// overflowed (the check asked for 0.83). 0.83 lets that panel scale to the
/// height it has. A shorter panel (289 pt in 284 pt) scales above this floor
/// and still does not scroll. The question itself is not in this scale.
enum PanelFit {
    static let compactFloor: Double = 0.83

    static func scale(natural: Double, available: Double, floor: Double = compactFloor) -> Double {
        guard natural > 0, available > 0, natural > available + 1 else { return 1 }
        return max(floor, available / natural)
    }

    /// True when the scaled panel is still taller than the space it has.
    static func scrolls(natural: Double, available: Double, floor: Double = compactFloor) -> Bool {
        natural * scale(natural: natural, available: available, floor: floor) > available + 1
    }
}
