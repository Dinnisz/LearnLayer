//
//  SoftwareUpdater.swift
//  LearnLayer
//

import Combine
import Foundation
import Sparkle

/// Sparkle updates for the direct-download (Developer ID) build. Updates download quietly and
/// install when the app quits, so nothing appears without a gesture from the student; the menu
/// item checks now. Off in Debug builds and whenever the Info.plist lacks an https feed or the
/// public EdDSA key (Tools/RELEASE.md), so a build without them never shows a broken updater.
final class SoftwareUpdater: ObservableObject {
    static let shared = SoftwareUpdater()

    @Published private(set) var canCheckForUpdates = false

    private let controller: SPUStandardUpdaterController?
    private var observation: NSKeyValueObservation?

    /// True when the bundle carries what Sparkle needs to verify an update.
    nonisolated static func isConfigured(_ info: [String: Any]) -> Bool {
        guard let feed = (info["SUFeedURL"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: feed), url.scheme?.lowercased() == "https", url.host != nil
        else { return false }
        let key = (info["SUPublicEDKey"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !key.isEmpty
    }

    var isAvailable: Bool { controller != nil }

    private init() {
        #if DEBUG
        controller = nil
        #else
        guard Self.isConfigured(Bundle.main.infoDictionary ?? [:]) else {
            controller = nil
            return
        }
        let controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        self.controller = controller
        observation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.canCheckForUpdates = self?.controller?.updater.canCheckForUpdates ?? false
            }
        }
        #endif
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }
}
