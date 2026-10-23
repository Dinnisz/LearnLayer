//
//  PermissionMonitor.swift
//  LearnLayer
//

import AppKit
import AVFoundation
import Observation
import Speech

/// The five things macOS has to allow. `inputMonitoring` is for the global talk key
/// (Control + Option held over other apps): a listen-only event tap needs it.
enum PermissionKind: String, CaseIterable, Codable, Hashable, Sendable {
    case accessibility, screenRecording, microphone, speech, inputMonitoring

    /// A grant macOS only applies to a new process (or at least a new event tap).
    var mayNeedRelaunch: Bool { self == .screenRecording || self == .inputMonitoring }
}

enum PermissionStatus: String, Codable, Hashable, Sendable {
    case notDetermined
    case denied
    case granted
    /// Allowed in System Settings, but this running copy of the app can't use it yet.
    case grantedNeedsRelaunch

    var isGranted: Bool { self == .granted || self == .grantedNeedsRelaunch }
}

/// The System Settings pages for each permission.
enum PermissionPane {
    private static func pane(_ id: String) -> URL {
        URL(string: "x-apple.systempreferences:com.apple.preference.security?\(id)")!
    }
    static let accessibility = pane("Privacy_Accessibility")
    static let screenRecording = pane("Privacy_ScreenCapture")
    static let microphone = pane("Privacy_Microphone")
    static let speechRecognition = pane("Privacy_SpeechRecognition")
    static let inputMonitoring = pane("Privacy_ListenEvent")

    static func url(for kind: PermissionKind) -> URL {
        switch kind {
        case .accessibility: accessibility
        case .screenRecording: screenRecording
        case .microphone: microphone
        case .speech: speechRecognition
        case .inputMonitoring: inputMonitoring
        }
    }
}

/// Where the monitor reads and acts. The live one talks to macOS; a test passes its own.
struct PermissionProbes {
    /// Whether macOS says yes right now. For the three system-pane permissions this is a plain
    /// yes/no; the microphone and speech probes return their full status.
    var read: (PermissionKind) -> PermissionStatus
    /// Whether the student was already asked (or sent to the pane): tells "not asked" from "denied"
    /// for the permissions macOS only reports as true/false.
    var wasAsked: (PermissionKind) -> Bool
    var markAsked: (PermissionKind) -> Void
    var openURL: (URL) -> Void
    var request: (PermissionKind) -> Void
    var now: () -> Date

    static var live: PermissionProbes {
        PermissionProbes(
            read: { kind in
                if SettingsDebugStates.forcesPermissionsDenied { return .denied }
                switch kind {
                case .accessibility: return AXIsProcessTrusted() ? .granted : .denied
                case .screenRecording: return CGPreflightScreenCaptureAccess() ? .granted : .denied
                case .inputMonitoring: return CGPreflightListenEventAccess() ? .granted : .denied
                case .microphone:
                    switch AVCaptureDevice.authorizationStatus(for: .audio) {
                    case .authorized: return .granted
                    case .notDetermined: return .notDetermined
                    default: return .denied
                    }
                case .speech:
                    switch SFSpeechRecognizer.authorizationStatus() {
                    case .authorized: return .granted
                    case .notDetermined: return .notDetermined
                    default: return .denied
                    }
                }
            },
            wasAsked: { UserDefaults.standard.bool(forKey: "permissions.asked.\($0.rawValue)") },
            markAsked: { UserDefaults.standard.set(true, forKey: "permissions.asked.\($0.rawValue)") },
            openURL: { NSWorkspace.shared.open($0) },
            request: { kind in
                switch kind {
                case .microphone: AVCaptureDevice.requestAccess(for: .audio) { _ in }
                case .speech: SFSpeechRecognizer.requestAuthorization { _ in }
                case .inputMonitoring: _ = CGRequestListenEventAccess()
                case .accessibility, .screenRecording: break
                }
            },
            now: Date.init
        )
    }
}

/// One place that knows whether each permission is granted. Settings and onboarding read it;
/// nothing else polls. Polling runs once a second while at least one view holds it
/// (`acquire` / `release`), and every 0.25 s for ten seconds after a pane was opened, so the
/// tick appears the moment the student flips the switch.
@MainActor @Observable
final class PermissionMonitor {
    static let shared = PermissionMonitor()

    static let slowInterval: Duration = .seconds(1)
    static let fastInterval: Duration = .milliseconds(250)
    static let fastWindow: TimeInterval = 10

    private(set) var status: [PermissionKind: PermissionStatus] = [:]

    @ObservationIgnored private let probes: PermissionProbes
    @ObservationIgnored private var holders = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var fastUntil: Date?
    /// Kinds seen not granted by this running copy: a later grant of a relaunch kind then needs a restart.
    @ObservationIgnored private var seenNotGranted: Set<PermissionKind> = []

    init(probes: PermissionProbes = .live) {
        self.probes = probes
        refresh()
    }

    func status(of kind: PermissionKind) -> PermissionStatus { status[kind] ?? .notDetermined }
    var isPolling: Bool { task != nil }
    var holderCount: Int { holders }

    /// Called when a view appears; pair every call with `release()`.
    func acquire() {
        holders += 1
        refresh()
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let interval = self.pollInterval()
                try? await Task.sleep(for: interval)
                if Task.isCancelled { return }
                self.refresh()
            }
        }
    }

    func release() {
        holders = max(0, holders - 1)
        if holders == 0 {
            task?.cancel()
            task = nil
        }
    }

    /// 0.25 s while the fast window after `openPane` is open, 1 s otherwise.
    func pollInterval() -> Duration {
        if let fastUntil, probes.now() < fastUntil { return Self.fastInterval }
        return Self.slowInterval
    }

    /// Reads every permission now.
    func refresh() {
        for kind in PermissionKind.allCases {
            var value = probes.read(kind)
            if value == .denied, !probes.wasAsked(kind), kind != .microphone, kind != .speech {
                value = .notDetermined
            }
            if value.isGranted == false { seenNotGranted.insert(kind) }
            if value == .granted, kind.mayNeedRelaunch, seenNotGranted.contains(kind), status[kind] != .granted {
                // Granted while this copy was running: macOS applies it to a new process.
                value = .grantedNeedsRelaunch
            }
            if status[kind] == .grantedNeedsRelaunch, value == .granted { value = .grantedNeedsRelaunch }
            if status[kind] != value { status[kind] = value }
        }
    }

    /// Opens the System Settings page for a permission and polls fast for a while.
    func openPane(_ kind: PermissionKind) {
        probes.markAsked(kind)
        fastUntil = probes.now().addingTimeInterval(Self.fastWindow)
        probes.openURL(PermissionPane.url(for: kind))
    }

    /// Shows the system prompt where macOS has one (microphone, speech, input monitoring);
    /// otherwise opens the pane. A refused prompt leaves the status for the poll to pick up.
    func request(_ kind: PermissionKind) {
        probes.markAsked(kind)
        switch kind {
        case .microphone, .speech, .inputMonitoring:
            if status(of: kind) == .denied { openPane(kind) } else {
                probes.request(kind)
                fastUntil = probes.now().addingTimeInterval(Self.fastWindow)
            }
        case .accessibility, .screenRecording:
            openPane(kind)
        }
    }
}
