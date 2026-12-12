//
//  ChefStepNavigator.swift
//  Salty
//
//  The step rules of Chef View as a pure value: which step is current, what Next and Previous do to
//  a session, and when a recipe is finished. Chef View's buttons, its voice commands, and the Live
//  Activity all go through this one type, so "next" can't mean something different depending on
//  where it was said or tapped (see the Chef Live Activity section of FEATURE_PLANS.md).
//
//  Takes a session and returns a new one rather than holding state: who stores the session (the
//  in-memory ChefViewSessionStore) is not this type's business.
//

import Foundation
import SaltyCore

struct ChefStepNavigator: Equatable, Sendable {
    /// Direction rows as Chef View shows them, headings included.
    let steps: [DirectionStep]
    /// Just the numbered steps — headings orient the cook but are never "current" and can't be
    /// stepped onto.
    let cookableSteps: [DirectionStep]

    init(steps: [DirectionStep]) {
        self.steps = steps
        self.cookableSteps = steps.filter { !$0.isHeading }
    }

    init(directions: [Direction]) {
        self.init(steps: DirectionStep.steps(from: directions))
    }

    // MARK: - Reading a session

    /// The step in focus. Falls back to the first cookable step so Chef View always opens on
    /// something, without having to write that choice into the session up front.
    func currentStep(in session: ChefSessionState) -> DirectionStep? {
        if let id = session.currentStepId, let match = cookableSteps.first(where: { $0.id == id }) {
            return match
        }
        return cookableSteps.first
    }

    /// The section heading the current step falls under, if the recipe uses them.
    func sectionHeading(in session: ChefSessionState) -> String? {
        guard let current = currentStep(in: session) else { return nil }
        return steps.last(where: { $0.isHeading && $0.id < current.id })?.text
    }

    /// The step Next moves onto: the numbered step after the current one, or nil on the last step.
    func nextStep(in session: ChefSessionState) -> DirectionStep? {
        guard let current = currentStep(in: session),
              let position = cookableSteps.firstIndex(where: { $0.id == current.id }),
              cookableSteps.indices.contains(position + 1) else { return nil }
        return cookableSteps[position + 1]
    }

    /// "Step 3 of 9" — nil when the recipe has no directions to count.
    func progressLabel(in session: ChefSessionState) -> String? {
        guard let number = currentStep(in: session)?.number, !cookableSteps.isEmpty else { return nil }
        return "Step \(number) of \(cookableSteps.count)"
    }

    func canGoToPreviousStep(in session: ChefSessionState) -> Bool {
        guard let current = currentStep(in: session) else { return false }
        return cookableSteps.first?.id != current.id
    }

    /// True while there's another step to move onto. False on the last step — where "Next" still
    /// works, completing that step and finishing the recipe.
    func canGoToNextStep(in session: ChefSessionState) -> Bool {
        guard let current = currentStep(in: session) else { return false }
        return cookableSteps.last?.id != current.id
    }

    /// True while "Next" still has something to do: a step to move onto, or a current step that
    /// hasn't been checked off yet. Only false once the last step is done.
    func canAdvance(in session: ChefSessionState) -> Bool {
        guard let current = currentStep(in: session) else { return false }
        return canGoToNextStep(in: session) || !session.completedStepIds.contains(current.id)
    }

    /// Every numbered step checked off.
    func isFinished(_ session: ChefSessionState) -> Bool {
        guard !cookableSteps.isEmpty else { return false }
        let completed = session.completedStepIds
        return cookableSteps.allSatisfy { completed.contains($0.id) }
    }

    func completedStepCount(in session: ChefSessionState) -> Int {
        let completed = session.completedStepIds
        return cookableSteps.count(where: { completed.contains($0.id) })
    }

    // MARK: - Moving

    /// Next: completes the current step and moves on. On the last step it completes without moving,
    /// which is what makes the recipe finished. Returns the session unchanged when there are no steps.
    func advancing(_ session: ChefSessionState) -> ChefSessionState {
        guard let current = currentStep(in: session),
              let position = cookableSteps.firstIndex(where: { $0.id == current.id }) else { return session }
        var result = session
        result.completedStepIds.insert(current.id)
        if cookableSteps.indices.contains(position + 1) {
            result.currentStepId = cookableSteps[position + 1].id
        }
        return result
    }

    /// A Live Activity button press: Next or Previous, or the session unchanged when that way has
    /// nothing to do (Next once every step is done, Previous on the first step) -- the same guards
    /// Chef View's buttons and voice commands apply.
    func moving(_ direction: ChefStepDirection, from session: ChefSessionState) -> ChefSessionState {
        switch direction {
        case .next:
            canAdvance(in: session) ? advancing(session) : session
        case .previous:
            canGoToPreviousStep(in: session) ? goingBack(session) : session
        }
    }

    /// Previous: steps back and un-completes the step landed on — going back means redoing it, and
    /// without this, stepping back and forth would leave everything marked done. Returns the session
    /// unchanged on the first step.
    func goingBack(_ session: ChefSessionState) -> ChefSessionState {
        guard let current = currentStep(in: session),
              let position = cookableSteps.firstIndex(where: { $0.id == current.id }),
              position > 0 else { return session }
        let previous = cookableSteps[position - 1]
        var result = session
        result.currentStepId = previous.id
        result.completedStepIds.remove(previous.id)
        result.completedStepIds.remove(current.id)
        return result
    }
}
