//
//  AppDelegate.swift
//  LearnLayer
//

import AppKit
import os

private let launchLog = Logger(subsystem: "si.learnlayer.LearnLayer", category: "Launch")

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-talkChordWatch") {
            DispatchQueue.main.async { MainActor.assumeIsolated { TalkKeyProbe.watchIfRequested() } }
            return
        }
        if TalkKeyProbe.outputPath != nil {
            DispatchQueue.main.async { MainActor.assumeIsolated { TalkKeyProbe.runIfRequested() } }
            return
        }
        if ProcessInfo.processInfo.arguments.contains("-asAccessory") { NSApp.setActivationPolicy(.accessory) }
        #endif
        #if DEBUG
        // Before any window: a missing layout file must print and exit.
        // Waiting for the view's task leaves the process with no output.
        if ProcessInfo.processInfo.arguments.contains("-layoutCheck"),
           let message = SelfTest.missingLayoutInput() {
            DebugExit.finish(message)
        }
        if Figure3DDemo.isRequested {
            DispatchQueue.main.async { MainActor.assumeIsolated { Figure3DDemo.run() } }
            return
        }
        if HeadlessSolve.rendersOnly {
            NSApp.setActivationPolicy(.prohibited)
            DispatchQueue.main.async { MainActor.assumeIsolated { HeadlessSolve.renderOnly() } }
            return
        }
        if HeadlessSolve.isRequested {
            NSApp.setActivationPolicy(.prohibited)
            Task { await HeadlessSolve.run() }
            return
        }
        if StageCheck.isRequested {
            // Snapshots must not run inside this method. RunLoop.main.run
            // nests the main run loop before launch returns and never comes back.
            DispatchQueue.main.async { MainActor.assumeIsolated { StageCheck.run() } }
            return
        }
        if LessonSnap.isRequested {
            DispatchQueue.main.async { MainActor.assumeIsolated { LessonSnap.run() } }
            return
        }
        if VectorCheck.isRequested {
            DispatchQueue.main.async { MainActor.assumeIsolated { VectorCheck.run() } }
            return
        }
        if MathCheck.isRequested {
            MathCheck.run()
            return
        }
        if PaperEvaluation.isRequested {
            Task { await PaperEvaluation.run() }
            return
        }
        if FastTranscriptionEvaluation.isRequested {
            Task { await FastTranscriptionEvaluation.run() }
            return
        }
        if TimeRead.isRequested {
            Task { await TimeRead.run() }
            return
        }
        if LocalOCREvaluation.isRequested {
            DispatchQueue.main.async { MainActor.assumeIsolated { LocalOCREvaluation.run() } }
            return
        }
        if CropExplainEvaluation.isRequested {
            Task { await CropExplainEvaluation.run() }
            return
        }
        if IllustrationCheck.isRequested {
            Task { await IllustrationCheck.run() }
            return
        }
        if TryEvaluation.isRequested {
            Task { await TryEvaluation.run() }
            return
        }
        if VariantEvaluation.isRequested {
            Task { await VariantEvaluation.run() }
            return
        }
        if FigureEvaluation.isRequested {
            Task { await FigureEvaluation.run() }
            return
        }
        if ExamEvaluation.isRequested {
            Task { await ExamEvaluation.run() }
            return
        }
        if Evaluation.isRequested {
            Task { await Evaluation.run() }
            return
        }
        if MascotDemo.isRequested {
            if let directory = MascotDemo.frameDirectory {
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        let url = URL(fileURLWithPath: directory, isDirectory: true)
                        guard MascotDemo.renderFrames(to: url) else { exit(EXIT_FAILURE) }
                        DebugExit.finish("frames: \(directory)")
                    }
                }
                return
            }
            DispatchQueue.main.async {
                for window in NSApp.windows where window.title == "Mascot Demo" {
                    window.makeKeyAndOrderFront(nil)
                }
                NSApp.activate(ignoringOtherApps: true)
            }
        }
        #endif
        DataMigration.moveOutOfSandboxContainerIfNeeded()
        launchLog.info("launch: screenCaptureAccess=\(CGPreflightScreenCaptureAccess(), privacy: .public) signedIn=\(SessionStore.hasRefreshToken, privacy: .public)")
        NotchPillController.shared.show()
        // The formula model takes seconds to load: in the background now, not on the first question.
        LocalQuestionReader.warmUp()
        // Does nothing unless memory sync is on and the student is signed in.
        BrainSyncController.shared.start()
        // The first-run card comes before anything that needs a permission.
        if !OnboardingPresenter.shared.startAtLaunch() {
            AnywhereController.shared.startIfAllowed()
            GlobalTalkKeyMonitor.shared.startIfAllowed()
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        // Input Monitoring may have been allowed in System Settings while the app was in the background.
        if !OnboardingPresenter.shared.isShowing { GlobalTalkKeyMonitor.shared.startIfAllowed() }
    }

    /// A PDF opened from Finder, "Open With" or the Dock. A path after `-evalDir` is not a
    /// document: opening it blocks on a panel before `-selfTest` or `-stageCheck` can run.
    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        #if DEBUG
        if DebugLaunch.ignoresDocuments { return true }
        #endif
        let url = URL(fileURLWithPath: filename)
        guard ReaderModel.isPDF(url) else { return false }
        DocumentInbox.shared.receive([url])
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        #if DEBUG
        if DebugLaunch.ignoresDocuments { return }
        #endif
        let links = urls.filter { $0.scheme?.lowercased() == HomeRoute.scheme }
        for link in links { NotificationCenter.default.post(name: .learnLayerOpenLink, object: link) }
        let documents = urls.filter { $0.scheme?.lowercased() != HomeRoute.scheme }
        if !documents.isEmpty { DocumentInbox.shared.receive(documents) }
    }
}
