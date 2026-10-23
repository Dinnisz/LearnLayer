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
    /// How to open the one SwiftUI window. The notch view fills this from its environment.
    struct Openers {
        var home: () -> Void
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

    /// Opens the LearnLayer window on `route`; with none, on the section it was last showing.
    static func showHome(_ route: HomeRoute? = nil, navigator: HomeNavigator = .shared, openers: Openers) {
        if let route { navigator.select(route) }
        present(identifierContaining: "home", open: openers.home)
    }

    /// Every route is a section of the one window. The notch's Today and Reviews rows still open the
    /// quick floating panels (`ReviewPanelController`), but links go to the window.
    static func open(_ route: HomeRoute, openers: Openers) {
        showHome(route, openers: openers)
    }

    /// A `learnlayer://…` link. True when it was one of ours (so the caller doesn't treat it as a document).
    @discardableResult
    static func handle(_ url: URL, openers: Openers) -> Bool {
        guard url.scheme?.lowercased() == HomeRoute.scheme else { return false }
        if let route = HomeRoute.parse(url) { open(route, openers: openers) }
        return true
    }
}
