//
//  CostFlags.swift
//  LearnLayer
//

import Foundation

/// Switches for the cost work. A change that saves money without touching the
/// answer or its checks is on. A change that could lower quality stays off until a measured
/// eval says otherwise (see docs/cost-savings.md). Each reads UserDefaults, so
/// `-learnLayerSharedAnswerCache YES` on the command line turns one on.
struct CostFlags {
    static let skipKnownSubjectClassifierKey = "learnLayerSkipKnownSubjectClassifier"
    static let requireCheckForMathKey = "learnLayerRequireCheckForMath"
    static let sharedAnswerCacheKey = "learnLayerSharedAnswerCache"

    static let standard = CostFlags(defaults: .standard)

    let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// Off. A subject the app already knows (biology, languages, history…) picks the model by
    /// itself, so the classifier call (about $0.0003 and up to 20 s) adds nothing to the model
    /// choice. It still decides the route, though: a history item with a graph goes strong, and
    /// an unreadable page starts strong. Skipping it changes those, so it waits for an eval.
    var skipsClassifierForKnownSubject: Bool {
        defaults.object(forKey: Self.skipKnownSubjectClassifierKey) as? Bool ?? false
    }

    /// Off. When on, a maths answer from a cheaper model that carries no check at all is
    /// solved again by the strong model. Safer, and it costs a Sonnet call per such item.
    var requiresCheckForMath: Bool {
        defaults.object(forKey: Self.requireCheckForMathKey) as? Bool ?? false
    }

    /// Off. Asks the shared answer cache (a Cloudflare Worker, see docs/shared-answer-cache.md)
    /// before a model, and uploads what a model answered. Nothing is sent while this is off.
    var sharedAnswerCache: Bool {
        defaults.object(forKey: Self.sharedAnswerCacheKey) as? Bool ?? false
    }
}
