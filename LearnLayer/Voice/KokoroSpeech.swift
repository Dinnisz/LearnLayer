//
//  KokoroSpeech.swift
//  LearnLayer
//

import Foundation
import os

private let kokoroLog = Logger(subsystem: "LearnLayer", category: "KokoroSpeech")

/// The English voice: Kokoro "af_heart", run on this Mac by a small Python helper
/// (`kokoro_speak.py`) that stays loaded, so each sentence takes about a second and a half
/// (faster than it is said, so the next is ready when one ends). Free; nothing is sent anywhere.
/// Needs a Kokoro install: a folder with `.venv/bin/python` (kokoro_onnx, soundfile) and
/// `models/kokoro-v1.0.onnx`, `models/voices-v1.0.bin`; the `kokoroRoot` default points at it.
/// Without one, or if it fails or is slow, `wav` returns nil and the Mac's English voice speaks.
actor KokoroSpeech {
    static let shared = KokoroSpeech()

    static let rootKey = "kokoroRoot"
    static let defaultRoot = "/Users/dinissantos/Documents/Projetos/nexo-voice-experiments/kokoro-en-compare"
    /// Loading takes about two seconds the first time; a sentence about one and a half.
    static let timeout: Duration = .seconds(12)

    struct Install: Equatable {
        let python: String, model: String, voices: String
    }

    /// The install under `root`, or nil when a file is missing.
    nonisolated static func install(root: String, exists: (String) -> Bool = FileManager.default.fileExists(atPath:)) -> Install? {
        let found = Install(
            python: root + "/.venv/bin/python",
            model: root + "/models/kokoro-v1.0.onnx",
            voices: root + "/models/voices-v1.0.bin"
        )
        return [found.python, found.model, found.voices].allSatisfy(exists) ? found : nil
    }

    /// Off under tests: they never start a process.
    nonisolated static var available: Bool {
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil,
              NSClassFromString("XCTestCase") == nil else { return false }
        let root = UserDefaults.standard.string(forKey: rootKey) ?? defaultRoot
        return install(root: root) != nil && Bundle.main.path(forResource: "kokoro_speak", ofType: "py") != nil
    }

    private var process: Process?
    private var input: FileHandle?
    private var lines: AsyncLineSequence<FileHandle.AsyncBytes>.AsyncIterator?
    private var broken = false

    /// Starts the helper now, so the first sentence does not wait for the model to load.
    func warm() async {
        _ = await wav("")
    }

    /// The request before this one: the helper answers one sentence at a time, in order.
    private var tail: Task<Void, Never>?

    /// `text` said by Kokoro Heart as wav data, or nil (no install, an error, or too slow).
    /// Sentences asked for together are made one after another, in the order asked.
    func wav(_ text: String) async -> Data? {
        let previous = tail
        let job = Task { () -> Data? in
            await previous?.value
            return await self.make(text)
        }
        tail = Task { _ = await job.value }
        return await job.value
    }

    private func make(_ text: String) async -> Data? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard await start(), !text.isEmpty else { return nil }
        let out = FileManager.default.temporaryDirectory
            .appendingPathComponent("learnlayer-kokoro-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: out) }
        guard let request = try? JSONSerialization.data(withJSONObject: ["text": text, "out": out.path]) else { return nil }
        do {
            try input?.write(contentsOf: request + Data("\n".utf8))
        } catch {
            stop("write failed")
            return nil
        }
        guard let reply = await nextLine() else { return nil }
        guard reply == "ok" else {
            kokoroLog.notice("kokoro: \(reply, privacy: .public)")
            return nil
        }
        return try? Data(contentsOf: out)
    }

    private func start() async -> Bool {
        if process?.isRunning == true { return true }
        guard !broken, Self.available,
              let install = Self.install(root: UserDefaults.standard.string(forKey: Self.rootKey) ?? Self.defaultRoot),
              let script = Bundle.main.path(forResource: "kokoro_speak", ofType: "py") else { return false }
        let task = Process()
        task.executableURL = URL(fileURLWithPath: install.python)
        task.arguments = [script, install.model, install.voices]
        let stdin = Pipe(), stdout = Pipe()
        task.standardInput = stdin
        task.standardOutput = stdout
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
        } catch {
            broken = true
            kokoroLog.notice("kokoro did not start: \(error.localizedDescription, privacy: .public)")
            return false
        }
        process = task
        input = stdin.fileHandleForWriting
        lines = stdout.fileHandleForReading.bytes.lines.makeAsyncIterator()
        guard await nextLine() == "ready" else {
            broken = true
            stop("not ready")
            return false
        }
        return true
    }

    /// The helper's next line, or nil after `timeout` (the helper is then stopped).
    private func nextLine() async -> String? {
        guard var iterator = lines else { return nil }
        lines = nil
        // A read in flight ends only when the helper does, so a timeout stops the helper.
        nonisolated(unsafe) let running = process
        let result: (String?, AsyncLineSequence<FileHandle.AsyncBytes>.AsyncIterator)? = await withTaskGroup(
            of: (String?, AsyncLineSequence<FileHandle.AsyncBytes>.AsyncIterator)?.self
        ) { group in
            group.addTask {
                let line = try? await iterator.next()
                return (line, iterator)
            }
            group.addTask {
                try? await Task.sleep(for: Self.timeout)
                if !Task.isCancelled { running?.terminate() }
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        guard let result, let line = result.0 else {
            stop("timed out or closed")
            return nil
        }
        lines = result.1
        return line
    }

    private func stop(_ reason: String) {
        kokoroLog.notice("kokoro stopped: \(reason, privacy: .public)")
        process?.terminate()
        process = nil
        input = nil
        lines = nil
    }
}
