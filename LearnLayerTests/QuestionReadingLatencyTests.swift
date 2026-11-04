import CoreGraphics
import Foundation
import os
import Testing
@testable import LearnLayer

/// The question read from its picture on a click never waits longer than it must: the Mac reads a part's
/// statement and the part each on its own, the cloud's call is bounded by the clock, and the placeholder
/// gives way to the crop in time.
@Suite @MainActor
struct QuestionReadingLatencyTests {
    // MARK: The cloud's call, bounded by the clock

    @Test func deadlineWaitsForFirstWordsThenForTheLimit() {
        // No word yet: the first-content limit.
        #expect(!FastDeadline.expired(elapsed: 5.9, sawContent: false, limit: 12, firstContent: 6))
        #expect(FastDeadline.expired(elapsed: 6, sawContent: false, limit: 12, firstContent: 6))
        // Words coming: the whole limit, and no more.
        #expect(!FastDeadline.expired(elapsed: 11, sawContent: true, limit: 12, firstContent: 6))
        #expect(FastDeadline.expired(elapsed: 12, sawContent: true, limit: 12, firstContent: 6))
        // The retry has only the limit.
        #expect(!FastDeadline.expired(elapsed: 5, sawContent: false, limit: 5.5, firstContent: nil))
        #expect(FastDeadline.expired(elapsed: 5.5, sawContent: false, limit: 5.5, firstContent: nil))
    }

