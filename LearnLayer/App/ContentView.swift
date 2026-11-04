//
//  ContentView.swift
//  LearnLayer
//

import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var reader = ReaderModel()
    @State private var voice = VoiceTutorSession()
    @State private var mascot = MascotController()
    @State private var escapeMonitor: Any?
    @State private var talkMonitor: Any?
    @State private var lastLink: (url: URL, date: Date)?
    @AppStorage(AISettings.talkKeyStorage) private var talkKeyRaw = TalkKey.option.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        PDFReaderView(model: reader)
            .overlay {
                if !reader.hasDocument {
                    ContentUnavailableView("Open a PDF to get started", systemImage: "doc")
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if let explanation = reader.explanation {
                    ExplanationOverlay(
                        explanation: explanation,
                        isClosing: reader.isClosingExplanation,
                        onRequestClose: reader.requestCloseExplanation,
                        onClosed: reader.finishClosingExplanation
                    )
                    .id(explanation.id)
                }
            }
            .overlay(alignment: .topLeading) {
                if let end = reader.selectionEnd, reader.explanation == nil, reader.question == nil {
                    AskButton(action: reader.askAboutSelection)
                        .offset(x: end.x - 20, y: end.y + 8)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: reader.selectionEnd)
            .overlay {
                if let question = reader.question {
                    QuestionOverlay(
                        active: question,
                        isClosing: reader.isClosingQuestion,
                        onRequestClose: reader.requestCloseQuestion,
                        onClosed: {
                            voice.dismiss()
                            reader.finishClosingQuestion()
                        }
                    )
                    .id(question.id)
                }
            }
            .frame(minWidth: 480, minHeight: 360)
            .navigationTitle(reader.title)
            .focusedSceneValue(\.reader, reader)
            .focusedSceneValue(\.voiceTutor, voice)
            .environment(\.voiceTutor, voice)
            .environment(\.mascotController, mascot)
            .fileImporter(
                isPresented: $reader.isImporterPresented,
                allowedContentTypes: [.pdf]
            ) { result in
                if case .success(let url) = result {
                    reader.open(url)
                }
            }
            .alert("This file couldn’t be opened.", isPresented: $reader.isOpenErrorPresented) {
            } message: {
                Text("Make sure it’s a valid PDF.")
            }
            .onAppear {
                voice.reader = reader
                WindowRouter.registered = WindowRouter.Openers(home: { openWindow(id: WindowRouter.homeWindowID) })
                installEscapeMonitor()
                installTalkMonitor()
                NotchPillController.shared.island.reader = reader
                openArrivedDocuments()
                if let info = WindowRouter.pendingStudy {
                    WindowRouter.pendingStudy = nil
                    NotificationCenter.default.post(name: .learnLayerOpenStudy, object: nil, userInfo: info)
                }
                #if DEBUG
                if MascotDemo.isRequested { openWindow(id: "mascot-demo") }
                #endif
            }
            .onOpenURL { url in
                // A learnlayer:// link goes to the router; anything else is a document.
                if url.scheme?.lowercased() == HomeRoute.scheme {
                    NotificationCenter.default.post(name: .learnLayerOpenLink, object: url)
                } else {
                    DocumentInbox.shared.receive([url])
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: .learnLayerOpenLink)) { note in
                guard let url = note.object as? URL else { return }
                // The app delegate and onOpenURL can both report one link: act on it once.
                let now = Date()
                if let last = lastLink, last.url == url, now.timeIntervalSince(last.date) < 0.5 { return }
                lastLink = (url, now)
                // learnlayer://settings/permissions, learnlayer://brain, …
                WindowRouter.handle(url, openers: WindowRouter.Openers(home: { openWindow(id: WindowRouter.homeWindowID) }))
            }
            .onReceive(NotificationCenter.default.publisher(for: .talkChordBegan)) { _ in voice.chordTalk(held: true) }
            .onReceive(NotificationCenter.default.publisher(for: .talkChordEnded)) { _ in voice.chordTalk(held: false) }
            .onReceive(NotificationCenter.default.publisher(for: .learnLayerDocumentsArrived)) { _ in openArrivedDocuments() }
            .onReceive(NotificationCenter.default.publisher(for: .learnLayerOpenStudy)) { note in
                let island = NotchPillController.shared.island
                guard island.reader == nil || island.reader === reader else { return }
                island.reader = reader
                if let card = note.userInfo?["card"] as? ReviewCard {
                    _ = reader.show(card)
                } else if let url = note.userInfo?["url"] as? URL {
                    reader.open(url)
                }
                reader.pdfView?.window?.makeKeyAndOrderFront(nil)
            }
            .onChange(of: reader.selectionEnd) {
                // The island's "Ask about selection" acts on the window where text was selected.
                if reader.selectionEnd != nil { NotchPillController.shared.island.reader = reader }
            }
            .onDisappear {
                reader.windowClosed()
                removeEscapeMonitor()
                removeTalkMonitor()
            }
            #if DEBUG
            .task {
                await OpenQuestionLaunch.runIfRequested(reader: reader)
                await SelfTest.runIfRequested(reader: reader)
                await VoiceCheck.runIfRequested(reader: reader)
                await DemoScript.runIfRequested(reader: reader, voice: voice)
            }
            #endif
    }

    /// A PDF that came from outside the app opens in the window the student is looking at, or in
    /// an empty one; a window that is neither leaves it for one that is.
    private func openArrivedDocuments() {
        let window = reader.pdfView?.window
        guard window == nil || window?.isKeyWindow == true || !reader.hasDocument else { return }
        guard let url = DocumentInbox.shared.take() else { return }
        reader.open(url)
        NotchPillController.shared.island.reader = reader
        reader.pdfView?.window?.makeKeyAndOrderFront(nil)
    }

    /// `Esc` closes whatever explanation is open in this window.
    private func installEscapeMonitor() {
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [reader, voice] event in
            guard event.keyCode == 53, event.window === reader.pdfView?.window else { return event }
            if voice.dismissFromEscape() { return nil }
            if let question = reader.question {
                // A similar question steps back to the original first.
                if let session = question.session as? QuestionSession, session.mode == .variant {
                    session.backToOriginal()
                    return nil
                }
                reader.requestCloseQuestion()
                return nil
            }
            guard reader.explanation != nil else { return event }
            reader.requestCloseExplanation()
            return nil
        }
    }

    private func removeEscapeMonitor() {
        if let escapeMonitor { NSEvent.removeMonitor(escapeMonitor) }
        escapeMonitor = nil
    }

    /// Hold Option or Fn (Settings). A text field keeps the modifier for typing.
    private func installTalkMonitor() {
        talkMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [reader, voice] event in
            // Control + Option works while this app is in front even without Input Monitoring.
            TalkChordTracker.shared.update(held: TalkChord.isHeld(event.modifierFlags))
            guard event.window === reader.pdfView?.window else { return event }
            let talk = TalkKeyEvent(
                kind: .flagsChanged,
                keyCode: event.keyCode,
                option: event.modifierFlags.contains(.option),
                function: event.modifierFlags.contains(.function),
                command: event.modifierFlags.contains(.command),
                control: event.modifierFlags.contains(.control),
                isRepeat: event.isARepeat
            )
            let textInput = event.window?.firstResponder is NSTextView
            _ = voice.handleTalk(talk, textInput: textInput)
            return event
        }
    }

    private var talkHelp: LocalizedStringKey {
        talkKeyRaw == TalkKey.function.rawValue ? "Hold Fn to talk to the tutor" : "Hold Option to talk to the tutor"
    }

    private func removeTalkMonitor() {
        if let talkMonitor { NSEvent.removeMonitor(talkMonitor) }
        talkMonitor = nil
    }
}

#Preview {
    ContentView()
}

/// A small black pill beside a text selection: click it, or press Return, to ask about the selection.
struct AskButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text("Ask")
                Image(systemName: "return")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.black, in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.return, modifiers: [])
    }
}
