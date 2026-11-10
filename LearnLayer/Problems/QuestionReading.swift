//
//  QuestionReading.swift
//  LearnLayer
//

import Foundation
import CoreGraphics
import os

private let readingLog = Logger(subsystem: "si.learnlayer.LearnLayer", category: "QuestionReading")

/// The question read from its picture when it is opened: a reading the cloud already gave (its cache) at once;
/// else the Mac's own reading (`LocalQuestionReader`) and, only once that is set aside or has run for
/// `localHeadStart`, the cloud's fast reading (`FastTranscription`); with no reader on the Mac, the cloud's at
/// once. Whichever is accepted first is the reading; the other is not waited for (the cloud's still lands in
/// its cache). A click and `-timeRead` run this same code.
enum QuestionReading {
    /// How long the Mac's reading goes alone before the cloud is asked too, unless it is set aside sooner: a sure
    /// local reading usually takes less, and one that takes longer must not hold the cloud's back by its whole length.
    nonisolated static let localHeadStart: TimeInterval = 3

    enum Source: String { case local, cloud }

    /// What happened on the way, for `-timeRead` (milliseconds from the start of `read`).
    final class Trace {
        var localStart: Double?
        var localEnd: Double?
        var localAccepted: Bool?
        var localRejection: String?
        var headStart: TimeInterval?
        var cloudStart: Double?
        var cloudEnd: Double?
        var cloudAccepted: Bool?
        var cloudRejections: [String] = []
        var fromCache = false
        /// The click found this question being read ahead (`DocumentPreread`) and waited for that reading.
        var joinedPreread = false
        var winner: Source?
        /// No reading passed the check, and one that failed it only by a tolerated slip was shown (`tolerated`).
        var lenient: String?
        var total: Double?
    }

