//
//  NotchPillController.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Keeps the pill attached to the notch of the main screen. On screens
/// without a notch it sits as a small pill at the top centre of the menu bar.
final class NotchPillController {
    static let shared = NotchPillController()

    let store = StudyStore.shared
    let reviews = ReviewPanelController()
    private(set) var panel: NSPanel?
    private var screenObserver: Any?

    private let earWidth: CGFloat = 110

    func show() {
        if screenObserver == nil {
            screenObserver = NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.layout() }
            }
        }
        layout()
    }

    private func layout() {
        guard let screen = NSScreen.screens.first else { return }
        let notch = notchFrame(on: screen)
        let size = CGSize(width: notch.width + 2 * earWidth, height: notch.height)
        let frame = CGRect(x: notch.midX - size.width / 2, y: screen.frame.maxY - size.height, width: size.width, height: size.height)

        let panel = self.panel ?? makePanel()
        panel.contentView = NSHostingView(rootView: NotchPillView(
            store: store, notchWidth: notch.width, earWidth: earWidth,
            onOpenReviews: { [reviews] in reviews.show() }
        ))
        panel.setFrame(frame, display: true)
        panel.orderFrontRegardless()
        self.panel = panel
    }

    /// The notch's frame in screen coordinates, or a pill-sized gap in the
    /// middle of the menu bar when the screen has no notch.
    private func notchFrame(on screen: NSScreen) -> CGRect {
        let top = screen.frame.maxY
        if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea, screen.safeAreaInsets.top > 0 {
            let height = screen.safeAreaInsets.top
            return CGRect(x: left.maxX, y: top - height, width: right.minX - left.maxX, height: height)
        }
        let height = NSStatusBar.system.thickness
        return CGRect(x: screen.frame.midX - 40, y: top - height, width: 80, height: height)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = false
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        return panel
    }
}
