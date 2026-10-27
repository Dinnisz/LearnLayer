//
//  WindowRouter.swift
//  LearnLayer
//

import AppKit

extension Notification.Name {
    /// A `learnlayer://` link arrived; the object is the URL. The reader window opens the destination.
    static let learnLayerOpenLink = Notification.Name("LearnLayer.openLink")
}

/// Opens the LearnLayer window from places that don't activate the app (the notch panel, ⌘, , links).
/// A window opened from there would appear behind other apps, so the order is always:
/// activate, open, then raise the window once it exists.
@MainActor
enum WindowRouter {
    /// Scene id of the one LearnLayer window.
    static let homeWindowID = "home"
    /// Scene id of the PDF reader windows.
    static let readerWindowID = "reader"

    /// A study request that arrived while no reader window existed; the next reader takes it.
    static var pendingStudy: [AnyHashable: Any]?

    /// True while a reader window is on screen.
    static var hasReaderWindow: Bool {
        NSApp.windows.contains { $0.isVisible && $0.identifier?.rawValue.hasPrefix(readerWindowID) == true }
    }

    /// How to open the one SwiftUI window. SwiftUI views fill this from `openWindow`.
    struct Openers {
        var home: () -> Void
        /// False in tests: nothing is activated or raised, only `home` is called.
        var raisesWindow = true
    }

    /// Set by the reader window once it exists, for views that have no scene environment of their own
    /// (the floating explanation panels). Nil until then.
    static var registered: Openers?

    /// Activate, run `open`, then raise the window whose identifier contains `fragment`.
    static func present(identifierContaining fragment: String, raise: Bool = true, open: () -> Void) {
        guard raise else { open(); return }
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
        present(identifierContaining: homeWindowID, raise: openers.raisesWindow, open: openers.home)
    }

    /// ⌘, : the window at Settings › General.
    static func showSettings(navigator: HomeNavigator = .shared, openers: Openers) {
        showHome(.general, navigator: navigator, openers: openers)
    }

    /// Every route is a section of the one window; the old Settings and Brain windows are gone.
    static func open(_ route: HomeRoute, navigator: HomeNavigator = .shared, openers: Openers) {
        showHome(route, navigator: navigator, openers: openers)
    }

    /// A `learnlayer://…` link. True when it was one of ours (so the caller doesn't treat it as a document);
    /// an unknown place is swallowed and opens nothing.
    @discardableResult
    static func handle(_ url: URL, navigator: HomeNavigator = .shared, openers: Openers) -> Bool {
        guard url.scheme?.lowercased() == HomeRoute.scheme else { return false }
        if AppLogin.isAuthCallback(url) {
            showHome(.account, navigator: navigator, openers: openers)
            Task { await AccountModel.shared.completeBrowserSignIn(url) }
            return true
        }
        if AppLogin.isBillingSuccess(url) {
            showHome(.plan, navigator: navigator, openers: openers)
            Task { await AccountModel.shared.refresh() }
            return true
        }
        if let route = HomeRoute.parse(url) { open(route, navigator: navigator, openers: openers) }
        return true
    }
}
