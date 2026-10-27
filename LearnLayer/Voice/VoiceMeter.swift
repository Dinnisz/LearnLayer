//
//  VoiceMeter.swift
//  LearnLayer
//

import Foundation

/// Counts explanations read aloud by the paid voice, month by month, apart from
/// the explanation count: voice is the biggest single cost of an explanation, so
/// it has its own allowance. Only a clip that was bought counts; the Mac's own
/// voice is free and uncounted.
struct VoiceMeter {
    static let storageKey = "voicedExplanationsByMonth"
    static let standard = VoiceMeter(defaults: .standard)

    let defaults: UserDefaults
    var calendar = Calendar(identifier: .gregorian)

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// "2026-10". Gregorian whatever the Mac's calendar, so a month never splits in two.
    func monthKey(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }

    func voicedExplanations(in date: Date = Date()) -> Int {
        counts[monthKey(for: date)] ?? 0
    }

    func recordVoicedExplanation(at date: Date = Date()) {
        var counts = counts
        counts[monthKey(for: date), default: 0] += 1
        // Keep a year, so the store cannot grow without end.
        for old in counts.keys.sorted().dropLast(12) { counts[old] = nil }
        defaults.set(counts, forKey: Self.storageKey)
    }

    private var counts: [String: Int] {
        defaults.dictionary(forKey: Self.storageKey) as? [String: Int] ?? [:]
    }
}
