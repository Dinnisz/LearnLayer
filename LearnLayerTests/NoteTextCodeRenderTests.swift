//
//  NoteTextCodeRenderTests.swift
//  LearnLayerTests
//

import SwiftUI
import Testing
@testable import LearnLayer

/// An opened step note with a code block used to overflow the stack:
/// NoteText built ProseAndCode, whose prose built NoteText again.
@MainActor
@Suite struct NoteTextCodeRenderTests {
    @Test func anOpenedNoteWithCodeRenders() {
        let note = "Percorre-se a lista:\n```python\ndef soma(xs):\n    return sum(xs)\n```\nE devolve-se o total."
        for selected in [false, true] {
            let view = NoteText(note: note, fontSize: 13, selected: selected, expands: true)
                .frame(width: 600)
            #expect(ImageRenderer(content: view).cgImage != nil)
        }
    }
}
