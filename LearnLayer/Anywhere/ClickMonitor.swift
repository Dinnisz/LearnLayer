//
//  ClickMonitor.swift
//  LearnLayer
//

import AppKit
import CoreGraphics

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
    /// While the stage is over another app, Esc is LearnLayer's, whichever
    /// app has the keyboard.
    var interceptsEscape: Bool {
        get { lock.withLock { _interceptsEscape } }
        set { lock.withLock { _interceptsEscape = newValue } }
    }
    var onEscape: (() -> Void)?

    private let lock = NSLock()
    private var _ownWindowFrames: [CGRect] = []
    private var _interceptsEscape = false
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var tapRunLoop: CFRunLoop?
    /// The ⌥-click's mouse-up must be kept from the app too (tap thread only).
    fileprivate var swallowsNextMouseUp = false

    /// Whether a click at `point` (top-left global) lands on one of LearnLayer's windows.
    func landsOnOwnWindow(_ point: CGPoint) -> Bool {
        ownWindowFrames.contains { $0.contains(point) }
    }

    var isRunning: Bool { tap != nil }

    /// Needs the Accessibility permission; false when it isn't granted yet.
    @discardableResult
    func start() -> Bool {
        guard tap == nil else { return true }
        let mask = (1 << CGEventType.leftMouseDown.rawValue) | (1 << CGEventType.leftMouseUp.rawValue) | (1 << CGEventType.keyDown.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(mask), callback: clickCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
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
        ready.wait()
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source, let tapRunLoop {
            CFRunLoopRemoveSource(tapRunLoop, source, .commonModes)
            CFRunLoopStop(tapRunLoop)
        }
        tap = nil
        source = nil
        tapRunLoop = nil
    }

    fileprivate func reenable() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }
}

/// Kept tiny: the system disables a tap that answers slowly.
private func clickCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let monitor = Unmanaged<ClickMonitor>.fromOpaque(userInfo).takeUnretainedValue()
    switch type {
    case .tapDisabledByTimeout, .tapDisabledByUserInput:
        monitor.reenable()
    case .leftMouseDown:
        let flags = event.flags
        if flags.contains(.maskAlternate), !flags.contains(.maskCommand), !flags.contains(.maskControl), !flags.contains(.maskShift),
           !monitor.landsOnOwnWindow(event.location) {
            let point = event.location
            monitor.swallowsNextMouseUp = true
            DispatchQueue.main.async { monitor.onOptionClick?(point) }
            return nil
        }
    case .keyDown:
        if monitor.interceptsEscape, event.getIntegerValueField(.keyboardEventKeycode) == 53 {
            DispatchQueue.main.async { monitor.onEscape?() }
            return nil
        }
    case .leftMouseUp:
        if monitor.swallowsNextMouseUp {
            monitor.swallowsNextMouseUp = false
            return nil
        }
    default:
        break
    }
    return Unmanaged.passUnretained(event)
}
