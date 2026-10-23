//
//  TalkKeyProbe.swift
//  LearnLayer
//

#if DEBUG
import ApplicationServices
import CoreGraphics
import Foundation

/// `-talkKeyProbe <file>`: writes what macOS says about the global talk key's permission and whether a
/// listen-only tap on `flagsChanged` can be created, then exits. No prompt is triggered (no Request call)
/// unless `-talkKeyProbeRequest` is also given.
enum TalkKeyProbe {
    static var outputPath: String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-talkKeyProbe"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }

    @MainActor
    static func runIfRequested() {
        guard let path = outputPath else { return }
        var lines: [String] = []
        lines.append("bundle: \(Bundle.main.bundlePath)")
        lines.append("AXIsProcessTrusted: \(AXIsProcessTrusted())")
        lines.append("CGPreflightListenEventAccess: \(CGPreflightListenEventAccess())")
        lines.append("CGPreflightScreenCaptureAccess: \(CGPreflightScreenCaptureAccess())")
        if ProcessInfo.processInfo.arguments.contains("-talkKeyProbeRequest") {
            lines.append("CGRequestListenEventAccess: \(CGRequestListenEventAccess())")
            lines.append("after request, preflight: \(CGPreflightListenEventAccess())")
        }
        let monitor = GlobalTalkKeyMonitor()
        let state = monitor.startIfAllowed()
        lines.append("startIfAllowed (preflight-gated): \(state.rawValue)")
        // The tap itself, ignoring the preflight gate: does macOS create it anyway?
        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        let raw = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: { _, _, event, _ in Unmanaged.passUnretained(event) }, userInfo: nil
        )
        lines.append("raw CGEvent.tapCreate(listenOnly, flagsChanged): \(raw == nil ? "nil (refused)" : "created")")
        if let raw { CFMachPortInvalidate(raw) }
        monitor.stop()
        let text = lines.joined(separator: "\n") + "\n"
        try? text.write(toFile: path, atomically: true, encoding: .utf8)
        DebugExit.finish(text)
    }

    /// `-talkChordWatch <file>`: starts the real monitor and logs each begin/end for 15 s, to check
    /// the tap end to end with the key chord pressed (by hand, or by `.night/postchord`).
    @MainActor
    static func watchIfRequested() {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-talkChordWatch"), index + 1 < arguments.count else { return }
        let path = arguments[index + 1]
        let start = Date()
        func log(_ text: String) {
            let line = String(format: "%.3f %@\n", Date().timeIntervalSince(start), text)
            if let handle = FileHandle(forWritingAtPath: path) { handle.seekToEndOfFile(); handle.write(Data(line.utf8)); try? handle.close() }
        }
        FileManager.default.createFile(atPath: path, contents: nil)
        log("state=\(GlobalTalkKeyMonitor.shared.startIfAllowed(ignoringPreflight: arguments.contains("-talkChordWatchForce")).rawValue) preflight=\(CGPreflightListenEventAccess()) ax=\(AXIsProcessTrusted())")
        NotificationCenter.default.addObserver(forName: .talkChordBegan, object: nil, queue: .main) { _ in log("BEGAN") }
        NotificationCenter.default.addObserver(forName: .talkChordEnded, object: nil, queue: .main) { _ in log("ENDED") }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { DebugExit.finish("watch done") }
    }
}
#endif
