//
//  AppDelegate.swift
//  LearnLayer
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NotchPillController.shared.show()
    }
}
