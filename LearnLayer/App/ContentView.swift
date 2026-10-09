//
//  ContentView.swift
//  LearnLayer
//

import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @State private var reader = ReaderModel()

    var body: some View {
        PDFReaderView(model: reader)
            .overlay {
                if !reader.hasDocument {
                    ContentUnavailableView("Open a PDF to get started", systemImage: "doc")
                        .allowsHitTesting(false)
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
    }
}

#Preview {
    ContentView()
}
