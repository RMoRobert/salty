//
//  ChefVoiceCommandsToggle.swift
//  Salty
//
//  The Voice Commands switch in Chef View's header. A toggle rather than a button, so assistive
//  technologies report it as on or off; the symbol changes with the state as well as the tint, so
//  the state never rests on color alone. Named "Voice Commands", never "Voice Control", which is the
//  system accessibility feature.
//

import SwiftUI

struct ChefVoiceCommandsToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Label("Voice Commands", systemImage: isOn ? "mic.fill" : "mic.slash")
                .labelStyle(.iconOnly)
                // Matches the header's other icon buttons (see `chefHeaderIcon` in ChefViewHeaderBar).
                .frame(width: 26, height: 26)
        }
        .toggleStyle(.button)
        .buttonStyle(.bordered)
        #if os(macOS)
        .help(isOn ? "Turn Off Voice Commands" : "Turn On Voice Commands")
        #endif
    }
}
