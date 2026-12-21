//
//  ChefViewTextSizeButton.swift
//  Salty
//
//  Chef View's Text Size control: one compact button; the slider itself lives in the popover, where
//  it has room to be dragged. See ChefViewTextSizePopover.
//

import SwiftUI

struct ChefViewTextSizeButton: View {
    @Binding var textSizeLevel: Int
    /// In the iPhone/iPad header bar (a square bordered icon) rather than the Mac window toolbar.
    var isInHeaderBar = true

    @State private var isPopoverShowing = false

    var body: some View {
        Button {
            isPopoverShowing = true
        } label: {
            Label("Text Size", systemImage: "textformat.size")
                .chefControlIcon(isSquare: isInHeaderBar)
        }
        .accessibilityValue(ChefViewTextSize.accessibilityValue(for: textSizeLevel))
        #if os(macOS)
        .help("Text Size")
        #endif
        .popover(isPresented: $isPopoverShowing) {
            ChefViewTextSizePopover(textSizeLevel: $textSizeLevel)
                // Stay a popover on iPhone rather than adapting into a sheet -- it's a small
                // adjustment made while looking at the text it changes.
                .presentationCompactAdaptation(.popover)
        }
    }
}
