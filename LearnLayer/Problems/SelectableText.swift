//
//  SelectableText.swift
//  LearnLayer
//

import AppKit
import SwiftUI

/// Plain text of the explanation that the student can select and ask about:
/// a small "Ask" pill at the end of the selection, and "Ask About Selection"
/// in its context menu. Without a `SelectionAskCenter` it is just text.
struct SelectableText: View {
    let text: String
    var fontSize: CGFloat = 15
    var opacity: Double = 0.85
    var source: SelectionSource = .explanation

    @Environment(\.selectionAsk) private var center
    @Environment(\.stageScale) private var stageScale
    @State private var id = UUID()
    @State private var selection: (text: String, end: CGPoint)?

    var body: some View {
        if let center {
            SelectableTextView(
                text: text, fontSize: fontSize * stageScale, opacity: opacity, isOwner: center.owner == id,
                onSelect: { picked in
                    if let picked, SelectionAsk(picked.text, source: source) != nil {
                        selection = picked
                        center.claim(id)
                    } else {
                        selection = nil
                        center.release(id)
                    }
                },
                onAsk: { picked in ask(picked) }
            )
            .overlay(alignment: .topLeading) {
                if let selection, center.owner == id {
                    SelectionAskButton { ask(selection.text) }
                        .offset(x: max(0, selection.end.x - 24), y: selection.end.y + 4)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: center.owner == id && selection != nil)
        } else {
            Text(verbatim: text)
                .stageFont(size: fontSize)
                .foregroundStyle(.white.opacity(opacity))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ask(_ picked: String) {
        guard let ask = SelectionAsk(picked, source: source) else { return }
        selection = nil
        center?.ask(ask)
    }
}

/// A read-only, transparent NSTextView as tall as its text at the offered width.
private struct SelectableTextView: NSViewRepresentable {
    let text: String
    let fontSize: CGFloat
    let opacity: Double
    let isOwner: Bool
    /// The selected text and where it ends (origin top-left), or nil.
    let onSelect: ((text: String, end: CGPoint)?) -> Void
    let onAsk: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> AskingTextView {
        let view = AskingTextView()
        view.isEditable = false
        view.isSelectable = true
        view.drawsBackground = false
        view.isRichText = false
        view.textContainerInset = .zero
        view.textContainer?.lineFragmentPadding = 0
        view.textContainer?.widthTracksTextView = true
        view.isVerticallyResizable = false
        view.isHorizontallyResizable = false
        view.selectedTextAttributes = [.backgroundColor: NSColor.controlAccentColor.withAlphaComponent(0.45)]
        view.delegate = context.coordinator
        let coordinator = context.coordinator
        view.onAsk = { [weak view] in
            guard let view else { return }
            coordinator.parent.onAsk(view.selectedText)
        }
        apply(to: view)
        return view
    }

    func updateNSView(_ view: AskingTextView, context: Context) {
        context.coordinator.parent = self
        if view.string != text || view.font?.pointSize != fontSize { apply(to: view) }
        // Another surface took the selection (or it was asked about): this one lets go of its own.
        if context.coordinator.wasOwner, !isOwner, view.selectedRange().length > 0 {
            view.setSelectedRange(NSRange(location: view.selectedRange().location, length: 0))
        }
        context.coordinator.wasOwner = isOwner
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView view: AskingTextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 10_000
        guard let container = view.textContainer, let layout = view.layoutManager else { return nil }
        container.containerSize = CGSize(width: width, height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        let used = layout.usedRect(for: container)
        return CGSize(width: proposal.width ?? ceil(used.width), height: ceil(used.height))
    }

    private func apply(to view: AskingTextView) {
        view.string = text
        view.font = .systemFont(ofSize: fontSize)
        view.textColor = NSColor.white.withAlphaComponent(opacity)
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SelectableTextView
        var wasOwner = false

        init(_ parent: SelectableTextView) { self.parent = parent }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let view = notification.object as? AskingTextView else { return }
            let range = view.selectedRange()
            var picked: (text: String, end: CGPoint)?
            if range.length > 0, let layout = view.layoutManager, let container = view.textContainer {
                let glyphs = layout.glyphRange(forCharacterRange: NSRange(location: NSMaxRange(range) - 1, length: 1), actualCharacterRange: nil)
                let last = layout.boundingRect(forGlyphRange: glyphs, in: container)
                let origin = view.textContainerOrigin
                picked = (view.selectedText, CGPoint(x: last.maxX + origin.x, y: last.maxY + origin.y))
            }
            // The selection can change while SwiftUI updates the view (new text): report it after.
            let onSelect = parent.onSelect
            DispatchQueue.main.async { onSelect(picked) }
        }
    }
}

/// Adds "Ask About Selection" to the text's context menu.
final class AskingTextView: NSTextView {
    var onAsk: (() -> Void)?

    var selectedText: String {
        (string as NSString).substring(with: selectedRange())
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = super.menu(for: event) ?? NSMenu()
        guard selectedRange().length > 0 else { return menu }
        let item = NSMenuItem(title: String(localized: "Ask About Selection"), action: #selector(askAboutSelection), keyEquivalent: "")
        item.target = self
        menu.insertItem(item, at: 0)
        menu.insertItem(.separator(), at: 1)
        return menu
    }

    @objc private func askAboutSelection() { onAsk?() }
}
