//
//  AnswerAudit.swift
//  LearnLayer
//

import Foundation

/// Decides whether a cheaper model's maths or physics answer was really tested.
/// A check that only restates the model's own formula (`cos(a)(1+sin a)/(2 sin a)`
/// against `(1/tan a)(1+sin a)/2`, with the same names on both sides) passes
/// whatever the figure said, so it proves nothing about the setup. MatA635 item 8
/// was wrong and kept for exactly that reason.
enum AnswerAudit {
    /// True when the check can only confirm algebra the model wrote itself:
    /// an equality with the same names on both sides, or one that cannot be read.
    /// A numeric equality, a derivative, a limit, a jump or an integral tests a value.
    static func restatesItself(_ check: ExplanationScript.Check) -> Bool {
        guard check.kind == .equal else { return false }
        guard let left = try? Expression(check.left), let right = try? Expression(check.right) else { return true }
        let names = left.variables.union(right.variables)
        return !names.isEmpty && left.variables == right.variables
    }

    /// `firstModelIsStrong`: the stronger model wrote the answer, so there is nobody to escalate to.
    /// Only a quantitative subject is audited; a reading answer has no checks to speak of.
    static func needsStrongerModel(
        checks: [ExplanationScript.Check], area: ModelRouting.Area, firstModelIsStrong: Bool,
        requiresCheckForMath: Bool = CostFlags.standard.requiresCheckForMath
    ) -> Bool {
        guard !firstModelIsStrong, area == .math || area == .physicsChemistry else { return false }
        if checks.isEmpty { return requiresCheckForMath && area == .math }
        return checks.allSatisfy(restatesItself)
    }
}
