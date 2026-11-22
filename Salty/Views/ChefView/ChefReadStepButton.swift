//
//  ChefReadStepButton.swift
//  Salty
//
//  The speaker button beside Chef View's step progress: reads the current step aloud, and while it's
//  reading, stops it. The tap equivalent of the "read step" voice command, for anyone who would
//  rather not talk to the app, and the only way to stop a reading until echo cancellation lets "stop"
//  be heard over it.
//

import SwiftUI

struct ChefReadStepButton: View {
    let viewModel: ChefViewModel
    let speaker: ChefStepSpeaker

    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverIsRunning

    var body: some View {
        Button(
            speaker.isSpeaking ? "Stop Reading" : "Read Step Aloud",
            systemImage: speaker.isSpeaking ? "stop.fill" : "speaker.wave.2"
        ) {
            if speaker.isSpeaking {
                speaker.stop()
            } else if let text = viewModel.readAloudText {
                speaker.speak(text, voiceOverIsRunning: voiceOverIsRunning)
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .disabled(viewModel.readAloudText == nil)
        #if os(macOS)
        .help(speaker.isSpeaking ? "Stop Reading" : "Read Step Aloud")
        #endif
    }
}
