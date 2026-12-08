// The C boundary to Rust (`src-tauri/src/platform/macos/native.rs`). Only C types cross it: numbers, booleans,
// pointers, and text as a UTF-8 JSON string made with `strdup` that Rust gives back to `ll_free`.

import AppKit
import ApplicationServices
import Foundation
import WebKit

/// `nil` stays `nil`; anything else becomes a JSON string Rust owns until it calls `ll_free`.
func jsonString(_ value: Any?) -> UnsafeMutablePointer<CChar>? {
    guard let value, JSONSerialization.isValidJSONObject(value),
          let data = try? JSONSerialization.data(withJSONObject: value),
          let text = String(data: data, encoding: .utf8)
    else { return nil }
    return strdup(text)
}

/// A rectangle in global pixels (top-left origin), as the interface reads every frame: points times `scale`.
func pixelRect(_ rect: CGRect, scale: Double) -> [String: Double] {
    [
        "x": Double(rect.minX) * scale, "y": Double(rect.minY) * scale,
        "width": Double(rect.width) * scale, "height": Double(rect.height) * scale,
    ]
}

@_cdecl("ll_free")
public func llFree(_ pointer: UnsafeMutableRawPointer?) {
    free(pointer)
}

// MARK: Permissions

/// Accessibility (⌥-click needs it to see clicks and read other apps). With `prompt`, the system's own dialog
/// leading to System Settings › Privacy & Security › Accessibility, as `AccessibilityReader.requestTrust`.
@_cdecl("ll_accessibility_trusted")
public func llAccessibilityTrusted(_ prompt: Bool) -> Bool {
    if prompt {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }
    return AXIsProcessTrusted()
}

/// Screen Recording (a window's picture for the OCR). With `request`, the system's prompt (`ScreenGrab.requestAccess`).
@_cdecl("ll_screen_capture_allowed")
public func llScreenCaptureAllowed(_ request: Bool) -> Bool {
    if CGPreflightScreenCaptureAccess() { return true }
    return request ? CGRequestScreenCaptureAccess() : false
}

// MARK: Windows of this app

/// The window server's number of one of this app's windows (an `NSWindow*` from Tauri).
@_cdecl("ll_window_number")
public func llWindowNumber(_ window: UnsafeMutableRawPointer?) -> Int {
    guard let window else { return 0 }
    let nsWindow = Unmanaged<NSWindow>.fromOpaque(window).takeUnretainedValue()
    return nsWindow.windowNumber
}

/// The stage over another app (`AnywhereController.makePanel`): above ordinary windows, on every Space and over a
/// full-screen app, and not hidden when another app is active.
@_cdecl("ll_configure_overlay")
public func llConfigureOverlay(_ window: UnsafeMutableRawPointer?) {
    guard let window else { return }
    let nsWindow = Unmanaged<NSWindow>.fromOpaque(window).takeUnretainedValue()
    onMain {
        nsWindow.level = .floating
        nsWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        nsWindow.hidesOnDeactivate = false
        nsWindow.hasShadow = false
        nsWindow.isOpaque = false
        nsWindow.backgroundColor = .clear
        // As `panel.appearance = NSAppearance(named: .darkAqua)` in AnywhereController.makePanel: the `.hudWindow`
        // material is a dark grey even when the Mac is in light mode (a pale one made the white text hard to read).
        nsWindow.appearance = NSAppearance(named: .darkAqua)
    }
}

/// The material window-vibrancy added, dark too: its effect view is given the dark appearance itself, so it does
/// not follow the system's light one.
@_cdecl("ll_darken_material")
public func llDarkenMaterial(_ window: UnsafeMutableRawPointer?) {
    guard let window else { return }
    let nsWindow = Unmanaged<NSWindow>.fromOpaque(window).takeUnretainedValue()
    onMain {
        let dark = NSAppearance(named: .darkAqua)
        nsWindow.appearance = dark
        func darken(_ view: NSView) {
            if let effect = view as? NSVisualEffectView {
                effect.appearance = dark
                effect.material = .hudWindow
                effect.blendingMode = .behindWindow
                effect.state = .active
            }
            view.subviews.forEach(darken)
        }
        if let content = nsWindow.contentView { darken(content.superview ?? content) }
    }
}

/// The stage as the Swift app's `StagePanel`: a panel that takes the keyboard without making LearnLayer the active
/// app, so the app below keeps its menu bar and ⌘-Tab place (I3 of the Mac report). The window Tauri made is turned
/// into this panel class in place, the way tauri-nspanel does it.
final class StagePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// The frame the app gives is the one it gets. AppKit pulls a window that reaches under the menu bar down to the
    /// work area the first time it is ordered on screen, so the first stage after launch started a few points lower
    /// than the next ones, below the bar, with a thin unblurred strip between them (2026-12-08). The stage reaches
    /// under the menu bar on purpose (`UNDER_MENU_BAR` in overlay.rs).
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        frameRect
    }
}

@_cdecl("ll_make_stage_panel")
public func llMakeStagePanel(_ window: UnsafeMutableRawPointer?) {
    guard let window else { return }
    let nsWindow = Unmanaged<NSWindow>.fromOpaque(window).takeUnretainedValue()
    onMain {
        guard !(nsWindow is StagePanel) else { return }
        object_setClass(nsWindow, StagePanel.self)
        nsWindow.styleMask.insert(.nonactivatingPanel)
        // The style bit set after the window exists does not reach the window server: a click on the stage still made
        // LearnLayer the active app (Mac report B). AppKit's own switch for it, when this macOS has it.
        let prevents = NSSelectorFromString("_setPreventsActivation:")
        if nsWindow.responds(to: prevents) {
            typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(nsWindow.method(for: prevents), to: Setter.self)(nsWindow, prevents, true)
        }
        if let panel = nsWindow as? NSPanel {
            panel.becomesKeyOnlyIfNeeded = false
            panel.isFloatingPanel = true
            panel.worksWhenModal = true
        }
        nsWindow.level = .floating
        nsWindow.hidesOnDeactivate = false
    }
}

/// The keyboard to the stage without activating LearnLayer: key panel, and its web view first responder.
@_cdecl("ll_take_keyboard")
public func llTakeKeyboard(_ window: UnsafeMutableRawPointer?) {
    guard let window else { return }
    let nsWindow = Unmanaged<NSWindow>.fromOpaque(window).takeUnretainedValue()
    onMain {
        nsWindow.makeKeyAndOrderFront(nil)
        func web(_ view: NSView) -> WKWebView? {
            if let web = view as? WKWebView { return web }
            for sub in view.subviews { if let found = web(sub) { return found } }
            return nil
        }
        if let content = nsWindow.contentView, let webView = web(content) {
            nsWindow.makeFirstResponder(webView)
        }
    }
}

/// Runs `work` on the main thread: now when already there, else queued (never waited for: the main thread may be
/// waiting on the caller).
func onMain(_ work: @escaping () -> Void) {
    if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
}

/// Gives the keyboard back to app `pid` (the one the stage was opened over).
@_cdecl("ll_activate_pid")
public func llActivatePID(_ pid: Int32) {
    onMain {
        NSRunningApplication(processIdentifier: pid)?.activate(options: [])
    }
}
