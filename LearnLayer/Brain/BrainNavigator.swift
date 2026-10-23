//
//  BrainNavigator.swift
//  LearnLayer
//

import AppKit
import Observation
import SwiftUI

/// Which screen the Disciplinas / Cérebro window shows. One shared value, so the notch pill can
/// open the window straight on the screen it was asked for.
@Observable
final class BrainNavigator {
    static let shared = BrainNavigator()

    enum Section: String, Sendable { case folders, brain }

    var section: Section = .folders
    var openFolder: BrainSubject?
    var selectedConcept: String?

    func showFolders() { section = .folders; openFolder = nil }
    func showBrain() { section = .brain }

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

/// `-brainShot <folders|folder|brain|brain-inspector>` opens the window on that screen, for screenshots.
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

// MARK: - Window

struct BrainRootView: View {
    @Bindable private var nav = BrainNavigator.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            BrainSidebar(nav: nav)
            ZStack {
                switch nav.section {
                case .folders:
                    FoldersScreen(nav: nav)
                        .transition(.opacity)
                case .brain:
                    BrainScreen(nav: nav)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.easeOut(duration: reduceMotion ? 0.1 : 0.18), value: nav.section)
        }
        .ignoresSafeArea()
        .background(BrainWindowChrome())
        .background { shortcuts }
        .frame(minWidth: 980, idealWidth: 1180, maxWidth: .infinity, minHeight: 640, idealHeight: 760, maxHeight: .infinity)
        .onAppear {
            #if DEBUG
            if let shot = BrainShot.requested { nav.apply(shot) }
            #endif
        }
    }

    private var shortcuts: some View {
        ZStack {
            Button("") { nav.showFolders() }.keyboardShortcut("1", modifiers: .command)
            Button("") { nav.showBrain() }.keyboardShortcut("2", modifiers: .command)
            Button("") { back() }.keyboardShortcut(.escape, modifiers: [])
            Button("") { back() }.keyboardShortcut("[", modifiers: .command)
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Esc: close the node card first, then step out of an open folder.
    private func back() {
        withAnimation(BrainMetrics.spring) {
            if nav.section == .brain, nav.selectedConcept != nil { nav.selectedConcept = nil }
            else if nav.section == .folders, nav.openFolder != nil { nav.openFolder = nil }
        }
    }
}

// MARK: - Sidebar

struct BrainSidebar: View {
    @Bindable var nav: BrainNavigator
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = BrainPalette(scheme: scheme)
        VStack(alignment: .leading, spacing: 2) {
            BrainSidebarRow(
                title: "Folders", systemImage: "folder", shortcut: "⌘1",
                isSelected: nav.section == .folders && nav.openFolder == nil
            ) { withAnimation(BrainMetrics.spring) { nav.showFolders() } }
            BrainSidebarRow(
                title: "Brain", systemImage: "point.3.connected.trianglepath.dotted", shortcut: "⌘2",
                isSelected: nav.section == .brain
            ) { nav.showBrain() }

            Text("Your folders")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.leading, 10)
                .padding(.top, 20)
                .padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)

            ForEach(BrainSubject.allCases) { subject in
                SubjectSidebarRow(subject: subject, isSelected: nav.section == .folders && nav.openFolder == subject) {
                    withAnimation(BrainMetrics.spring) { nav.open(folder: subject) }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 6) {
                DevelopmentBadge()
                Text("Sample data. Nothing is saved yet.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 10)
        .padding(.top, 48)
        .padding(.bottom, 14)
        .frame(width: 224)
        .frame(maxHeight: .infinity)
        .background(palette.sidebarFill)
        .overlay(alignment: .trailing) { Rectangle().fill(palette.divider).frame(width: 1) }
    }
}

private struct BrainSidebarRow: View {
    let title: LocalizedStringKey
    let systemImage: String
    let shortcut: String
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.8))
                Spacer(minLength: 0)
                Text(verbatim: shortcut)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.tertiary)
                    .opacity(hovering ? 1 : 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(sidebarHighlight(selected: isSelected, hovering: hovering, scheme: scheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct SubjectSidebarRow: View {
    let subject: BrainSubject
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let due = BrainSampleData.summary(of: subject).cardsDue
        Button(action: action) {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(subject.color)
                    .frame(width: 10, height: 10)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(verbatim: subject.name)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.8))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if due > 0 {
                    Text(due, format: .number)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(sidebarHighlight(selected: isSelected, hovering: hovering, scheme: scheme), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private func sidebarHighlight(selected: Bool, hovering: Bool, scheme: ColorScheme) -> Color {
    let base: Color = scheme == .dark ? .white : .black
    if selected { return base.opacity(scheme == .dark ? 0.1 : 0.07) }
    return hovering ? base.opacity(0.05) : .clear
}

// MARK: - Window chrome

/// Sidebar under a transparent title bar, a see-through window for the Brain canvas, designed size on first show.
struct BrainWindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ChromeView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class ChromeView: NSView {
        private var didSetSize = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            Self.apply(to: window)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak window] in
                if let window { Self.apply(to: window) }
            }
            guard !didSetSize else { return }
            didSetSize = true
            window.setContentSize(NSSize(width: 1180, height: 760))
            window.center()
        }

        private static func apply(to window: NSWindow) {
            window.styleMask.insert([.fullSizeContentView, .resizable])
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.titlebarSeparatorStyle = .none
            window.toolbar = nil
            window.isMovableByWindowBackground = false
        }
    }
}
