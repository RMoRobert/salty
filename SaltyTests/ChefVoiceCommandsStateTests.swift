//
//  ChefVoiceCommandsStateTests.swift
//  SaltyTests
//
//  Voice Commands start off at every launch, even when an older build left them on in the defaults.
//

import Testing
import Foundation
@testable import Salty

@MainActor
struct ChefVoiceCommandsStateTests {

    @Test func startsOffAndClearsTheOldRememberedSetting() {
        let legacyKey = "chefViewVoiceCommandsEnabled"
        UserDefaults.standard.set(true, forKey: legacyKey)

        let state = ChefVoiceCommandsState()

        #expect(!state.isEnabled)
        #expect(UserDefaults.standard.object(forKey: legacyKey) == nil)
    }
}
