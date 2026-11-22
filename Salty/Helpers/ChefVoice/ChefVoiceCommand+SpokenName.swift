//
//  ChefVoiceCommand+SpokenName.swift
//  Salty
//
//  How Chef View names a voice command back to the cook ("Heard “Next”"). App-side because the core
//  keeps no user-facing text.
//

import SaltyCore

extension ChefVoiceCommand {
    var spokenName: String {
        switch self {
        case .next: "Next"
        case .previous: "Back"
        case .goToStep(let number): "Step \(number)"
        case .readStep: "Read Step"
        case .stopListening: "Stop Listening"
        }
    }
}
