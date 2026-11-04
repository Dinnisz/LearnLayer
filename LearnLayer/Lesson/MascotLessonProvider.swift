//
//  MascotLessonProvider.swift
//  LearnLayer
//

import AppKit
import Foundation

/// Everything one lesson call needs. Equal requests have the same `key`, so a lesson asked for
/// twice is bought once (cache, and a single flight while it is on its way).
struct LessonRequest {
    var doubt: String?
    var questionText: String
    var optionLines: [String: String]
    var optionLetters: [String]
    var subject: String?
    /// What the student already read (the solution on screen); nil when there is none yet.
    var work: String?
    /// The solution's own wording, to keep the lesson from repeating it.
    var solutionTexts: [String]
    var figureLabels: [String] = []
    var picture: Data?
    /// The group's statement above the part (its figure), when the part has one.
    var statementPicture: Data?
    var language: TutorLanguage
    var needsStrongModel: Bool
    /// The letter of the option the written answer names ("B"), kept off-limits for the mascot's marks.
    var correctOption: String?
    /// The 3D figure beside the solution and its parts (`Figure3DSpec.lessonDescription`), when there is one.
    var figure3D: String? = nil

    var key: String {
        let doubt = doubt?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return APICallLog.id(for: [MascotLessonPrompt.version, language.rawValue, questionText, doubt, work ?? "", figure3D ?? ""].joined(separator: "|"))
    }

    /// The whole walk through a solved question is the lesson, so it is Sonnet's (its quotes land on the page and
    /// it gives the why, where Haiku's were dropped or procedural); a doubt about a solved one is Haiku's.
    /// A question nobody solved yet follows the usual route.
    var modelID: String {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "-lessonModel"), index + 1 < arguments.count { return arguments[index + 1] }
        #endif
        guard work?.isEmpty ?? true else { return doubt == nil ? AISettings.strongModel : AISettings.defaultModel }
        return VoiceTutorRouting.modelID(needsStrongModel: needsStrongModel)
    }
}

enum MascotLessonProvider {
    /// Replaces the network: a recorded lesson for tests and the offline replay (`-lessonReplay`).
    nonisolated(unsafe) static var override: ((LessonRequest) async throws -> MascotLesson)?

