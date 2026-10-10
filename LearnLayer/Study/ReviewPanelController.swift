//
//  ReviewPanelController.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The review panel opened from the notch pill: a dark, centred panel that
/// goes through today's cards. `Esc` closes it.
final class ReviewPanelController {
    private var panel: NSPanel?

    var window: NSWindow? { panel }

    func show() {
        let panel = self.panel ?? makePanel()
        panel.contentView = NSHostingView(rootView: ReviewView(store: StudyStore.shared) { [weak self] in
            self?.panel?.orderOut(nil)
        })
        panel.center()
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        self.panel = panel
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 620, height: 540),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        return panel
    }
}
