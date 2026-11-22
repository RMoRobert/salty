//
//  ChefVoiceListenerError.swift
//  Salty
//
//  Why Chef View voice commands could not start. Each message is shown in Chef View's voice status
//  bar, so it says what to do where there is something to do.
//

import Foundation

enum ChefVoiceListenerError: LocalizedError {
    case speechModelUnavailable
    case noCompatibleAudioFormat
    case noMicrophone

    var errorDescription: String? {
        switch self {
        case .speechModelUnavailable:
            "Voice commands need English speech recognition, which isn’t available on this device."
        case .noCompatibleAudioFormat:
            "Voice commands couldn’t start: the speech recognizer rejected the audio format."
        case .noMicrophone:
            "No microphone is available."
        }
    }
}
