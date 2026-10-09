//
//  AppDelegate.swift
//  LearnLayer
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if Evaluation.isRequested {
            Task { await Evaluation.run() }
            return
        }
        #endif
        NotchPillController.shared.show()
    }
}
