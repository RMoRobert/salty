//
//  ChefVoiceCommand.swift
//  SaltyCore
//
//  What a spoken Chef View command asks for. Produced by `ChefVoiceCommandParser` from a transcript;
//  carried out by the app's Chef View model through the same methods its buttons call.
//
//  Deliberately small: these are the commands that are safe to act on from a misheard word. Nothing
//  here destroys progress ("start over" is not a voice command).
//

public enum ChefVoiceCommand: Hashable, Sendable {
    /// Complete the current step and move on, exactly as the Next button does.
    case next
    /// Step back, exactly as the Previous button does.
    case previous
    /// Make step `n` (1-based, counting only numbered steps) current, as tapping it does.
    case goToStep(Int)
    /// Read the current step aloud.
    case readStep
    /// Turn voice commands off.
    case stopListening
}
