//
//  AppDelegate.swift
//  LearnLayer
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if StageCheck.isRequested {
            StageCheck.run()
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
        #endif
        DataMigration.moveOutOfSandboxContainerIfNeeded()
        NotchPillController.shared.show()
        AnywhereController.shared.startIfAllowed()
    }
}
