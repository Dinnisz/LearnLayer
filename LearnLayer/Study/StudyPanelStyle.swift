//
//  StudyPanelStyle.swift
//  LearnLayer
//

import SwiftUI

extension View {
    /// The look of a study view. In the notch's floating panel: a fixed dark card. Inside the LearnLayer window
    /// (`embedded`): fills the pane and takes the window's own background and colours, and Esc is left to the window.
    @ViewBuilder
    func studyPanel(embedded: Bool, alignment: Alignment = .center, onClose: @escaping () -> Void) -> some View {
        if embedded {
            self
                .padding(.horizontal, 36)
                .padding(.top, 44)
                .padding(.bottom, 24)
                .frame(maxWidth: 680, maxHeight: .infinity, alignment: alignment)
                .frame(maxWidth: .infinity)
        } else {
            self
                .padding(.horizontal, 36)
                .padding(.top, 34)
                .padding(.bottom, 24)
                .frame(width: 620, height: 540, alignment: alignment)
                .background(.ultraThinMaterial)
                .foregroundStyle(.white)
                .background(Button("", action: onClose).keyboardShortcut(.cancelAction).opacity(0))
        }
    }
}
