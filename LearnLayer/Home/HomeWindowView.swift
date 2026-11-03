//
//  HomeWindowView.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// The LearnLayer window: a sidebar of eight sections in three groups and one pane. It hosts the Settings
/// pages, Documents and Memory, so there is one window for all of it.
struct HomeWindowView: View {
    @Bindable private var navigator = HomeNavigator.shared
    @Bindable private var brain = BrainNavigator.shared
    @Bindable private var account = AccountModel.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow
    @State private var lastLink: (url: URL, date: Date)?

    var body: some View {
        HStack(spacing: 0) {
            HomeSidebar(selection: Binding(get: { navigator.route }, set: { navigator.select($0) }))
            detail
                .id(navigator.route)
                .transition(.opacity)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
                .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: navigator.route)
        }
        .ignoresSafeArea()
        .background(HomeWindowChrome())
        .background { shortcuts }
        #if DEBUG
        .preferredColorScheme(HomeLaunch.forcedColorScheme)
        #endif
        .frame(minWidth: 860, idealWidth: 1100, maxWidth: .infinity, minHeight: 560, idealHeight: 720, maxHeight: .infinity)
        .onAppear {
            WindowRouter.registered = WindowRouter.Openers(home: { openWindow(id: WindowRouter.homeWindowID) })
            if !DocumentInbox.shared.pending.isEmpty { openReaderIfNeeded() }
            #if DEBUG
            // `-openQuestion`, `-selfTest`, `-layoutCheck`, … need a reader window; Home is the one opened at launch.
            if DebugLaunch.needsReaderWindow { openReaderIfNeeded() }
            #endif
        }
        .onReceive(NotificationCenter.default.publisher(for: .learnLayerDocumentsArrived)) { _ in openReaderIfNeeded() }
        .onReceive(NotificationCenter.default.publisher(for: .learnLayerOpenStudy)) { note in
            guard !WindowRouter.hasReaderWindow else { return }
            WindowRouter.pendingStudy = note.userInfo ?? [:]
            openWindow(id: WindowRouter.readerWindowID)
        }
        .onReceive(NotificationCenter.default.publisher(for: .learnLayerOpenLink)) { note in
            // With a reader open, the reader routes links; with none, this window does.
            guard !WindowRouter.hasReaderWindow, let url = note.object as? URL else { return }
            let now = Date()
            if let last = lastLink, last.url == url, now.timeIntervalSince(last.date) < 0.5 { return }
            lastLink = (url, now)
            WindowRouter.handle(url, openers: WindowRouter.Openers(home: { openWindow(id: WindowRouter.homeWindowID) }))
        }
        .sheet(isPresented: $account.isPresentingSignIn) {
            SignInView()
        }
        .sheet(isPresented: Binding(get: { account.pendingConsent != nil && !account.isPresentingSignIn }, set: { _ in })) {
            ConsentSheet()
        }
    }

    /// A PDF arrived and no reader is open: open one, which takes the PDF from the inbox.
    private func openReaderIfNeeded() {
        guard !WindowRouter.hasReaderWindow else { return }
        openWindow(id: WindowRouter.readerWindowID)
    }

    @ViewBuilder private var detail: some View {
        switch navigator.route {
        case .memory:
            BrainScreen(nav: brain)
        case .documents:
            FoldersScreen(nav: brain)
        case .account:
            AccountPane()
        case .plan:
            PlanSettingsTab()
        case .general:
            GeneralSettingsTab()
        case .permissions:
            PermissionsSettingsTab()
        case .ai:
            AIUsageSettingsTab()
        case .data:
            DataPrivacySettingsTab()
        }
    }

    /// ⌘1…⌘8 jump to a section in sidebar order; Esc / ⌘[ step back out of a document folder or a Memory card.
    private var shortcuts: some View {
        ZStack {
            ForEach(HomeRoute.allCases.filter { $0.shortcutDigit != nil }, id: \.self) { route in
                Button(route.titleKey) { navigator.select(route) }
                    .keyboardShortcut(KeyEquivalent(Character(String(route.shortcutDigit ?? 0))), modifiers: .command)
            }
            Button("") { back() }.keyboardShortcut(.escape, modifiers: [])
            Button("") { back() }.keyboardShortcut("[", modifiers: .command)
        }
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func back() {
        withAnimation(BrainMetrics.spring) {
            if navigator.route == .memory, brain.selectedConcept != nil { brain.selectedConcept = nil }
            else if navigator.route == .documents, brain.openFolder != nil { brain.openFolder = nil }
        }
    }
}

// MARK: - Sidebar

struct HomeSidebar: View {
    @Binding var selection: HomeRoute
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(HomeRoute.Group.allCases.enumerated()), id: \.element) { index, group in
                Text(LocalizedStringKey(group.titleKey))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 10)
                    .padding(.top, index == 0 ? 0 : 16)
                    .padding(.bottom, 4)
                    .accessibilityAddTraits(.isHeader)
                ForEach(group.routes, id: \.self) { route in
                    HomeSidebarRow(route: route, isSelected: selection == route) { selection = route }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "LearnLayer")
                    .font(.system(size: 12, weight: .medium))
                Text(verbatim: AppInfo.versionString)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 4)
        }
        .padding(.horizontal, 10)
        .padding(.top, 48)
        .padding(.bottom, 14)
        .frame(width: 224)
        .frame(maxHeight: .infinity)
        .background(scheme == .dark ? Color.black.opacity(0.22) : Color.black.opacity(0.035))
        .overlay(alignment: .trailing) {
            Rectangle().fill(scheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.07)).frame(width: 1)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct HomeSidebarRow: View {
    let route: HomeRoute
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: route.systemImage)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(LocalizedStringKey(route.titleKey))
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? Color.primary : Color.primary.opacity(0.8))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let digit = route.shortcutDigit {
                    Text(verbatim: "⌘\(digit)")
                        .font(.system(size: 11, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .opacity(isHovering ? 1 : 0)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 30)
            .background(highlight, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var highlight: Color {
        let base: Color = scheme == .dark ? .white : .black
        if isSelected { return base.opacity(scheme == .dark ? 0.1 : 0.07) }
        return isHovering ? base.opacity(0.05) : .clear
    }
}

// MARK: - Window chrome

/// Sidebar under a transparent title bar, designed size on first show.
struct HomeWindowChrome: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ChromeView() }
    func updateNSView(_ view: NSView, context: Context) {}

    private final class ChromeView: NSView {
        private var didSetSize = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else { return }
            Self.apply(to: window)
            // SwiftUI restyles the window as it shows it, so apply once more afterwards.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak window] in
                if let window { Self.apply(to: window) }
            }
            guard !didSetSize else { return }
            didSetSize = true
            window.setContentSize(NSSize(width: 1100, height: 720))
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
