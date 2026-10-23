//
//  WindowRouter.swift
//  LearnLayer
//

import AppKit

extension Notification.Name {
    /// A `learnlayer://` link arrived; the object is the URL. The reader window opens the destination.
    static let learnLayerOpenLink = Notification.Name("LearnLayer.openLink")
}

/// Opens LearnLayer's own windows from places that don't activate the app (the notch panel).
/// A window opened from there would appear behind other apps, so the order is always:
/// activate, open, then raise the window once it exists.
@MainActor
enum WindowRouter {
    /// How to open the two SwiftUI windows. The notch view fills these from its environment.
    struct Openers {
        var settings: () -> Void
        var brainWindow: () -> Void
    }

    /// Activate, run `open`, then raise the window whose identifier contains `fragment`.
    static func present(identifierContaining fragment: String, open: () -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        open()
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.identifier?.rawValue.localizedCaseInsensitiveContains(fragment) == true }?
                .makeKeyAndOrderFront(nil)
        }
    }

    static func showSettings(_ openers: Openers) {
        present(identifierContaining: "settings", open: openers.settings)
    }

    static func showBrainWindow(_ openers: Openers) {
        present(identifierContaining: "brain", open: openers.brainWindow)
    }

    /// Opens the window a route points at, on the right page. Review panels are not windows:
    /// the caller handles `.panel` (it needs the notch's review controller).
    @discardableResult
    static func open(_ route: HomeRoute, openers: Openers) -> Bool {
        switch route.target {
        case .settings(let section):
            UserDefaults.standard.set(section.rawValue, forKey: "settingsTab")
            showSettings(openers)
            return true
        case .brain(let section):
            if section == .folders { BrainNavigator.shared.showFolders() } else { BrainNavigator.shared.showBrain() }
            showBrainWindow(openers)
            return true
        case .panel:
            return false
        }
    }

    /// A `learnlayer://…` link. True when it was one of ours (so the caller doesn't treat it as a document).
    /// Panels go through `panel`, windows through `openers`.
    @discardableResult
    static func handle(_ url: URL, openers: Openers, panel: (HomeRoute.ReviewPanel) -> Void) -> Bool {
        guard url.scheme?.lowercased() == HomeRoute.scheme else { return false }
        guard let route = HomeRoute.parse(url) else { return true }
        if !open(route, openers: openers), case .panel(let which) = route.target { panel(which) }
        return true
    }
}