    /// The first reading set aside only for a tolerated slip: shown when no reading passes, rather than the crop.
    private final class Fallback: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: (reading: QuestionTranscription, source: Source, reason: String)?
        func offer(_ reading: QuestionTranscription, _ source: Source, _ reason: String) {
            lock.withLock { if kept == nil { kept = (reading, source, reason) } }
        }
        var value: (reading: QuestionTranscription, source: Source, reason: String)? { lock.withLock { kept } }
    }

    /// The first accepted reading of the question, or nil when neither gives one. `rejection` says which check a
    /// reading fails (nil: accepted). `pieces` are what the Mac reads (nil: the one picture in `images`, if just one).
    /// `tolerated` says when a reading `rejection` sets aside may still be shown (a slip, not wrong maths): with no
    /// accepted reading, the first such one is returned rather than nothing (the crop is the last resort).
    static func read(
        images: [Data], pieces: [LocalQuestionReader.Piece]?, referenceText: String?, useLocal: Bool, useCloud: Bool,
        rejection: @escaping (QuestionTranscription) -> String?, tolerated: @escaping (QuestionTranscription) -> String? = { _ in nil },
        trace: Trace? = nil,
        relabel: @escaping (QuestionTranscription) -> QuestionTranscription = { $0 }
    ) async -> (transcription: QuestionTranscription, source: Source)? {
        let start = Date()
        func now() -> Double { Date().timeIntervalSince(start) * 1000 }
        defer { trace?.total = now() }
        let fallback = Fallback()
        // Maths the renderer can't draw would be shown as its stripped LaTeX: such a reading is never one to show.
        // Every reading is checked and shown with the part's label set right (`relabel`: «1)» read for «l)»).
        let check: (QuestionTranscription, Source) -> String? = { raw, source in
            let found = relabel(raw)
            if let math = RenderedQuestion.untypesetMath(in: found) { return "maths that can't be typeset: \(math.prefix(120))" }
            guard let reason = rejection(found) else { return nil }
            if tolerated(found) != nil { fallback.offer(found, source, reason) }
            return reason
        }
        let rejects: (QuestionTranscription) -> String? = { check($0, .cloud) }
        // No reading passed: the one set aside only for a tolerated slip, rather than the crop.
        func lenient() -> (transcription: QuestionTranscription, source: Source)? {
            guard let kept = fallback.value else { return nil }
            readingLog.info("lenient reading shown (no strict reading; tolerated: \(kept.reason, privacy: .public))")
            trace?.lenient = kept.reason
            trace?.winner = kept.source
            return (kept.reading, kept.source)
        }
        // A reading the cloud already gave: no head start, no call.
        if useCloud, let saved = FastTranscription.cachedTranscription(for: images).map(relabel) {
            if let reason = rejects(saved) {
                readingLog.info("cached reading not accepted: \(reason, privacy: .public)")
                trace?.cloudRejections.append("cache: \(reason)")
            } else {
                trace?.cloudStart = 0
                trace?.cloudEnd = now()
                trace?.cloudAccepted = true
                trace?.fromCache = true
                trace?.winner = .cloud
                return (saved, .cloud)
            }
        }
        // Being read ahead right now: the click waits for that same reading rather than start a second one.
        if !isPrereading, !images.isEmpty, let pending = prereads[FastTranscription.key(for: images)] {
            trace?.joinedPreread = true
            if var found = await pending.value {
                found.transcription = relabel(found.transcription)
                if let reason = check(found.transcription, found.source) {
                    trace?.cloudRejections.append("read ahead: \(reason)")
                } else {
                    trace?.fromCache = true
                    trace?.winner = found.source
                    return found
                }
            }
        }
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        let pieces: [LocalQuestionReader.Piece] = pieces ?? (images.count == 1 ? [LocalQuestionReader.Piece(source: .picture(images[0]), share: whole)] : [])
        let local: Task<QuestionTranscription?, Never>? = useLocal && !pieces.isEmpty ? Task {
            trace?.localStart = now()
            var outcome = await LocalQuestionReader.outcome(for: pieces, referenceText: referenceText)
            outcome.transcription = outcome.transcription.map(relabel)
            let reason: String?
            if let found = outcome.transcription { reason = check(found, .local) } else { reason = outcome.rejection ?? "local: no reading" }
            trace?.localEnd = now()
            trace?.localAccepted = reason == nil
            trace?.localRejection = reason
            if let reason { readingLog.info("local reading not accepted: \(reason, privacy: .public)") }
            return reason == nil ? outcome.transcription : nil
        } : nil
        let cloud: Task<QuestionTranscription?, Never>? = useCloud && !images.isEmpty ? Task {
            if let local {
                // The Mac's reading first: a sure one and the cloud is never asked; set aside, or not done within
                // `localHeadStart`, and the cloud is asked.
                trace?.headStart = localHeadStart
                let early = await FirstOf.value(of: [
                    { () async -> Wait in .done(await local.value) },
                    { () async -> Wait in try? await Task.sleep(for: .seconds(localHeadStart)); return .waited },
                ])
                if case .done(let found)? = early, found != nil { return nil }
            } else {
                trace?.headStart = 0
            }
            guard !Task.isCancelled, FastTranscription.isAvailable else { return nil }
            trace?.cloudStart = now()
            let found = await FastTranscription.transcription(for: images, accepting: { found in
                guard let reason = rejects(found) else { return true }
                readingLog.info("cloud reading not accepted: \(reason, privacy: .public)")
                trace?.cloudRejections.append("\(reason) · text: \(found.plainText.replacingOccurrences(of: "\n", with: " ⏎ ").prefix(300))")
                return false
            })
            trace?.cloudEnd = now()
            trace?.cloudAccepted = found != nil
            return found.map(relabel)
        } : nil
        var racers: [@Sendable () async -> (Source, QuestionTranscription)?] = []
        if let local { racers.append { await local.value.map { (Source.local, $0) } } }
        if let cloud { racers.append { await cloud.value.map { (Source.cloud, $0) } } }
        // A question closed before its reading came: the cloud is not asked after all (the Mac's reading runs out).
        let first = await withTaskCancellationHandler {
            await FirstOf.value(of: racers, where: { $0 != nil })
        } onCancel: {
            cloud?.cancel()
        }
        guard let first, let winner = first else { return lenient() }
        trace?.winner = winner.0
        return (winner.1, winner.0)
    }

    private enum Wait { case done(QuestionTranscription?), waited }

    // MARK: Read ahead

    typealias Reading = (transcription: QuestionTranscription, source: Source)

    /// Set while `DocumentPreread` reads: its own reading never waits for itself.
    @TaskLocal static var isPrereading = false
    /// The readings ahead still on their way, by `FastTranscription.key(for:)` of their pictures.
    private static var prereads: [String: Task<Reading?, Never>] = [:]

    /// A reading ahead of the question in `images`, for a click on it to join until it ends.
    static func register(_ reading: Task<Reading?, Never>, for images: [Data]) {
        prereads[FastTranscription.key(for: images)] = reading
    }

    static func unregister(_ images: [Data]) {
        prereads[FastTranscription.key(for: images)] = nil
    }

    static func isReadAhead(_ images: [Data]) -> Bool {
        prereads[FastTranscription.key(for: images)] != nil
    }
}

/// Runs async closures at once and returns the first value that passes `where`, without waiting for the
/// others (they run on to their end). Nil once all have returned without one. Off the main actor: a busy
/// main thread must not hold back the answer.
nonisolated enum FirstOf {
    static func value<T>(of operations: [@Sendable () async -> T], where passes: @escaping @Sendable (T) -> Bool = { _ in true }) async -> T? {
        guard !operations.isEmpty else { return nil }
        let gate = Gate<T>(count: operations.count)
        return await withCheckedContinuation { continuation in
            gate.open(continuation)
            for operation in operations {
                Task {
                    let value = await operation()
                    gate.offer(passes(value) ? value : nil)
                }
            }
        }
    }

    private final class Gate<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: CheckedContinuation<T?, Never>?
        private var left: Int
        init(count: Int) { left = count }

        func open(_ continuation: CheckedContinuation<T?, Never>) {
            lock.withLock { self.continuation = continuation }
        }

        func offer(_ value: T?) {
            let ready: CheckedContinuation<T?, Never>? = lock.withLock {
                left -= 1
                guard let continuation, value != nil || left == 0 else { return nil }
                self.continuation = nil
                return continuation
            }
            ready?.resume(returning: value)
        }
    }
}