    #if DEBUG
    /// `-lessonReplay <lesson.json>` on any launch path (the reader as well as ⌥-click): never asks the model.
    private static let replayedLesson: MascotLesson? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-lessonReplay"), index + 1 < arguments.count,
              let data = FileManager.default.contents(atPath: arguments[index + 1]) else { return nil }
        return try? MascotLesson.decode(from: String(decoding: data, as: UTF8.self))
    }()
    #endif

    /// The lesson for a request: the recorded one when replaying, else one model call.
    static func fetch(_ request: LessonRequest) async throws -> MascotLesson {
        if let override {
            return try await override(request).sanitized(solutionTexts: request.solutionTexts, withholding: request.correctOption, hasOptions: !request.optionLetters.isEmpty)
        }
        #if DEBUG
        if let recorded = replayedLesson { return try recorded.sanitized(solutionTexts: request.solutionTexts, withholding: request.correctOption, hasOptions: !request.optionLetters.isEmpty) }
        #endif
        return try await lesson(for: request)
    }

    /// Replaces the streamed call: hands the reply so far to its second argument as it is written and
    /// returns the whole reply (tests: a scripted stream, no network).
    nonisolated(unsafe) static var streamOverride: (@MainActor (LessonRequest, @escaping @MainActor (String) -> Void) async throws -> String)?

    /// The lesson for a request, into `feed` as it is written: a beat goes in as soon as its object is
    /// closed in the reply, so the first one is said while the model writes the rest. A stream that
    /// breaks before its first beat is asked again the old way (`lesson(for:)`, with its retry).
    static func stream(_ request: LessonRequest, into feed: LessonFeed) async throws {
        var recorded = override != nil
        #if DEBUG
        recorded = recorded || replayedLesson != nil
        #endif
        if recorded { return feed.finish(try await fetch(request)) }
        let reader = LessonStreamReader(guards: MascotLesson.Stream(
            solutionTexts: request.solutionTexts, withholding: request.correctOption, hasOptions: !request.optionLetters.isEmpty
        ))
        let onContent: (String) -> Void = { content in reader.read(content).forEach(feed.append) }
        do {
            let content: String
            if let streamOverride {
                content = try await streamOverride(request, onContent)
            } else {
                let client = OpenRouterClient(apiKey: try AIGateway.requireCredential(), model: request.modelID)
                content = try await client.streamedJSON(
                    system: MascotLessonPrompt.system(language: request.language), user: userText(for: request),
                    images: [request.picture, request.statementPicture].compactMap { $0 }, schemaName: "lesson", schema: MascotLessonPrompt.schema,
                    maxTokens: MascotLessonPrompt.maxTokens, timeout: 60, onContent: onContent
                )
            }
            #if DEBUG
            LessonDebugLog.write("RAW streamed \(content.prefix(4000))")
            #endif
            let whole = try MascotLesson.decode(from: content)
            reader.read(content, ended: true).forEach(feed.append)
            feed.finish(whole.finished(feed.beats))
        } catch {
            if feed.beats.isEmpty, Self.isWorthAskingAgain(error) {
                feed.finish(try await lesson(for: request))
                return
            }
            guard !feed.beats.isEmpty else { throw error }
            // Beats are being said already: the ones read are played to the end, without a closing.
            reader.finish().forEach(feed.append)
            feed.end(failure: error)
        }
    }

    private static func isWorthAskingAgain(_ error: Error) -> Bool {
        if case OpenRouterClient.Failure.stream = error { return true }
        return error is MascotLesson.LessonFailure
    }

    private static func userText(for request: LessonRequest) -> String {
        MascotLessonPrompt.user(
            doubt: request.doubt, question: request.questionText, options: request.optionLines,
            optionLetters: request.optionLetters, subject: request.subject, work: request.work,
            hasPicture: request.picture != nil, hasStatementPicture: request.statementPicture != nil, figureLabels: request.figureLabels,
            figure3D: request.figure3D
        )
    }

    /// One call, not streamed. A reply that cannot be read is asked for once more; a good one never is.
    static func lesson(for request: LessonRequest) async throws -> MascotLesson {
        let apiKey = try AIGateway.requireCredential()
        let client = OpenRouterClient(apiKey: apiKey, model: request.modelID)
        let user = userText(for: request)
        var lastError: Error = MascotLesson.LessonFailure.unreadable
        for attempt in 0..<2 {
            do {
                let content = try await client.briefJSON(
                    system: MascotLessonPrompt.system(language: request.language), user: user,
                    images: [request.picture, request.statementPicture].compactMap { $0 }, schemaName: "lesson", schema: MascotLessonPrompt.schema,
                    maxTokens: MascotLessonPrompt.maxTokens, timeout: 60
                )
                #if DEBUG
                LessonDebugLog.write("RAW \(content.prefix(4000))")
                #endif
                let lesson = try MascotLesson.decode(from: content).sanitized(solutionTexts: request.solutionTexts, withholding: request.correctOption, hasOptions: !request.optionLetters.isEmpty)
                // One beat is not a lesson: ask once more, and play what came back only if the second try is no better.
                if lesson.beats.count < MascotLesson.minimumBeats, attempt == 0 { lastError = MascotLesson.LessonFailure.empty; continue }
                return lesson
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as MascotLesson.LessonFailure {
                lastError = error
                if attempt == 0 { continue }
            } catch {
                throw error
            }
        }
        throw lastError
    }

    /// Thin lines every 0.1 of the width and height, numbered along the top and left edges, so a box
    /// on a drawing is read off the picture and not guessed.
    private static func drawGrid(over pixels: CGSize) {
        let line = NSColor(red: 1, green: 0.55, blue: 0.1, alpha: 0.55)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: max(9, min(14, pixels.height / 22)), weight: .semibold), .foregroundColor: NSColor(red: 1, green: 0.7, blue: 0.2, alpha: 1),
        ]
        for step in 1..<10 {
            let share = Double(step) / 10
            let x = pixels.width * share, y = pixels.height * (1 - share)
            line.setStroke()
            let vertical = NSBezierPath(), horizontal = NSBezierPath()
            vertical.move(to: NSPoint(x: x, y: 0)); vertical.line(to: NSPoint(x: x, y: pixels.height))
            horizontal.move(to: NSPoint(x: 0, y: y)); horizontal.line(to: NSPoint(x: pixels.width, y: y))
            vertical.lineWidth = 0.6; horizontal.lineWidth = 0.6
            vertical.stroke(); horizontal.stroke()
            let text = String(format: "%.1f", share)
            NSAttributedString(string: text, attributes: attributes).draw(at: NSPoint(x: x + 2, y: pixels.height - 16))
            NSAttributedString(string: text, attributes: attributes).draw(at: NSPoint(x: 2, y: y + 1))
        }
    }

    /// The picture the model sees: the question as the student sees it, on the panel's dark
    /// ground, at most 1 000 pixels wide.
    static func picture(of image: NSImage, grid: Bool = false) -> Data? {
        let size = image.size
        guard size.width > 8, size.height > 8 else { return nil }
        let scale = min(1, 1_000 / size.width)
        let pixels = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(pixels.width), pixelsHigh: Int(pixels.height), bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor(white: 0.1, alpha: 1).setFill()
        NSRect(origin: .zero, size: pixels).fill()
        image.draw(in: NSRect(origin: .zero, size: pixels), from: .zero, operation: .sourceOver, fraction: 1)
        if grid { drawGrid(over: pixels) }
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.72])
    }
}

/// Reads the beats out of a lesson reply while it streams in (`PartialJSON`) and puts them through
/// the guards. A beat is read once it is whole: when the next one has begun, or the reply is over.
final class LessonStreamReader {
    private var guards: MascotLesson.Stream
    /// Beats of the reply read so far, as the model wrote them.
    private var taken = 0
    private var readBytes = 0

    init(guards: MascotLesson.Stream) { self.guards = guards }

    /// The beats now ready to play, from the reply so far; `ended` once it is all in.
    func read(_ content: String, ended: Bool = false) -> [MascotLesson.Beat] {
        // Only a brace can close one beat or open the next: anything else is not worth parsing again.
        let added = content.utf8.dropFirst(readBytes)
        readBytes = content.utf8.count
        guard ended || added.contains(UInt8(ascii: "{")) || added.contains(UInt8(ascii: "}")) else { return [] }
        var ready: [MascotLesson.Beat] = []
        if let root = PartialJSON.value(of: content) as? [String: Any], let beats = root["beats"] as? [Any] {
            let whole = ended ? beats.count : beats.count - 1
            while taken < whole {
                if let object = beats[taken] as? [String: Any], JSONSerialization.isValidJSONObject(object),
                   let data = try? JSONSerialization.data(withJSONObject: object),
                   let beat = try? JSONDecoder().decode(MascotLesson.Beat.self, from: data) {
                    ready += guards.add(beat)
                }
                taken += 1
            }
        }
        if ended { ready += guards.finish() }
        return ready
    }

    /// The reply broke off: the beats read and still waiting are decided as they are.
    func finish() -> [MascotLesson.Beat] { guards.finish() }
}
