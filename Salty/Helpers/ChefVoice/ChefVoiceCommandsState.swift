//
//  ChefVoiceCommandsState.swift
//  Salty
//
//  Whether Chef View's Voice Commands are on. Off at every launch: listening keeps the microphone
//  open, so it starts only when the cook turns it on, never because it was on last time. Once on, it
//  stays on for the rest of this launch, so the next recipe opened in Chef View listens too.
//
//  Shared by every Chef View in the process, as the toggle always was: an iPad or Mac with two Chef
//  View windows has one switch.
//

import Foundation

@MainActor
@Observable
final class ChefVoiceCommandsState {
    static let shared = ChefVoiceCommandsState()

    var isEnabled = false

    /// The `@AppStorage` key that kept the toggle across launches before 2026-12-09. Cleared so the
    /// old value doesn't linger in the defaults.
    private static let legacyEnabledStorageKey = "chefViewVoiceCommandsEnabled"

    init() {
        UserDefaults.standard.removeObject(forKey: Self.legacyEnabledStorageKey)
    }
}
