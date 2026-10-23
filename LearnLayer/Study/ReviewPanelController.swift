//
//  ReviewPanelController.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Posted when Today needs a reader window to open a paper (no reader is attached).
extension Notification.Name {
    static let learnLayerOpenStudy = Notification.Name("LearnLayer.openStudy")
}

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

    func showToday() {
        present(TodayOverviewView(
            store: StudyStore.shared,
            onReview: { [weak self] in self?.show() },
            onWeakSpots: { [weak self] in self?.showWeakSpots() },
            onOpenDocument: { [weak self] name in self?.openDocument(named: name) },
            onClose: { [weak self] in self?.panel?.orderOut(nil) }
        ))
    }

    /// Opens a card's PDF in the reading window, or asks a reader window to appear.
    private var openHandler: ((ReviewCard) -> Void)? {
        { [weak self] card in
            StudyOpener.open(card)
            self?.panel?.orderOut(nil)
        }
    }

    private func openDocument(named name: String) {
        StudyOpener.openDocument(named: name)
        panel?.orderOut(nil)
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

/// Opens a study card or a document in the reading window; shared by the floating panels and the LearnLayer window.
@MainActor
enum StudyOpener {
    static func open(_ card: ReviewCard) {
        if NotchPillController.shared.island.reader?.show(card) == true { return }
        var info: [AnyHashable: Any] = ["card": card]
        if let url = StudyStore.shared.documentURL(named: card.documentName) {
            info["url"] = url
        }
        NotificationCenter.default.post(name: .learnLayerOpenStudy, object: nil, userInfo: info)
    }

    static func openDocument(named name: String) {
        guard let url = StudyStore.shared.documentURL(named: name) else { return }
        if let reader = NotchPillController.shared.island.reader {
            reader.open(url)
            reader.pdfView?.window?.makeKeyAndOrderFront(nil)
            return
        }
        NotificationCenter.default.post(name: .learnLayerOpenStudy, object: nil, userInfo: ["url": url])
    }
}