    /// A provider that keeps the connection open and says nothing is given up on time, without waiting for it.
    @Test func stalledWorkTimesOutWithoutWaitingForIt() async {
        let start = Date()
        do {
            _ = try await FastDeadline.run(limit: 5, firstContent: 0.2, tick: .milliseconds(20)) { _ -> String in
                // Ignores cancellation, as a stream held open by keep-alive comments would until it notices.
                await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                    DispatchQueue.global().asyncAfter(deadline: .now() + 3) { done.resume() }
                }
                return "late"
            }
            Issue.record("expected a timeout")
        } catch {
            #expect((error as? URLError)?.code == .timedOut)
        }
        #expect(Date().timeIntervalSince(start) < 1.5)
    }

    @Test func workThatStreamsKeepsGoingAndReturns() async throws {
        // The test moves the clock: on a slow machine the work may only start after 0.1 s of
        // real time, which is not what this checks. Words first, then past the first-content limit.
        let clock = SteppedClock()
        let value = try await FastDeadline.run(limit: 2, firstContent: 0.1, tick: .milliseconds(20), now: { clock.now }) { progress -> String in
            progress.sawContent = true
            clock.now = 0.5
            try await Task.sleep(for: .milliseconds(300))
            return "read"
        }
        #expect(value == "read")
    }

    @Test func workErrorsPassThrough() async {
        struct Broken: Error {}
        do {
            _ = try await FastDeadline.run(limit: 2, firstContent: nil, tick: .milliseconds(20)) { _ -> String in throw Broken() }
            Issue.record("expected the work's error")
        } catch {
            #expect(error is Broken)
        }
    }

    // MARK: The placeholder

    @Test func placeholderGivesWayAtTheLimitOrWhenTheSessionEnds() {
        #expect(!FastTranscription.placeholderGivesWay(elapsed: FastTranscription.placeholderLimit - 0.1, sessionEnded: false))
        #expect(FastTranscription.placeholderGivesWay(elapsed: FastTranscription.placeholderLimit, sessionEnded: false))
        #expect(FastTranscription.placeholderGivesWay(elapsed: 0, sessionEnded: true))
    }

    // MARK: The first reading to come

    @Test func firstPassingValueWinsWithoutWaitingForTheSlowOne() async {
        let start = Date()
        let value = await FirstOf.value(of: [
            { () async -> Int? in try? await Task.sleep(for: .seconds(3)); return 1 },
            { () async -> Int? in try? await Task.sleep(for: .milliseconds(50)); return nil },
            { () async -> Int? in try? await Task.sleep(for: .milliseconds(100)); return 2 },
        ], where: { $0 != nil })
        #expect(value == .some(2))
        #expect(Date().timeIntervalSince(start) < 1.5)
    }

    @Test func noneAcceptedIsNil() async {
        let value = await FirstOf.value(of: [{ () async -> Int? in nil }, { () async -> Int? in nil }], where: { $0 != nil })
        #expect(value == nil)
        let empty = await FirstOf.value(of: [() async -> Int](), where: { _ in true })
        #expect(empty == nil)
    }

    // MARK: The Mac's head start

    @Test func theMacGetsAHeadStartOnlyWhenItCanBeQuick() {
        #expect(QuestionReading.headStart(modelLoaded: true, pictures: 1) == QuestionReading.localHeadStart)
        // Still loading the model, or more than one picture: the cloud is asked at once.
        #expect(QuestionReading.headStart(modelLoaded: false, pictures: 1) == 0)
        #expect(QuestionReading.headStart(modelLoaded: true, pictures: 2) == 0)
        // More formulas than the Mac reads quickly ends it as soon as Vision has counted them.
        #expect(!QuestionReading.endsHeadStart(mathLines: QuestionReading.maxHeadStartFormulas))
        #expect(QuestionReading.endsHeadStart(mathLines: QuestionReading.maxHeadStartFormulas + 1))
    }

    @Test func theFirstCountOfMathLinesIsTheOneWaitedFor() async {
        let early = QuestionReading.MathLines()
        early.report(5)
        early.report(0)
        #expect(await early.wait() == 5)
        let late = QuestionReading.MathLines()
        Task.detached { try? await Task.sleep(for: .milliseconds(50)); late.report(2) }
        #expect(await late.wait() == 2)
    }

    /// A reading the cloud already gave is the reading at once: no head start for the Mac, no call.
    @Test func aCachedReadingIsReturnedAtOnce() async throws {
        await ScriptedNetworkGate.shared.enter()
        defer { ScriptedNetworkGate.shared.leave() }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ll-reading-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        DiskCacheLocation.override = folder
        FastTranscription.resetForTesting()
        let calls = Counter()
        FastTranscription.fetcher = { _ in
            calls.value += 1
            return #"{"question":[{"type":"text","text":"(i) Estude f quanto à continuidade.","box":[0,0,1000,200],"caption":null}]}"#
        }
        defer {
            FastTranscription.fetcher = nil
            DiskCacheLocation.override = nil
            FastTranscription.resetForTesting()
            try? FileManager.default.removeItem(at: folder)
        }
        let images = [Data("picture-\(UUID().uuidString)".utf8)]
        #expect(await FastTranscription.transcription(for: images) != nil)
        let trace = QuestionReading.Trace()
        let start = Date()
        let found = await QuestionReading.read(
            images: images, pieces: nil, referenceText: nil, useLocal: true, useCloud: true,
            rejection: { $0.rejection(part: "i", reading: nil) }, trace: trace
        )
        #expect(found?.source == .cloud)
        #expect(trace.fromCache)
        #expect(trace.localStart == nil)
        #expect(calls.value == 1)
        #expect(Date().timeIntervalSince(start) < 0.5)
    }

    // MARK: Why a reading is set aside

    @Test func aRejectionNamesTheCheckThatFailed() {
        let part = QuestionTranscription(blocks: [.init(type: "text", text: "(i) Calcule 12 e 30 e 4.")])
        #expect(part.rejection(part: "i", reading: "Calcule 12 e 30 e 4.") == nil)
        #expect(QuestionTranscription(blocks: []).rejection(part: nil, reading: nil) == "isUsable")
        #expect(part.rejection(part: "ii", reading: nil)?.hasPrefix("isOf(part: ii)") == true)
        let reason = part.rejection(part: "i", reading: "Calcule 12 e 31 e 5 e 7.")
        #expect(reason?.hasPrefix("agrees(withReading:)") == true)
        #expect(reason?.contains("missing 31 5 7") == true)
    }

    // MARK: A part under its statement, read on the Mac

    /// The statement (wide, short) over the part (narrower, taller), as `render(stacked:on:)` draws them.
    @Test func stackedSharesFollowTheStackedPicture() {
        let stem = CGRect(x: 50, y: 600, width: 400, height: 100)
        let part = CGRect(x: 70, y: 300, width: 300, height: 300)
        let shares = PDFQuestionRead.stackedShares(of: [stem, part])
        #expect(shares.count == 2)
        #expect(shares[0] == CGRect(x: 0, y: 0, width: 1, height: 0.25))
        #expect(abs(shares[1].minX - 0.05) < 1e-9)
        #expect(abs(shares[1].minY - 0.25) < 1e-9)
        #expect(abs(shares[1].width - 0.75) < 1e-9)
        #expect(abs(shares[1].height - 0.75) < 1e-9)
        #expect(PDFQuestionRead.stackedShares(of: []).isEmpty)
    }

    @Test func garbledStatementIsReadAndCleanPartIsTakenAsItIs() {
        let images = [Data("stem".utf8), Data("part".utf8)]
        let shares = [CGRect(x: 0, y: 0, width: 1, height: 0.4), CGRect(x: 0, y: 0.4, width: 1, height: 0.6)]
        let part = QuestionTranscription(blocks: [.init(type: "text", text: "(i) Estude f quanto à continuidade.")])
        let pieces = PDFQuestionRead.localPieces(images: images, shares: shares, cleanTexts: [nil, part])
        #expect(pieces.map(\.isPicture) == [true, false])
        #expect(pieces.map(\.share) == shares)
        if case .picture(let data) = pieces[0].source { #expect(data == images[0]) } else { Issue.record("statement not a picture") }
        if case .text(let text) = pieces[1].source { #expect(text == part) } else { Issue.record("part not its text") }
    }

    /// Text judged garbled only as a whole (a run across the statement and the part) is read whole from its pictures.
    @Test func everyPictureIsReadWhenEveryRegionLooksClean() {
        let images = [Data("stem".utf8), Data("part".utf8)]
        let shares = [CGRect(x: 0, y: 0, width: 1, height: 0.5), CGRect(x: 0, y: 0.5, width: 1, height: 0.5)]
        let clean = QuestionTranscription(blocks: [.init(type: "text", text: "Seja f.")])
        let pieces = PDFQuestionRead.localPieces(images: images, shares: shares, cleanTexts: [clean, clean])
        #expect(pieces.map(\.isPicture) == [true, true])
        #expect(PDFQuestionRead.localPieces(images: images, shares: [shares[0]], cleanTexts: [nil, nil]).isEmpty)
    }

    @Test func readingsAreStackedIntoOneQuestion() {
        let stem = QuestionTranscription(blocks: [
            .init(type: "text", text: "3. Considere a função", box: [0, 0, 1, 0.5]),
            .init(type: "formula", text: "f(x)=\\begin{cases}x&x>0\\\\0&x\\le 0\\end{cases}", box: [0.1, 0.5, 0.8, 0.5]),
        ])
        let part = QuestionTranscription(blocks: [.init(type: "text", text: "(i) Estude f.")])
        let stacked = QuestionTranscription.stacked([
            (stem, CGRect(x: 0, y: 0, width: 1, height: 0.4)), (part, CGRect(x: 0.1, y: 0.4, width: 0.8, height: 0.6)),
        ])
        #expect(stacked.blocks.map(\.text) == stem.blocks.map(\.text) + part.blocks.map(\.text))
        let boxes = stacked.blocks.map { $0.box ?? [] }
        #expect(close(boxes[0], [0, 0, 1, 0.2]))
        #expect(close(boxes[1], [0.1, 0.2, 0.8, 0.2]))
        // The PDF's own words have no box: they are given their picture's place.
        #expect(close(boxes[2], [0.1, 0.4, 0.8, 0.6]))
        #expect(stacked.partLabels == ["i"])
    }

    // MARK: -timeRead

    @Test func timeReadTakesThePathAndLabelsUpToTheNextFlag() {
        let parsed = TimeRead.request(in: ["LearnLayer", "-timeRead", "/tmp/a.pdf", "3(i)", "3(ii)", "-timeReadNoCache"])
        #expect(parsed?.path == "/tmp/a.pdf")
        #expect(parsed?.labels == ["3(i)", "3(ii)"])
        #expect(TimeRead.request(in: ["LearnLayer", "-timeRead", "/tmp/a.pdf"]) == nil)
        #expect(TimeRead.fold("3 (i)") == TimeRead.fold("3(i)"))
        #expect(TimeRead.fold("3.i") == "3i")
    }

    private final class Counter: @unchecked Sendable {
        var value = 0
    }

    private final class SteppedClock: Sendable {
        private let time = OSAllocatedUnfairLock(initialState: 0.0)
        var now: TimeInterval {
            get { time.withLock { $0 } }
            set { time.withLock { $0 = newValue } }
        }
    }

    private func close(_ a: [Double], _ b: [Double]) -> Bool {
        a.count == b.count && zip(a, b).allSatisfy { abs($0 - $1) < 1e-9 }
    }
}
