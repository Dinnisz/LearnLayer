//
//  TalkChord.swift
//  LearnLayer
//

import AppKit
import CoreGraphics

/// The global talk key: Control + Option held together. Option alone stays the ⌥-click key.
nonisolated enum TalkChord {
    /// A brief Option on the way to an ⌥-click must never open the microphone.
    static let holdDelay: Duration = .milliseconds(120)

    /// Held while control and option are down and command and shift are not.
    static func isHeld(control: Bool, option: Bool, command: Bool, shift: Bool) -> Bool {
        control && option && !command && !shift
    }

    static func isHeld(_ flags: CGEventFlags) -> Bool {
        isHeld(
            control: flags.contains(.maskControl), option: flags.contains(.maskAlternate),
            command: flags.contains(.maskCommand), shift: flags.contains(.maskShift)
        )
    }

    static func isHeld(_ flags: NSEvent.ModifierFlags) -> Bool {
        isHeld(
            control: flags.contains(.control), option: flags.contains(.option),
            command: flags.contains(.command), shift: flags.contains(.shift)
        )
    }
}

extension Notification.Name {
    /// Control + Option has been held past the delay: start listening.
    static let talkChordBegan = Notification.Name("LearnLayer.talkChordBegan")
    /// The chord was released after `talkChordBegan`: send what was said.
    static let talkChordEnded = Notification.Name("LearnLayer.talkChordEnded")
}

/// Turns raw "is the chord down" readings into one begin and one end, after the hold delay.
/// The global tap and the in-app monitor both feed it, so a press seen by both counts once.
@MainActor
final class TalkChordTracker {
    static let shared = TalkChordTracker()

    private(set) var isActive = false
    private var pending: Task<Void, Never>?
    private let delay: Duration
    private let center: NotificationCenter

    init(delay: Duration = TalkChord.holdDelay, center: NotificationCenter = .default) {
        self.delay = delay
        self.center = center
    }

    func update(held: Bool) {
        if held {
            guard !isActive, pending == nil else { return }
            pending = Task { [weak self, delay] in
                try? await Task.sleep(for: delay)
                guard !Task.isCancelled, let self else { return }
                self.pending = nil
                self.isActive = true
                self.center.post(name: .talkChordBegan, object: nil)
            }
        } else {
            pending?.cancel()
            pending = nil
            if isActive {
                isActive = false
                center.post(name: .talkChordEnded, object: nil)
            }
        }
    }
}

/// A listen-only event tap on `flagsChanged`. It needs Input Monitoring (not Accessibility) and,
/// being passive, can never hold or delay the Mac's input. The ⌥-click tap is a separate, active tap.
@MainActor
final class GlobalTalkKeyMonitor {
    static let shared = GlobalTalkKeyMonitor()

    enum State: String, Sendable {
        case stopped
        /// Input Monitoring is not allowed (yet): no tap was created.
        case notAllowed
        /// macOS said yes but the tap could not be created.
        case tapFailed
        case running
    }

    private(set) var state: State = .stopped
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private let tracker: TalkChordTracker

    init(tracker: TalkChordTracker = .shared) {
        self.tracker = tracker
    }

    var isRunning: Bool { state == .running }

    /// Creates the tap when Input Monitoring is allowed. Never asks: the permissions step asks.
    @discardableResult
    func startIfAllowed(ignoringPreflight: Bool = false) -> State {
        if tap != nil { return state }
        guard ignoringPreflight || CGPreflightListenEventAccess() else {
            state = .notAllowed
            return state
        }
        let mask = CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let monitor = Unmanaged<GlobalTalkKeyMonitor>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                DispatchQueue.main.async { MainActor.assumeIsolated { monitor.reenable() } }
            } else if type == .flagsChanged {
                let held = TalkChord.isHeld(event.flags)
                DispatchQueue.main.async { MainActor.assumeIsolated { monitor.tracker.update(held: held) } }
            }
            return Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap, options: .listenOnly,
            eventsOfInterest: mask, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            state = .tapFailed
            return state
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.tap = tap
        self.source = source
        state = .running
        return state
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
        tracker.update(held: false)
        state = .stopped
    }

    private func reenable() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }
}
