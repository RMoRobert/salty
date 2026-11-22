//
//  ChefVoiceSupport.swift
//  Salty
//
//  The parts of Chef View voice commands that every OS version can see: whether the feature exists
//  here at all, and the settings keys. Everything else is iOS/macOS 26+ (`SpeechAnalyzer`).
//

import Speech

enum ChefVoiceSupport {
    /// Whether to offer the Voice Commands button: OS 26 or later, on hardware the on-device
    /// transcriber supports.
    static var isAvailable: Bool {
        if #available(iOS 26.0, macOS 26.0, *) {
            SpeechTranscriber.isAvailable
        } else {
            false
        }
    }

    /// The Voice Commands toggle, remembered per device.
    static let enabledStorageKey = "chefViewVoiceCommandsEnabled"

    #if DEBUG
    /// Debug builds only: the phase 0 diagnostics panel (see ChefVoiceDiagnosticsPanel).
    static let diagnosticsStorageKey = "chefViewVoiceDiagnosticsVisible"
    #endif
}
