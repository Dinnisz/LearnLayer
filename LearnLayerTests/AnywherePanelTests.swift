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

    /// Root cause of "⌥-click does nothing": LearnLayer's Home window, open but behind
    /// Preview, still counted as "own window", so every click on its rectangle was dropped.
    @Test func ownWindowBehindAnotherAppDoesNotSwallowTheClick() {
        let mine: Int32 = 10, preview: Int32 = 20
        let frame = CGRect(x: 0, y: 0, width: 500, height: 500)
        let point = CGPoint(x: 100, y: 100)
        let behind = [OwnWindowHit.Entry(number: 2, pid: preview, frame: frame, alpha: 1),
                      OwnWindowHit.Entry(number: 1, pid: mine, frame: frame, alpha: 1)]
        #expect(!OwnWindowHit.isOwn(point, frontToBack: behind, ownPID: mine, ownWindowNumbers: [1]))
        let front = Array(behind.reversed())
        #expect(OwnWindowHit.isOwn(point, frontToBack: front, ownPID: mine, ownWindowNumbers: [1]))
        // The see-through stage (not in the own numbers) never counts.
        let stage = [OwnWindowHit.Entry(number: 3, pid: mine, frame: frame, alpha: 1)] + behind
        #expect(!OwnWindowHit.isOwn(point, frontToBack: stage, ownPID: mine, ownWindowNumbers: [1]))
    }

    @Test func escapeFlagRoundTrips() {
        let monitor = ClickMonitor()
        monitor.interceptsEscape = true
        #expect(monitor.interceptsEscape)
        monitor.interceptsEscape = false
        #expect(!monitor.interceptsEscape)
    }

    @Test func tapIsNeverInstalledWithoutPermission() {
        let monitor = ClickMonitor()
        monitor.isTrusted = { false }
        #expect(!monitor.start())
        #expect(!monitor.isRunning)
    }

    @Test func failSafeVerdicts() {
        var health = TapHealth(lastBeat: 100)
        #expect(health.verdict(at: 101, trusted: true) == .healthy)
        #expect(health.verdict(at: 101, trusted: false) == .lostPermission)
        #expect(health.verdict(at: 104, trusted: true) == .unresponsive)
        health.noteTimeout(at: 100); health.noteTimeout(at: 101)
        #expect(!health.tooManyTimeouts(at: 101))
        health.noteTimeout(at: 102)
        #expect(health.verdict(at: 102, trusted: true) == .keptTimingOut)
        #expect(!health.tooManyTimeouts(at: 120))
    }

    /// MAP2 (TeX fonts with lost glyphs): Preview's text is garbled, and the Mac's reading of the same picture reads
    /// λ as 1, so no draft is shown until the model's reading arrives. Clean window text keeps the draft.
    @Test func noDraftWhenTheWindowTextIsGarbled() {
        let ocr = "5) (2.0) Sej& A E M3x3 (R) tal que PA (I) (2 - 1) (3 - 1)'. Escreva A-I como combin4ao lineu das"
        let screen = "5) (2.0)SejaA2M3 3(R)talquepA( )=(2 )(3 )2. EscrevaA 1 comocombinaÁ„olineardas matrizesA2;AeI,ecalculeopolinÛmiocaracterÌsticodeA 1"
        #expect(AnywhereController.draftText(ocr: ocr, screen: screen) == nil)
        let clean = "Qual é a capital de Portugal? Justifique a sua resposta."
        #expect(AnywhereController.draftText(ocr: clean, screen: clean) == clean)
    }
}
