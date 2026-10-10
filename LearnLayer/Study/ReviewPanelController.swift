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
        present(ReviewView(store: StudyStore.shared, onOpen: openHandler) { [weak self] in
            self?.panel?.orderOut(nil)
        })
    }

    func showWeakSpots() {
        present(WeakSpotsView(store: StudyStore.shared, onOpen: openHandler) { [weak self] in
            self?.panel?.orderOut(nil)
        })
    }

    /// Opens a card's PDF in the reading window, when one can show it.
    private var openHandler: ((ReviewCard) -> Void)? {
        guard let reader = NotchPillController.shared.island.reader else { return nil }
        return { [weak self, weak reader] card in
            if reader?.show(card) == true { self?.panel?.orderOut(nil) }
        }
    }

    private func present(_ view: some View) {
        let panel = self.panel ?? makePanel()
        panel.contentView = NSHostingView(rootView: view)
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
