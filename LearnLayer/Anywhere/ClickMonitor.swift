//
//  ClickMonitor.swift
//  LearnLayer
//

import AppKit
import CoreGraphics
import os

private let clickLog = Logger(subsystem: "si.learnlayer.LearnLayer", category: "ClickMonitor")

/// Watches for ⌥-click anywhere on the Mac. That click is kept from the app
/// underneath (no link opens, no text is selected) and handed to LearnLayer;
/// every other click passes straight through. Nothing else is read.
///
/// The tap runs on its own thread, never the main one: a session event tap
/// holds every click and key press on the Mac until it answers, so a busy main
/// thread (a heavy stage being drawn) would freeze the whole computer's input.
/// The callback only reads values kept under a lock.
final class ClickMonitor: @unchecked Sendable {
    static let shared = ClickMonitor()

    /// Called on the main thread with the click's global point (top-left origin).
    var onOptionClick: ((CGPoint) -> Void)?
    /// Clicks on LearnLayer's own windows are left alone. Asked on the main
    /// thread to refresh `ownWindowFrames`, never from the tap.
    var isOwnWindow: ((CGPoint) -> Bool)?
    /// LearnLayer's own windows (top-left global points), as the tap sees them.
    var ownWindowFrames: [CGRect] {
        get { lock.withLock { _ownWindowFrames } }
        set { lock.withLock { _ownWindowFrames = newValue } }
    }
    /// Window numbers of those same windows, to tell them from the stage in the window server's list.
    var ownWindowNumbers: Set<Int> {
        get { lock.withLock { _ownWindowNumbers } }
        set { lock.withLock { _ownWindowNumbers = newValue } }
    }
    /// While the stage is over another app, Esc is LearnLayer's, whichever
    /// app has the keyboard.
    var interceptsEscape: Bool {
        get { lock.withLock { _interceptsEscape } }
        set { lock.withLock { _interceptsEscape = newValue } }
    }
    var onEscape: (() -> Void)?
    /// Called on the main thread when the fail-safe pulled the tap (permission
    /// gone, tap thread stuck, or the system kept timing it out).
    var onFailSafe: ((TapHealth.Verdict) -> Void)?
    /// Whether this process may filter input right now. Read again every second.
    var isTrusted: () -> Bool = { AXIsProcessTrusted() }
    /// Settings › Permissions can turn ⌥-click off; then no tap is installed at all.
    var isAllowedByUser: () -> Bool = { AppPreferences.standard.anywhereEnabled }

    private var health = TapHealth()
    private var watchdog: Timer?

    private let lock = NSLock()
    private var _ownWindowFrames: [CGRect] = []
    private var _ownWindowNumbers: Set<Int> = []
    private var _interceptsEscape = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var tapRunLoop: CFRunLoop?
    /// The ⌥-click's mouse-up must be kept from the app too (tap thread only).
    /// Expires so a lost mouse-up can never leave clicks being eaten.
    fileprivate var swallowsMouseUpUntil: TimeInterval = 0

    /// Whether a click at `point` (top-left global) lands on one of LearnLayer's windows.
    func landsOnOwnWindow(_ point: CGPoint) -> Bool {
        ownWindowFrames.contains { $0.contains(point) }
    }

    /// Like `landsOnOwnWindow`, but only when one of LearnLayer's windows is what the
    /// click would really hit. A window of ours that is open but behind another app's
    /// (Preview over the Home window) still has its frame here; going by frames alone
    /// every ⌥-click inside that rectangle was dropped, with nothing said.
    func landsOnVisibleOwnWindow(_ point: CGPoint) -> Bool {
        guard landsOnOwnWindow(point) else { return false }
        let numbers = ownWindowNumbers
        // Not known yet: trust the frames.
        guard !numbers.isEmpty else { return true }
        return OwnWindowHit.isOwn(point, frontToBack: OwnWindowHit.onScreenWindows(), ownPID: getpid(), ownWindowNumbers: numbers)
    }

    var isRunning: Bool { tap != nil }

    /// Needs the Accessibility permission; false when it isn't granted yet.
    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }
        let allowed = isAllowedByUser()
        let trusted = isTrusted()
        clickLog.info("start: anywhereEnabled=\(allowed, privacy: .public) AXIsProcessTrusted=\(trusted, privacy: .public)")
        guard allowed else { return false }
        // Without the permission (or with a stale one after a rebuild) an
        // active tap must never be installed: it can hold the Mac's input.
        guard trusted else { return false }
        let mask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue) | (1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(mask), callback: clickCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            clickLog.error("start: CGEvent.tapCreate returned nil")
            return false
        }
        clickLog.info("start: tap created")
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.source = source
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            let loop = CFRunLoopGetCurrent()
            self?.tapRunLoop = loop
            CFRunLoopAddSource(loop, source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "LearnLayer.ClickMonitor"
        thread.qualityOfService = .userInteractive
        thread.start()
        guard ready.wait(timeout: .now() + 2) == .success else {
            clickLog.error("start: tap thread did not become ready in 2s")
            stop()
            return false
        }
        clickLog.info("start: tap enabled=\(CGEvent.tapIsEnabled(tap: tap), privacy: .public)")
        lock.withLock { health = TapHealth(lastBeat: ProcessInfo.processInfo.systemUptime) }
        startWatchdog()
        return true
    }

    func stop() {
        watchdog?.invalidate()
        watchdog = nil
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source, let tapRunLoop {
            CFRunLoopRemoveSource(tapRunLoop, source, .commonModes)
            CFRunLoopStop(tapRunLoop)
        }
        tap = nil
        source = nil
        tapRunLoop = nil
    }

    /// The system turned the tap off (it answered too slowly, or the user
    /// pressed the secure-input keys): turn it on again, unless it keeps
    /// happening, then leave it off for the watchdog to clean up.
    fileprivate func tapWasDisabled() {
        let now = ProcessInfo.processInfo.systemUptime
        let keepOff = lock.withLock { () -> Bool in
            health.noteTimeout(at: now)
            return health.tooManyTimeouts(at: now)
        }
        // Permission taken away while running: never turn the tap back on;
        // pull it now instead of waiting for the watchdog.
        clickLog.error("tap disabled by the system; keepOff=\(keepOff, privacy: .public)")
        if keepOff || !isTrusted() {
            DispatchQueue.main.async { [weak self] in self?.check() }
            return
        }
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    /// Every second on the main thread: the permission is still there, the
    /// tap thread still answers, the system isn't fighting the tap. Otherwise
    /// the tap goes, so input can never stay held.
    private func startWatchdog() {
        watchdog?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.check() }
        RunLoop.main.add(timer, forMode: .common)
        watchdog = timer
    }

    private func check() {
        guard tap != nil else { return }
        if let loop = tapRunLoop {
            CFRunLoopPerformBlock(loop, CFRunLoopMode.commonModes.rawValue) { [weak self] in
                guard let self else { return }
                let now = ProcessInfo.processInfo.systemUptime
                self.lock.withLock { self.health.lastBeat = now }
            }
            CFRunLoopWakeUp(loop)
        }
        let now = ProcessInfo.processInfo.systemUptime
        let trusted = isTrusted()
        let verdict = lock.withLock { health.verdict(at: now, trusted: trusted) }
        guard verdict != .healthy else { return }
        clickLog.error("fail-safe pulled the tap: \(String(describing: verdict), privacy: .public) trusted=\(trusted, privacy: .public)")
        stop()
        onFailSafe?(verdict)
    }
}

