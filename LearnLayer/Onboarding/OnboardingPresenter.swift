//
//  OnboardingPresenter.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The borderless card window. It takes key focus (text field, Return, Esc) without being a document window.
private final class OnboardingWindow: NSWindow {
    var onEscape: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

/// Owns the onboarding card at launch. A plain NSWindow, not a SwiftUI scene, so it can be centred
/// over the desktop and closed without leaving a window behind.
@MainActor
final class OnboardingPresenter {
    static let shared = OnboardingPresenter()

    private(set) var coordinator: OnboardingCoordinator!
    private(set) var model: OnboardingModel?
    private var window: OnboardingWindow?

    private init() {
        coordinator = OnboardingCoordinator(actions: OnboardingCoordinator.Actions(
            complete: { [weak self] in self?.finished() },
            close: { [weak self] in self?.close() }
        ))
    }

    var isShowing: Bool { window != nil }

    /// Decides at launch. Returns true when the card is up, so the app can hold back what needs permissions.
    @discardableResult
    func startAtLaunch() -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        #if DEBUG
        let reset = OnboardingPresentation.debugReset(arguments: arguments)
        let step = OnboardingPresentation.debugStep(arguments: arguments)
        if reset || step != nil {
            OnboardingStore().clear()
            coordinator.begin()
            if let step { coordinator.debugJump(to: step) }
            present()
            return true
        }
        // Evaluation and check runs never open the card.
        if DebugLaunch.ignoresDocuments { return false }
        // A forced notch state (screenshots) must not compete with the card's voice.
        if NotchDemo.requested != nil { return false }
        #endif
        let signals = ExistingUserSignals(
            hasStudyData: !StudyStore.shared.cards.isEmpty,
            hasAPIKey: KeychainStore.hasOpenRouterKey
        )
        if case .show = coordinator.start(existingUser: signals) {
            present()
            return true
        }
        return false
    }

    /// Settings › General › Show the introduction again.
    func restart() {
        coordinator.begin()
        present()
    }

    func present() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            return
        }
        let model = OnboardingModel(coordinator: coordinator)
        self.model = model
        let window = OnboardingWindow(
            contentRect: NSRect(origin: .zero, size: OnboardingView.size),
            styleMask: [.borderless], backing: .buffered, defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = .floating
        window.isReleasedWhenClosed = false
        window.title = "LearnLayer"
        window.collectionBehavior = [.moveToActiveSpace]
        window.onEscape = { [weak self] in self?.coordinator.send(.dismiss) }
        window.contentView = NSHostingView(rootView: OnboardingView(model: model))
        window.center()
        self.window = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func finished() {
        close()
    }

    private func close() {
        model?.voice.stop()
        window?.orderOut(nil)
        window = nil
        model = nil
        // What waited for the card: the ⌥-click tap and the global talk key.
        AnywhereController.shared.startIfAllowed()
        GlobalTalkKeyMonitor.shared.startIfAllowed()
    }
}
