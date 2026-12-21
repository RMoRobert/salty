//
//  ChefViewDisplayStyleButton.swift
//  Salty
//
//  Switches Chef View between all steps and one step at a time. Shows the style it switches *to*.
//

import SwiftUI
import SaltyCore

struct ChefViewDisplayStyleButton: View {
    @Binding var displayStyle: ChefViewDisplayStyle
    /// In the iPhone/iPad header bar (a square bordered icon) rather than the Mac window toolbar.
    var isInHeaderBar = true

    var body: some View {
        Button {
            withAnimation(.smooth) {
                displayStyle = displayStyle.toggled
            }
        } label: {
            Label(displayStyle.toggled.displayName, systemImage: displayStyle.toggled.systemImage)
                .chefControlIcon(isSquare: isInHeaderBar)
        }
        #if os(macOS)
        .help("Show \(displayStyle.toggled.displayName)")
        #endif
    }
}