/// Kept tiny: the system disables a tap that answers slowly.
private func clickCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<ClickMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        monitor.tapWasDisabled()
    case .leftMouseDown:
        let flags = event.flags
        guard flags.contains(.maskAlternate) else { break }
        let point = event.location
        if flags.contains(.maskCommand) || flags.contains(.maskControl) || flags.contains(.maskShift) {
            clickLog.info("option-click ignored: other modifiers \(flags.rawValue, privacy: .public)")
        } else if monitor.landsOnVisibleOwnWindow(point) {
            clickLog.info("option-click ignored: lands on own window at \(point.x, privacy: .public),\(point.y, privacy: .public) frames=\(String(describing: monitor.ownWindowFrames), privacy: .public)")
        } else {
            clickLog.info("option-click received at \(point.x, privacy: .public),\(point.y, privacy: .public)")
            monitor.swallowsMouseUpUntil = ProcessInfo.processInfo.systemUptime + 2
            DispatchQueue.main.async { monitor.onOptionClick?(point) }
            return nil
        }
    case .keyDown:
        if event.getIntegerValueField(.keyboardEventKeycode) == 53 {
            let intercepts = monitor.interceptsEscape
            clickLog.info("escape pressed: intercepted=\(intercepts, privacy: .public)")
            if intercepts {
                DispatchQueue.main.async { monitor.onEscape?() }
                return nil
            }
        }
    case .leftMouseUp:
        if monitor.swallowsMouseUpUntil > 0 {
            let swallow = ProcessInfo.processInfo.systemUptime < monitor.swallowsMouseUpUntil
            monitor.swallowsMouseUpUntil = 0
            if swallow { return nil }
        }
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}

/// Which window a click would hit, from the window server's front-to-back list.
/// Kept apart so it can be tested.
enum OwnWindowHit {
    struct Entry: Equatable {
        var number: Int
        var pid: Int32
        var frame: CGRect
        var alpha: Double
    }

    /// The topmost window under `point` decides. LearnLayer's own windows that are
    /// not in `ownWindowNumbers` (the see-through stage) are skipped, as are
    /// invisible windows.
    static func isOwn(_ point: CGPoint, frontToBack: [Entry], ownPID: Int32, ownWindowNumbers: Set<Int>) -> Bool {
        for entry in frontToBack where entry.alpha > 0.01 && entry.frame.contains(point) {
            if entry.pid == ownPID { if ownWindowNumbers.contains(entry.number) { return true } else { continue } }
            return false
        }
        return false
    }

    static func onScreenWindows() -> [Entry] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap { info in
            guard let number = info[kCGWindowNumber as String] as? Int,
                  let pid = info[kCGWindowOwnerPID as String] as? Int32,
                  let bounds = info[kCGWindowBounds as String] as? [String: CGFloat],
                  let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return nil }
            return Entry(number: number, pid: pid, frame: frame, alpha: info[kCGWindowAlpha as String] as? Double ?? 1)
        }
    }
}

/// The fail-safe's bookkeeping, kept apart so it can be tested.
struct TapHealth: Equatable {
    enum Verdict: Equatable { case healthy, lostPermission, unresponsive, keptTimingOut }
    var lastBeat: TimeInterval = 0
    var timeouts: [TimeInterval] = []
    static let staleAfter: TimeInterval = 3
    static let timeoutWindow: TimeInterval = 10
    static let maxTimeouts = 3

    mutating func noteTimeout(at now: TimeInterval) {
        timeouts = timeouts.filter { now - $0 < Self.timeoutWindow } + [now]
    }
    func tooManyTimeouts(at now: TimeInterval) -> Bool {
        timeouts.filter { now - $0 < Self.timeoutWindow }.count >= Self.maxTimeouts
    }
    func verdict(at now: TimeInterval, trusted: Bool) -> Verdict {
        if !trusted { return .lostPermission }
        if tooManyTimeouts(at: now) { return .keptTimingOut }
        if now - lastBeat > Self.staleAfter { return .unresponsive }
        return .healthy
    }
}
