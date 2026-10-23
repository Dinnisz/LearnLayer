import Foundation
import Testing
@testable import LearnLayer

@Suite @MainActor
struct PermissionMonitorTests {
    /// A fake macOS: statuses the test can change, and a record of what the monitor did.
    final class Fake {
        var statuses: [PermissionKind: PermissionStatus] = [:]
        var asked: Set<PermissionKind> = []
        var opened: [URL] = []
        var requested: [PermissionKind] = []
        var now = Date(timeIntervalSince1970: 1_000)

        var probes: PermissionProbes {
            PermissionProbes(
                read: { self.statuses[$0] ?? .denied },
                wasAsked: { self.asked.contains($0) },
                markAsked: { self.asked.insert($0) },
                openURL: { self.opened.append($0) },
                request: { self.requested.append($0) },
                now: { self.now }
            )
        }
    }

    @Test func thereAreFiveChecks() {
        #expect(PermissionKind.allCases == [.accessibility, .screenRecording, .microphone, .speech, .inputMonitoring])
    }

    @Test func aFirstReadSeparatesNotAskedFromDenied() {
        let fake = Fake()
        fake.statuses = [.accessibility: .denied, .screenRecording: .denied, .inputMonitoring: .denied, .microphone: .notDetermined, .speech: .denied]
        fake.asked = [.screenRecording]
        let monitor = PermissionMonitor(probes: fake.probes)
        #expect(monitor.status(of: .accessibility) == .notDetermined)
        #expect(monitor.status(of: .screenRecording) == .denied)
        #expect(monitor.status(of: .inputMonitoring) == .notDetermined)
        #expect(monitor.status(of: .microphone) == .notDetermined)
        // Microphone and speech report their own "denied": never turned into "not asked".
        #expect(monitor.status(of: .speech) == .denied)
    }

    @Test func aGrantIsPickedUpOnTheNextRefresh() {
        let fake = Fake()
        let monitor = PermissionMonitor(probes: fake.probes)
        fake.statuses[.accessibility] = .granted
        monitor.refresh()
        #expect(monitor.status(of: .accessibility) == .granted)
    }

    @Test func screenRecordingAndInputMonitoringGrantedWhileRunningNeedARelaunch() {
        let fake = Fake()
        let monitor = PermissionMonitor(probes: fake.probes)
        fake.statuses = [.screenRecording: .granted, .inputMonitoring: .granted, .accessibility: .granted]
        monitor.refresh()
        #expect(monitor.status(of: .screenRecording) == .grantedNeedsRelaunch)
        #expect(monitor.status(of: .inputMonitoring) == .grantedNeedsRelaunch)
        // Accessibility works at once.
        #expect(monitor.status(of: .accessibility) == .granted)
        #expect(monitor.status(of: .screenRecording).isGranted)
        // It stays that way for the rest of this run.
        monitor.refresh()
        #expect(monitor.status(of: .screenRecording) == .grantedNeedsRelaunch)
    }

    @Test func aPermissionAlreadyGrantedAtLaunchIsPlainGranted() {
        let fake = Fake()
        fake.statuses = Dictionary(uniqueKeysWithValues: PermissionKind.allCases.map { ($0, PermissionStatus.granted) })
        let monitor = PermissionMonitor(probes: fake.probes)
        #expect(PermissionKind.allCases.allSatisfy { monitor.status(of: $0) == .granted })
    }

    @Test func revokingAGrantReadsDeniedAgain() {
        let fake = Fake()
        fake.statuses = [.accessibility: .granted]
        let monitor = PermissionMonitor(probes: fake.probes)
        fake.statuses[.accessibility] = .denied
        fake.asked = [.accessibility]
        monitor.refresh()
        #expect(monitor.status(of: .accessibility) == .denied)
    }

    @Test func pollingIsReferenceCounted() {
        let monitor = PermissionMonitor(probes: Fake().probes)
        #expect(!monitor.isPolling)
        monitor.acquire()
        monitor.acquire()
        #expect(monitor.isPolling && monitor.holderCount == 2)
        monitor.release()
        #expect(monitor.isPolling)
        monitor.release()
        #expect(!monitor.isPolling && monitor.holderCount == 0)
        monitor.release()
        #expect(monitor.holderCount == 0)
    }

    @Test func openingAPaneMarksItAskedAndPollsFastForTenSeconds() {
        let fake = Fake()
        let monitor = PermissionMonitor(probes: fake.probes)
        #expect(monitor.pollInterval() == .seconds(1))
        monitor.openPane(.microphone)
        #expect(fake.opened == [PermissionPane.microphone])
        #expect(fake.asked.contains(.microphone))
        #expect(monitor.pollInterval() == .milliseconds(250))
        fake.now = fake.now.addingTimeInterval(9.9)
        #expect(monitor.pollInterval() == .milliseconds(250))
        fake.now = fake.now.addingTimeInterval(0.2)
        #expect(monitor.pollInterval() == .seconds(1))
    }

    @Test func requestShowsTheSystemPromptOnlyWhereOneExists() {
        let fake = Fake()
        fake.statuses = [.microphone: .notDetermined]
        let monitor = PermissionMonitor(probes: fake.probes)
        monitor.request(.microphone)
        #expect(fake.requested == [.microphone])
        #expect(fake.opened.isEmpty)
        monitor.request(.accessibility)
        #expect(fake.opened == [PermissionPane.accessibility])
        // Once denied, macOS never asks again: the pane is the only way.
        fake.statuses[.speech] = .denied
        monitor.refresh()
        monitor.request(.speech)
        #expect(fake.opened.last == PermissionPane.speechRecognition)
        #expect(!fake.requested.contains(.speech))
    }

    @Test func everyPermissionHasItsOwnPane() {
        let urls = PermissionKind.allCases.map { PermissionPane.url(for: $0).absoluteString }
        #expect(Set(urls).count == 5)
        #expect(PermissionPane.url(for: .microphone).absoluteString.hasSuffix("Privacy_Microphone"))
        #expect(PermissionPane.url(for: .speech).absoluteString.hasSuffix("Privacy_SpeechRecognition"))
        #expect(PermissionPane.url(for: .inputMonitoring).absoluteString.hasSuffix("Privacy_ListenEvent"))
        #expect(PermissionPane.url(for: .accessibility).absoluteString.hasSuffix("Privacy_Accessibility"))
        #expect(PermissionPane.url(for: .screenRecording).absoluteString.hasSuffix("Privacy_ScreenCapture"))
    }
}
