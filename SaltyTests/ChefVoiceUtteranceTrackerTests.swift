//
//  ChefVoiceUtteranceTrackerTests.swift
//  SaltyTests
//
//  When a transcription result acts. The sequences replay the shapes of the first iPad log
//  (FEATURE_PLANS.md, "Phase 0 results"): early results word by word, then one final result.
//

import Testing
import SaltyCore

struct ChefVoiceUtteranceTrackerTests {

    /// "Next" then "Next step": nothing acts on the first word; Next acts once the pause passes,
    /// and the final result doesn't act again.
    @Test func earlyResultActsOnlyAfterThePause() {
        var tracker = ChefVoiceUtteranceTracker()

        let first = tracker.receive(text: "Next", start: 0, end: 0.4, isFinal: false)
        #expect(first.fire == nil)
        #expect(first.waitsForPause)

        let second = tracker.receive(text: "Next step", start: 0, end: 0.7, isFinal: false)
        #expect(second.fire == nil)
        #expect(second.waitsForPause)

        #expect(tracker.pauseElapsed().fire == ChefVoiceCommandMatch(command: .next, count: 1))

        let final = tracker.receive(text: "Next step.", start: 0, end: 0.7, isFinal: true)
        #expect(final.fire == nil)
        #expect(final.note == nil)
    }

    /// The case the pause exists for: the sentence keeps going, so nothing ever acts.
    @Test func aSentenceThatStartsWithACommandWordNeverActs() {
        var tracker = ChefVoiceUtteranceTracker()

        #expect(tracker.receive(text: "Next", start: 0, end: 0.4, isFinal: false).waitsForPause)
        let continued = tracker.receive(text: "Next we add", start: 0, end: 0.9, isFinal: false)
        #expect(!continued.waitsForPause)
        #expect(tracker.pauseElapsed().fire == nil)
        #expect(tracker.receive(text: "Next we add the garlic.", start: 0, end: 1.6, isFinal: true).fire == nil)
    }

    /// A final result that arrives before the pause has passed acts at once, and only once.
    @Test func aFinalResultActsWithoutWaiting() {
        var tracker = ChefVoiceUtteranceTracker()

        _ = tracker.receive(text: "Back", start: 0, end: 0.3, isFinal: false)
        let final = tracker.receive(text: "Back.", start: 0, end: 0.3, isFinal: true)

        #expect(final.fire == ChefVoiceCommandMatch(command: .previous, count: 1))
        #expect(tracker.pauseElapsed().fire == nil)
    }

    /// "Previous step, previous step" in one breath: Back once after the first pause, once more
    /// when the repeat is heard.
    @Test func aRepeatInTheSameUtteranceActsAgain() {
        var tracker = ChefVoiceUtteranceTracker()

        _ = tracker.receive(text: "Previous step", start: 0, end: 0.6, isFinal: false)
        #expect(tracker.pauseElapsed().fire == ChefVoiceCommandMatch(command: .previous, count: 1))

        _ = tracker.receive(text: "Previous step pre", start: 0, end: 1.2, isFinal: false)
        _ = tracker.receive(text: "Previous step previous step", start: 0, end: 1.6, isFinal: false)
        #expect(tracker.pauseElapsed().fire == ChefVoiceCommandMatch(command: .previous, count: 1))

        #expect(tracker.receive(text: "Previous step, previous step.", start: 0, end: 1.6, isFinal: true).fire == nil)
    }

    /// Both repeats heard before the first pause passes: they act together.
    @Test func repeatsHeardTogetherActTogether() {
        var tracker = ChefVoiceUtteranceTracker()
        _ = tracker.receive(text: "Next next", start: 0, end: 0.8, isFinal: false)
        #expect(tracker.pauseElapsed().fire == ChefVoiceCommandMatch(command: .next, count: 2))
    }

    /// A new utterance (starting after the last one ended) acts afresh, even with the same words.
    @Test func theSameCommandInANewUtteranceActsAgain() {
        var tracker = ChefVoiceUtteranceTracker()

        _ = tracker.receive(text: "Next", start: 0, end: 0.4, isFinal: false)
        #expect(tracker.pauseElapsed().fire != nil)
        _ = tracker.receive(text: "Next.", start: 0, end: 0.4, isFinal: true)

        _ = tracker.receive(text: "Next", start: 2.0, end: 2.4, isFinal: false)
        #expect(tracker.pauseElapsed().fire == ChefVoiceCommandMatch(command: .next, count: 1))
    }

    /// A revision to a different command is logged, never acted on or undone.
    @Test func aRevisionToADifferentCommandIsIgnored() {
        var tracker = ChefVoiceUtteranceTracker()

        _ = tracker.receive(text: "Next", start: 0, end: 0.4, isFinal: false)
        _ = tracker.pauseElapsed()
        let revised = tracker.receive(text: "Step three", start: 0, end: 0.8, isFinal: true)

        #expect(revised.fire == nil)
        #expect(revised.note != nil)
    }

    /// Waiting for final results: early results never act or wait.
    @Test func waitingForFinalResultsIgnoresEarlyOnes() {
        var tracker = ChefVoiceUtteranceTracker(actsOnEarlyResults: false)

        let early = tracker.receive(text: "Next", start: 0, end: 0.4, isFinal: false)
        #expect(early.fire == nil)
        #expect(!early.waitsForPause)

        let final = tracker.receive(text: "Next.", start: 0, end: 0.4, isFinal: true)
        #expect(final.fire == ChefVoiceCommandMatch(command: .next, count: 1))
    }
}
