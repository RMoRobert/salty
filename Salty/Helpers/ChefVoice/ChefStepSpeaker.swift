//
//  ChefStepSpeaker.swift
//  Salty
//
//  Reads a Chef View step aloud, for the "read step" voice command and the speaker button.
//
//  - Defers to VoiceOver: when it's running, the text goes to VoiceOver as an announcement rather
//    than a second voice talking over it.
//  - Honors the user's Spoken Content voice and rate (`prefersAssistiveTechnologySettings`).
//  - On iOS it speaks in its own audio session, so it neither interrupts the voice-command listener's
//    recording session nor depends on how that session is set up.
//  - `isSpeaking` is what the listener watches to ignore its own voice (see ChefVoiceListener).
//
//  Available on every supported OS: reading aloud doesn't need the OS 26 speech recognizer, so the
//  speaker button works on iOS 18 and macOS 15 too.
//

import AVFAudio
import SwiftUI

@Observable
@MainActor
final class ChefStepSpeaker: NSObject {
    /// True from the moment speech is requested until it finishes or is stopped.
    private(set) var isSpeaking = false

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
        #if os(iOS)
        synthesizer.usesApplicationAudioSession = false
        #endif
    }

    /// Speaks `text`, replacing anything already being read.
    func speak(_ text: String, voiceOverIsRunning: Bool) {
        stop()
        if voiceOverIsRunning {
            AccessibilityNotification.Announcement(text).post()
            return
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.prefersAssistiveTechnologySettings = true
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    func stop() {
        guard synthesizer.isSpeaking || isSpeaking else { return }
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
    }

    /// The synthesizer may queue more than one utterance between a stop and a new start; only an
    /// empty queue means it's really done.
    private func synthesizerWentQuiet() {
        if !synthesizer.isSpeaking { isSpeaking = false }
    }
}

extension ChefStepSpeaker: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.synthesizerWentQuiet() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.synthesizerWentQuiet() }
    }
}
