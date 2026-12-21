//
//  ChefViewToolbar.swift
//  Salty
//
//  Chef View's presentation controls in the Mac window's unified toolbar, beside the recipe name in
//  the title bar. iPhone and iPad have no window toolbar, so there the same controls sit in Chef
//  View's own header bar (ChefViewHeaderBar). Previous and Next stay in the controls bar under the
//  steps, so they're still on screen when full screen hides the toolbar.
//

#if os(macOS)

import SwiftUI
import SaltyCore

struct ChefViewToolbar: ToolbarContent {
    let viewModel: ChefViewModel
    @Binding var displayStyle: ChefViewDisplayStyle
    @Binding var textSizeLevel: Int
    @Binding var isVoiceCommandsEnabled: Bool
    /// True on hardware that can listen, for a recipe with steps (see ChefVoiceSupport).
    let showsVoiceCommandsButton: Bool

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if showsVoiceCommandsButton {
                ChefVoiceCommandsToggle(isOn: $isVoiceCommandsEnabled, isInHeaderBar: false)
            }
            ChefViewTextSizeButton(textSizeLevel: $textSizeLevel, isInHeaderBar: false)
            ChefViewDisplayStyleButton(displayStyle: $displayStyle, isInHeaderBar: false)
            ChefViewMoreMenu(
                viewModel: viewModel,
                displayStyle: $displayStyle,
                showsVoiceDiagnosticsItem: showsVoiceCommandsButton,
                isInHeaderBar: false
            )
        }
    }
}

#endif
