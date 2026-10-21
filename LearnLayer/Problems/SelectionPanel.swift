//
//  SelectionPanel.swift
//  LearnLayer
//

import SwiftUI

/// Plain white text under a selected passage: the choices, then the answer.
struct SelectionPanel: View {
    let session: SelectionSession

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch session.state {
            case .loading where session.mode != nil:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Thinking…").foregroundStyle(.white.opacity(0.6))
                }
            case .needsKey:
                Text("Add your OpenRouter API key in Settings to get explanations.")
                SettingsLink { Text("Open Settings…") }.controlSize(.small)
            case .failed(let message):
                Text("Couldn’t get an explanation.")
                Text(verbatim: message).font(.callout).foregroundStyle(.white.opacity(0.6))
                Button("Try Again") { session.load() }.controlSize(.small)
            default:
                content
            }
        }
        .font(.system(size: 17))
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .shadow(color: .black.opacity(0.5), radius: 6, y: 1)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var content: some View {
        if session.mode == nil {
            ChoiceList(choices: [
                .init(title: "Explain it") { session.choose(.explain) },
                .init(title: "What is it asking?") { session.choose(.asks) },
                .init(title: "Give me a hint") { session.choose(.hint) },
            ])
        } else if let help = session.help {
            switch session.mode {
            case .explain:
                ForEach(Array(help.explanation.enumerated()), id: \.offset) { _, step in
                    ProseAndCode(text: step) { Text(verbatim: $0).fixedSize(horizontal: false, vertical: true) }
                }
            case .asks:
                ProseAndCode(text: help.asks) { Text(verbatim: $0).fixedSize(horizontal: false, vertical: true) }
            case .hint:
                ProseAndCode(text: help.hint) { Text(verbatim: $0).fixedSize(horizontal: false, vertical: true) }
            case nil:
                EmptyView()
            }
            HStack(spacing: 14) {
                if session.mode != .explain { Button("Explain") { session.choose(.explain) } }
                if session.mode != .asks { Button("What it asks") { session.choose(.asks) } }
                if session.mode != .hint { Button("Hint") { session.choose(.hint) } }
                if session.graph != nil { Button(session.showsGraph ? "Hide Graph" : "Graph") { session.toggleGraph() } }
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.white.opacity(0.55))
            .padding(.top, 4)
        }
    }
}
