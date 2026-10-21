//
//  AnywherePanelTests.swift
//  LearnLayerTests
//

import AppKit
import SwiftUI
import Testing
@testable import LearnLayer

/// The stage over another app: the first click counts, and the click tap
/// decides from a copy of the window frames, never by asking the main thread.
@MainActor
struct AnywherePanelTests {
    @Test func stageTakesTheFirstClick() {
        let host = FirstClickHostingView(rootView: AnyView(Color.clear))
        #expect(host.acceptsFirstMouse(for: nil))
    }

    @Test func tapUsesTheKeptWindowFrames() {
        let monitor = ClickMonitor()
        monitor.ownWindowFrames = [CGRect(x: 100, y: 100, width: 200, height: 100)]
        #expect(monitor.landsOnOwnWindow(CGPoint(x: 150, y: 150)))
        #expect(!monitor.landsOnOwnWindow(CGPoint(x: 50, y: 50)))
        monitor.ownWindowFrames = []
        #expect(!monitor.landsOnOwnWindow(CGPoint(x: 150, y: 150)))
    }

    @Test func escapeFlagRoundTrips() {
        let monitor = ClickMonitor()
        monitor.interceptsEscape = true
        #expect(monitor.interceptsEscape)
        monitor.interceptsEscape = false
        #expect(!monitor.interceptsEscape)
    }
}
