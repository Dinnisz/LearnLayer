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
    let island = IslandState()
    private(set) var panel: NSPanel?
    private var collapsedFrame: CGRect = .zero
    private var collapseTask: Task<Void, Never>?

    /// Height of the part that opens below the notch.
    private var expandedDepth: CGFloat { island.expandedDepth }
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
            store: store, island: island, notchWidth: notch.width, notchHeight: notch.height, earWidth: earWidth,
            onOpenToday: { [weak self] in
                self?.setExpanded(false)
                self?.reviews.showToday()
            },
            onOpenReviews: { [weak self] in
                self?.setExpanded(false)
                self?.reviews.show()
            },
            onOpenWeakSpots: { [weak self] in
                self?.setExpanded(false)
                self?.reviews.showWeakSpots()
            },
            onTurnOnAnywhere: { [weak self] in
                self?.setExpanded(false)
                AnywhereController.shared.turnOn()
            },
            onCaptureArea: { [weak self] in
                self?.setExpanded(false)
                AnywhereController.shared.captureArea()
            },
            onAskAboutSelection: { [weak self] in
                self?.setExpanded(false)
                if self?.island.reader?.selectionEnd != nil {
                    self?.island.reader?.askAboutSelection()
                } else {
                    AnywhereController.shared.explainSelection()
                }
            },
            onHover: { [weak self] inside in self?.hover(inside) },
            onCollapse: { [weak self] in self?.setExpanded(false) },
            onLayoutChange: { [weak self] in self?.refreshFrame() }
        ))
        collapsedFrame = frame
        panel.setFrame(island.isExpanded ? expandedFrame : frame, display: true)
        panel.orderFrontRegardless()
        self.panel = panel
        #if DEBUG
        NotchDemo.startIfRequested(island: island)
        #endif
    }

    /// The state changed while open (speaking began, follow-ups arrived): fit the panel to it.
    private func refreshFrame() {
        guard island.isExpanded, let panel else { return }
        panel.setFrame(expandedFrame, display: true)
    }

    private var expandedFrame: CGRect {
        CGRect(
            x: collapsedFrame.minX, y: collapsedFrame.minY - expandedDepth,
            width: collapsedFrame.width, height: collapsedFrame.height + expandedDepth
        )
    }

    /// Opens on hover; closes a moment after the pointer leaves, so moving
    /// down into the options doesn't close it.
    private func hover(_ inside: Bool) {
        collapseTask?.cancel()
        if inside {
            setExpanded(true)
        } else {
            collapseTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.35))
                guard !Task.isCancelled else { return }
                self?.setExpanded(false)
            }
        }
    }

    func setExpanded(_ expanded: Bool) {
        guard island.isExpanded != expanded, let panel else { return }
        // Grow the window first so the content has room; shrink it after.
        if expanded { panel.setFrame(expandedFrame, display: true) }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            island.isExpanded = expanded
            if !expanded { panel.setFrame(collapsedFrame, display: true) }
            return
        }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            island.isExpanded = expanded
        } completion: { [weak self] in
            guard let self, !self.island.isExpanded else { return }
            panel.setFrame(self.collapsedFrame, display: true)
        }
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
