//
//  DocumentAccess.swift
//  LearnLayer
//

import Foundation
import Observation

extension Notification.Name {
    /// PDFs arrived from outside the app (Finder, "Open With", the Dock); see `DocumentInbox`.
    static let learnLayerDocumentsArrived = Notification.Name("learnLayerDocumentsArrived")
}

/// Access to a file the student chose, held for exactly as long as it is needed. A PDF is read
/// from disk lazily, so the access has to last while the document is open. `stop()` can be
/// called any number of times; access that was never granted (a file outside the sandbox) is
/// never "stopped", so starts and stops always balance.
final class SecurityScope {
    private let url: URL
    private var active: Bool

    init(_ url: URL) {
        self.url = url
        active = url.startAccessingSecurityScopedResource()
    }

    var isActive: Bool { active }

    func stop() {
        guard active else { return }
        url.stopAccessingSecurityScopedResource()
        active = false
    }

    deinit {
        if active { url.stopAccessingSecurityScopedResource() }
    }
}

/// Bookmarks that keep a PDF reachable after the app quits.
enum DocumentBookmark {
    struct Resolved {
        var url: URL
        /// A new bookmark, when the one resolved is out of date (the file was moved or renamed).
        var refreshed: Data?
    }

    /// A security-scoped bookmark, or a plain one when the file is not in a scope.
    static func make(for url: URL) -> Data? {
        let scope = SecurityScope(url)
        defer { scope.stop() }
        return (try? url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil))
            ?? (try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil))
    }

    /// The file a bookmark names, if it is still there. Never asks the student anything.
    static func resolve(_ data: Data) -> Resolved? {
        var isStale = false
        let attempts: [URL.BookmarkResolutionOptions] = [[.withSecurityScope, .withoutUI], [.withoutUI]]
        for options in attempts {
            guard let url = try? URL(resolvingBookmarkData: data, options: options, relativeTo: nil, bookmarkDataIsStale: &isStale),
                  FileManager.default.fileExists(atPath: url.path) else { continue }
            return Resolved(url: url, refreshed: isStale ? make(for: url) : nil)
        }
        return nil
    }
}

/// PDFs handed to the app from outside, kept until a window is there to open them. A cold
/// launch delivers the file before any window exists, and the system can announce one file
/// through more than one route, so the same file twice in a moment counts once.
@MainActor
final class DocumentInbox {
    static let shared = DocumentInbox()

    private(set) var pending: [URL] = []
    private var lastReceived: [URL: Date] = [:]

    func receive(_ urls: [URL], now: Date = Date()) {
        var added = false
        for url in urls where ReaderModel.isPDF(url) {
            let key = url.standardizedFileURL
            if let seen = lastReceived[key], now.timeIntervalSince(seen) < 1.5 { continue }
            lastReceived[key] = now
            pending.append(url)
            added = true
        }
        if added { NotificationCenter.default.post(name: .learnLayerDocumentsArrived, object: nil) }
    }

    /// The next PDF waiting, if any.
    func take() -> URL? {
        pending.isEmpty ? nil : pending.removeFirst()
    }
}
