//
//  ChefVoiceCommandParserTests.swift
//  SaltyTests
//
//  The phrase list for Chef View voice commands, and the whole-utterance rule that keeps ordinary
//  kitchen talk from driving the recipe.
//

import Testing
import SaltyCore

struct ChefVoiceCommandParserTests {

    @Test(arguments: [
        "next", "Next.", "NEXT!", "next step", "Next one", "go on", "go to the next step",
        "Salty, next", "Hey Salty, next step.", "OK Salty next", "next step in Salty",
        "Um, next.", "Okay, next please", "next, Salty",
    ])
    func next(_ transcript: String) {
        #expect(ChefVoiceCommandParser.command(in: transcript) == .next)
    }

    @Test(arguments: [
        "back", "Go back.", "previous", "Previous step", "step back", "go back a step",
        "Salty, go back", "previous step in Salty",
    ])
    func previous(_ transcript: String) {
        #expect(ChefVoiceCommandParser.command(in: transcript) == .previous)
    }

    @Test(arguments: [
        ("Step 4.", 4), ("step four", 4), ("go to step 12", 12), ("Step number seven", 7),
        ("go to step twenty-one", 21), ("step twenty one", 21), ("Salty, step 3", 3),
        // The transcriber's homophones, accepted only in the number slot.
        ("go to step to", 2), ("step for", 4),
    ])
    func goToStep(_ transcript: String, _ number: Int) {
        #expect(ChefVoiceCommandParser.command(in: transcript) == .goToStep(number))
    }

    @Test(arguments: [
        "read step", "Read the step.", "read it", "speak step", "Repeat.", "repeat that",
        "say that again", "What's the current step?", "what is the current step", "What step am I on?",
        "Salty, read step", "read step in Salty",
        // Found missing on the iPad: any verb with "this" / "the current" / "me".
        "Speak this step.", "read this step", "repeat this step", "say the current step",
        "read me the step", "Read me this step, please.", "speak the current step",
        "what is this step", "read it again",
    ])
    func readStep(_ transcript: String) {
        #expect(ChefVoiceCommandParser.command(in: transcript) == .readStep)
    }

    /// Reading isn't a counted command: saying it twice still reads once.
    @Test func readStepDoesNotRepeat() {
        #expect(ChefVoiceCommandParser.match(in: "repeat repeat") == nil)
    }

    @Test(arguments: ["stop listening", "Salty, stop listening."])
    func stopListening(_ transcript: String) {
        #expect(ChefVoiceCommandParser.command(in: transcript) == .stopListening)
    }

    /// The rule that matters most: a command word inside a longer sentence is conversation.
    @Test(arguments: [
        "next we add the garlic", "I'll do that next", "go back to the store", "what's next",
        "step 4 says to knead it", "stop", "listening", "", "   ", "Salty", "hey Siri",
        "Hey Siri, next step in Salty", "step zero", "step", "step one hundred", "start over",
        // Repeats must be of one command, and only Next and Back repeat.
        "next back", "step 3 step 3", "stop listening stop listening",
        "read the recipe", "what's in step 4", "read this step out loud", "speak this",
        "read the next step",
    ])
    func ignoresAnythingThatIsNotWhollyACommand(_ transcript: String) {
        #expect(ChefVoiceCommandParser.command(in: transcript) == nil)
    }

    // MARK: - Repeats

    @Test(arguments: [
        ("next", ChefVoiceCommand.next, 1), ("next next", .next, 2), ("Next. Next. Next.", .next, 3),
        ("next step next step", .next, 2), ("Salty, next, next", .next, 2),
        ("previous step, previous step", .previous, 2), ("go back go back", .previous, 2),
        ("back back", .previous, 2), ("step 4", .goToStep(4), 1),
    ])
    func countsRepeats(_ transcript: String, _ command: ChefVoiceCommand, _ count: Int) {
        #expect(ChefVoiceCommandParser.match(in: transcript) == ChefVoiceCommandMatch(command: command, count: count))
    }

    @Test func capsTheRepeatCount() {
        let many = Array(repeating: "next", count: 9).joined(separator: " ")
        #expect(ChefVoiceCommandParser.match(in: many)?.count == ChefVoiceCommandParser.maximumRepeatCount)
    }
}
