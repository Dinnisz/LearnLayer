//
//  ClickMonitor.swift
//  LearnLayer
//

import AppKit
import CoreGraphics

/// Watches for ⌥-click anywhere on the Mac. That click is kept from the app
/// underneath (no link opens, no text is selected) and handed to LearnLayer;
/// every other click passes straight through. Nothing else is read.
final class ClickMonitor {
    static let shared = ClickMonitor()

    /// Called on the main thread with the click's global point (top-left origin).
    var onOptionClick: ((CGPoint) -> Void)?
    /// Clicks on LearnLayer's own windows are left alone.
    var isOwnWindow: ((CGPoint) -> Bool)?
    /// While the stage is over another app, Esc is LearnLayer's, whichever
    /// app has the keyboard.
    var interceptsEscape = false
    var onEscape: (() -> Void)?

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    /// The ⌥-click's mouse-up must be kept from the app too.
    fileprivate var swallowsNextMouseUp = false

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
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        return true
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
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
           monitor.isOwnWindow?(event.location) != true {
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
