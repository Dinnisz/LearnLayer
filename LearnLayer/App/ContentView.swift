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
            .onAppear(perform: installEscapeMonitor)
            .onDisappear(perform: removeEscapeMonitor)
            #if DEBUG
            .task { await SelfTest.runIfRequested(reader: reader) }
            #endif
    }

    /// `Esc` closes whatever explanation is open in this window.
    private func installEscapeMonitor() {
        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [reader] event in
            guard event.keyCode == 53, event.window === reader.pdfView?.window else { return event }
            if reader.question != nil {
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
