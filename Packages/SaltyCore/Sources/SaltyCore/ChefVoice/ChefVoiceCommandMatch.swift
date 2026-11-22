//
//  ChefVoiceCommandMatch.swift
//  SaltyCore
//
//  A command as one utterance said it: which command, and how many times in a row ("next next" is
//  Next twice). See ChefVoiceCommandParser.
//

public struct ChefVoiceCommandMatch: Hashable, Sendable {
    public let command: ChefVoiceCommand
    /// At least 1. Above 1 only for commands that repeat (Next and Back).
    public let count: Int

    public init(command: ChefVoiceCommand, count: Int) {
        self.command = command
        self.count = count
    }
}
