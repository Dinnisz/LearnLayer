//
//  ContentView.swift
//  LearnLayer
//

import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var reader = ReaderModel()
    @State private var escapeMonitor: Any?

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
                        onClosed: reader.finishClosingQuestion
                    )
                    .id(question.id)
                }
            }
            .frame(minWidth: 480, minHeight: 360)
            .navigationTitle(reader.title)
            .focusedSceneValue(\.reader, reader)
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
                installEscapeMonitor()
                NotchPillController.shared.island.reader = reader
            }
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
            .onDisappear(perform: removeEscapeMonitor)
            #if DEBUG
            .task { await SelfTest.runIfRequested(reader: reader) }
            #endif
    }

    /// `Esc` closes whatever explanation is open in this window.
    private func installEscapeMonitor() {
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [reader] event in
            guard event.keyCode == 53, event.window === reader.pdfView?.window else { return event }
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
