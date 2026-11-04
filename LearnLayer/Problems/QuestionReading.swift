//
//  QuestionReading.swift
//  LearnLayer
//

import Foundation
import CoreGraphics
import os

private let readingLog = Logger(subsystem: "si.learnlayer.LearnLayer", category: "QuestionReading")

/// The question read from its picture when it is opened: a reading the cloud already gave (its cache) at once;
/// else the Mac's own reading (`LocalQuestionReader`) and the cloud's fast reading (`FastTranscription`), the
/// cloud's held back by `headStart` while the Mac's has a fair chance of a sure answer. Whichever is accepted
/// first is the reading; the other is not waited for (the cloud's still lands in its cache). A click and
/// `-timeRead` run this same code.
enum QuestionReading {
    /// How long the Mac's reading goes alone before the cloud is asked too: a sure local reading usually takes
    /// less, and one that takes longer must not hold the cloud's back by its whole length.
    nonisolated static let localHeadStart: TimeInterval = 2.5
    /// More maths lines than this in the picture and the Mac's reading is too slow to wait for.
    nonisolated static let maxHeadStartFormulas = 3

    /// The head start the Mac's reading gets: none while the formula model is still loading (seconds by itself),
    /// nor for more than one picture (read side by side, but still each with all its formulas).
    nonisolated static func headStart(modelLoaded: Bool, pictures: Int) -> TimeInterval {
        modelLoaded && pictures <= 1 ? localHeadStart : 0
    }

    /// Whether the count of maths lines Vision found ends the head start at once.
    nonisolated static func endsHeadStart(mathLines: Int) -> Bool { mathLines > maxHeadStartFormulas }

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
        var total: Double?
    }

    /// The first accepted reading of the question, or nil when neither gives one. `rejection` says which check a
    /// reading fails (nil: accepted). `pieces` are what the Mac reads (nil: the one picture in `images`, if just one).
    static func read(
        images: [Data], pieces: [LocalQuestionReader.Piece]?, referenceText: String?, useLocal: Bool, useCloud: Bool,
        rejection: @escaping (QuestionTranscription) -> String?, trace: Trace? = nil
    ) async -> (transcription: QuestionTranscription, source: Source)? {
        let start = Date()
        func now() -> Double { Date().timeIntervalSince(start) * 1000 }
        defer { trace?.total = now() }
        // Maths the renderer can't draw would be shown as its stripped LaTeX: such a reading is never one to show.
        let rejects: (QuestionTranscription) -> String? = { found in
            if let math = RenderedQuestion.untypesetMath(in: found) { return "maths that can't be typeset: \(math.prefix(120))" }
            return rejection(found)
        }
        // A reading the cloud already gave: no head start, no call.
        if useCloud, let saved = FastTranscription.cachedTranscription(for: images) {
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
            if let found = await pending.value {
                if let reason = rejects(found.transcription) {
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
        let lead = Self.headStart(modelLoaded: FormulaReader.shared.isLoaded, pictures: pieces.filter(\.isPicture).count)
        trace?.headStart = lead
        let mathLines = MathLines()
        let local: Task<QuestionTranscription?, Never>? = useLocal && !pieces.isEmpty ? Task {
            trace?.localStart = now()
            let outcome = await LocalQuestionReader.outcome(for: pieces, referenceText: referenceText, onMathLines: { mathLines.report($0) })
            mathLines.report(0)
            let reason: String?
            if let found = outcome.transcription { reason = rejects(found) } else { reason = outcome.rejection ?? "local: no reading" }
            trace?.localEnd = now()
            trace?.localAccepted = reason == nil
            trace?.localRejection = reason
            if let reason { readingLog.info("local reading not accepted: \(reason, privacy: .public)") }
            return reason == nil ? outcome.transcription : nil
        } : nil
        let cloud: Task<QuestionTranscription?, Never>? = useCloud && !images.isEmpty ? Task {
            if let local, lead > 0 {
                // The Mac's reading first, for a while: a sure one in that time and the cloud is never asked. Too many
                // formulas for it to be quick, and the cloud is asked as soon as Vision has counted them.
                let early = await FirstOf.value(of: [
                    { () async -> Wait in .done(await local.value) },
                    { () async -> Wait in try? await Task.sleep(for: .seconds(lead)); return .waited },
                    { () async -> Wait in endsHeadStart(mathLines: await mathLines.wait()) ? .waited : .goOn },
                ], where: { wait in
                    if case .goOn = wait { return false }
                    return true
                })
                if case .done(let found)? = early, found != nil { return nil }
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
            return found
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
        guard let first, let winner = first else { return nil }
        trace?.winner = winner.0
        return (winner.1, winner.0)
    }

    private enum Wait { case done(QuestionTranscription?), waited, goOn }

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

    /// The first count of maths lines the Mac's reading reports; a wait for it ends once one comes.
    nonisolated final class MathLines: @unchecked Sendable {
        private let lock = NSLock()
        private var count: Int?
        private var waiters: [CheckedContinuation<Int, Never>] = []

        func report(_ value: Int) {
            let ready: [CheckedContinuation<Int, Never>] = lock.withLock {
                guard count == nil else { return [] }
                count = value
                defer { waiters = [] }
                return waiters
            }
            for waiter in ready { waiter.resume(returning: value) }
        }

        func wait() async -> Int {
            await withCheckedContinuation { continuation in
                let known: Int? = lock.withLock {
                    if count == nil { waiters.append(continuation) }
                    return count
                }
                if let known { continuation.resume(returning: known) }
            }
        }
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
