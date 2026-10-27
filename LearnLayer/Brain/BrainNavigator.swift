//
//  BrainNavigator.swift
//  LearnLayer
//

import AppKit
import Observation
import SwiftUI

/// Which Brain screen (Topics folders or the Brain graph) the LearnLayer window shows, and what is open on it.
/// The window's own navigator (`HomeNavigator`) points this one at the right screen.
@Observable
final class BrainNavigator {
    static let shared = BrainNavigator()

    enum Section: String, Sendable { case folders, brain }

    var section: Section = .folders
    var openFolder: BrainSubject?
    var selectedConcept: String?
    /// A document title the memory map should filter to, when opened from that document.
    var memoryQuery = ""

    func showFolders() { section = .folders; openFolder = nil }
    func showBrain() { section = .brain; memoryQuery = "" }

    func showMemory(filtering query: String) {
        section = .brain
        memoryQuery = query
    }

    func open(folder subject: BrainSubject) {
        section = .folders
        openFolder = subject
    }

    func apply(_ shot: BrainShot) {
        selectedConcept = nil
        switch shot.screen {
        case .folders: showFolders()
        case .folder: open(folder: shot.subject)
        case .brain: showBrain()
        case .brainInspector:
            showBrain()
            selectedConcept = BrainShot.inspectedConceptID
        }
    }
}

/// `-brainShot <folders|folder|brain|brain-inspector>` opens the LearnLayer window on that screen, for screenshots.
/// Optional `-brainShotSubject <maths|…>` picks the folder for `folder`. The parser is always compiled
/// (so it can be tested); only the code that acts on it is DEBUG-only.
struct BrainShot: Equatable, Sendable {
    enum Screen: String, CaseIterable, Sendable {
        case folders, folder, brain
        case brainInspector = "brain-inspector"
    }

    static let inspectedConceptID = "m-derivadas"

    let screen: Screen
    let subject: BrainSubject

    static func parse(_ arguments: [String]) -> BrainShot? {
        guard let i = arguments.firstIndex(of: "-brainShot"), i + 1 < arguments.count,
              let screen = Screen(rawValue: arguments[i + 1]) else { return nil }
        var subject = BrainSubject.maths
        if let j = arguments.firstIndex(of: "-brainShotSubject"), j + 1 < arguments.count,
           let value = BrainSubject(rawValue: arguments[j + 1]) {
            subject = value
        }
        return BrainShot(screen: screen, subject: subject)
    }

    static var requested: BrainShot? { parse(ProcessInfo.processInfo.arguments) }

    /// DEBUG `-brainMenuTest <folders|brain>`: after 8 s, runs what the notch menu row runs. With
    /// `-asAccessory` the app behaves like an LSUIElement agent (no Dock icon, never frontmost by itself).
    static var menuTestSection: BrainNavigator.Section? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-brainMenuTest"), i + 1 < a.count else { return nil }
        switch a[i + 1] {
        case "folders": return .folders
        case "brain": return .brain
        default: return nil
        }
    }

    /// `-brainShotGuide <lupa|compasso|eco|voz>`: the map opens with that helper's guide card expanded.
    static func parseGuide(_ arguments: [String]) -> BrainHelper? {
        guard let i = arguments.firstIndex(of: "-brainShotGuide"), i + 1 < arguments.count else { return nil }
        return BrainHelper(rawValue: arguments[i + 1])
    }
}
