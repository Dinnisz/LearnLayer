//
//  SelfTestReport.swift
//  LearnLayer
//

import Foundation

/// Whether the scripted explanation run actually opened the equation.
/// `-selfTest` exits with a failure when this reports one, so a missed click
/// cannot pass on a page of identical screenshots.
enum SelfTestReport {
    static func failure(explanationOpen: Bool, equationText: String?, visibleSteps: Int, parameter: Double) -> String? {
        let text = equationText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !explanationOpen || text.isEmpty || visibleSteps < 1 || !parameter.isFinite {
            return "explanation did not open"
        }
        return nil
    }
}
