//
//  ChefVoiceCommandsToggle.swift
//  Salty
//
//  The Voice Commands switch in Chef View's header bar (the window toolbar on the Mac). A toggle
//  rather than a button, so assistive technologies report it as on or off; the symbol changes with
//  the state as well as the tint, so the state never rests on color alone. Named "Voice Commands",
//  never "Voice Control", which is the system accessibility feature.
//

import SwiftUI

struct ChefVoiceCommandsToggle: View {
    @Binding var isOn: Bool
    /// In the iPhone/iPad header bar (a square bordered icon) rather than the Mac window toolbar.
    var isInHeaderBar = true

    var body: some View {
        Toggle(isOn: $isOn) {
            Label("Voice Commands", systemImage: isOn ? "mic.fill" : "mic.slash")
                .chefControlIcon(isSquare: isInHeaderBar)
        }
        .toggleStyle(.button)
        #if os(macOS)
        .help(isOn ? "Turn Off Voice Commands" : "Turn On Voice Commands")
        #endif
    }
}
