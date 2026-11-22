//
//  ChefVoiceUtteranceTracker.swift
//  SaltyCore
//
//  Decides when a transcription result should act, given that results for one utterance arrive in
//  revisions: early ("volatile") ones as each word is heard, then one final one.
//
//  Two rules, both from the first real-device test (FEATURE_PLANS.md, "Phase 0 results"):
//
//  - Act on an early result only once it has stood unchanged for a short pause. Acting on the very
//    first word fired "next" before the rest of "next we add the garlic" arrived, which defeats the
//    whole-utterance rule. A final result is settled by definition and acts at once.
//  - Act on each command once per utterance, and on a repeat as it is heard. The recognizer hears
//    "previous step, previous step" as one utterance whose revisions read 1, then 2 repeats, so
//    what acts is the increase.
//
//  Times are seconds on the recognizer's audio timeline. The caller owns the clock: when `receive`
//  says to wait, it calls `pauseElapsed()` after the pause unless another result arrives first.
//  Pure value logic, so the timing rules can be tested without a microphone.
//

public struct ChefVoiceUtteranceTracker: Sendable {

    public struct Outcome: Equatable, Sendable {
        /// The command to carry out now, and how many times.
        public var fire: ChefVoiceCommandMatch?
        /// True when the caller should start the pause timer (cancelling any running one).
        public var waitsForPause = false
        /// Something worth logging, such as a final text that revised away a command already acted on.
        public var note: String?

        public init(fire: ChefVoiceCommandMatch? = nil, waitsForPause: Bool = false, note: String? = nil) {
            self.fire = fire
            self.waitsForPause = waitsForPause
            self.note = note
        }
    }

    /// False: wait for final results (slower, never revised). True: act on early results after the
    /// pause.
    public var actsOnEarlyResults: Bool

    /// The end of the utterance being tracked. A result starting before this is a revision of it.
    private var utteranceEnd: Double?
    /// What has already acted in this utterance, and how many times.
    private var acted: ChefVoiceCommandMatch?
    /// An early result's command waiting for the pause.
    private var pending: ChefVoiceCommandMatch?

    public init(actsOnEarlyResults: Bool = true) {
        self.actsOnEarlyResults = actsOnEarlyResults
    }

    /// Takes one result. Always cancels a pending wait: either this result replaces it, or it shows
    /// the speaker kept talking.
    public mutating func receive(text: String, start: Double, end: Double, isFinal: Bool) -> Outcome {
        let isRevision = utteranceEnd.map { start < $0 } ?? false
        if !isRevision { acted = nil }
        utteranceEnd = isRevision ? max(end, utteranceEnd ?? end) : end
        pending = nil

        var outcome = Outcome()
        if let match = ChefVoiceCommandParser.match(in: text) {
            if isFinal {
                (outcome.fire, outcome.note) = increase(to: match)
            } else if actsOnEarlyResults {
                pending = match
                outcome.waitsForPause = true
            }
        } else if isFinal, let acted {
            outcome.note = "acted on “\(acted.command)” from an early result; the final text isn’t a command"
        }

        if isFinal {
            utteranceEnd = nil
            acted = nil
        }
        return outcome
    }

    /// The pause after an early result passed with nothing new heard: its command acts now.
    public mutating func pauseElapsed() -> Outcome {
        guard let match = pending else { return Outcome() }
        pending = nil
        let (fire, note) = increase(to: match)
        return Outcome(fire: fire, note: note)
    }

    /// What acts when this utterance now reads as `match`: the repeats not acted on yet. A revision
    /// to a different command than the one already acted on is ignored rather than undone.
    private mutating func increase(to match: ChefVoiceCommandMatch) -> (ChefVoiceCommandMatch?, String?) {
        guard let acted else {
            self.acted = match
            return (match, nil)
        }
        guard acted.command == match.command else {
            return (nil, "already acted on “\(acted.command)”; ignored the revision to “\(match.command)”")
        }
        guard match.count > acted.count else { return (nil, nil) }
        self.acted = match
        return (ChefVoiceCommandMatch(command: match.command, count: match.count - acted.count), nil)
    }
}
