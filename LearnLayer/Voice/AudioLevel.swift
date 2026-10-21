//
//  AudioLevel.swift
//  LearnLayer
//

import Foundation

/// A loudness in 0...1 for the orb. The microphone path uses RMS. The paid
/// voice uses playback decibels. The Mac voice has no sample tap, so a spoken
/// word is scored by how much of it is a vowel.
nonisolated enum AudioLevel {
    /// Speech sits well below full scale. 1 is loud, 0 is silence.
    static func normalized(rms: Double) -> Double {
        guard rms.isFinite, rms > 0 else { return 0 }
        return min(1, rms * 6)
    }

    static func rms(_ samples: [Float]) -> Double {
        guard !samples.isEmpty else { return 0 }
        var sum = 0.0
        for sample in samples {
            let value = Double(sample)
            guard value.isFinite else { continue }
            sum += value * value
        }
        return (sum / Double(samples.count)).squareRoot()
    }

    /// `averagePower` is about −160 when silent and 0 at full scale.
    /// Anything quieter than −50 is treated as silence.
    static func fromDecibels(_ decibels: Double) -> Double {
        guard decibels.isFinite else { return 0 }
        let clamped = min(0, max(-50, decibels))
        return (clamped + 50) / 50
    }

    static func speechEnergy(_ snippet: String) -> Double {
        let letters = snippet.unicodeScalars.filter { CharacterSet.letters.contains($0) }
        guard !letters.isEmpty else { return 0 }
        let vowels = CharacterSet(charactersIn: "aeiouyáàâãäåéèêëíìîïóòôõöúùûüýÿæøœAEIOUYÁÀÂÃÄÅÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÝŸÆØŒ")
        let hits = letters.reduce(0) { $0 + (vowels.contains($1) ? 1 : 0) }
        return min(1, Double(hits) / Double(letters.count))
    }
}
