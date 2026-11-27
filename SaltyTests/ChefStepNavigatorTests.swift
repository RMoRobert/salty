//
//  ChefStepNavigatorTests.swift
//  SaltyTests
//
//  The shared step rules Chef View, its voice commands, and the Live Activity all use. ChefViewModel's
//  own tests cover the same rules through the view model; these pin the pure type, which is what the
//  Live Activity's buttons will call with no view model around.
//

import Testing
import Foundation
@testable import Salty
import SaltyCore

struct ChefStepNavigatorTests {

    /// heading, 1, 2, heading, 3, 4 — the same shape as ChefViewModelTests' fixture.
    private let navigator = ChefStepNavigator(directions: [
        Direction(id: "d0", isHeading: true, text: "For the Dough"),
        Direction(id: "d1", text: "Mix the flour and water."),
        Direction(id: "d2", text: "Knead for ten minutes."),
        Direction(id: "d3", isHeading: true, text: "To Bake"),
        Direction(id: "d4", text: "Shape the loaf."),
        Direction(id: "d5", text: "Bake for forty minutes."),
    ])

    @Test func pristineSessionFallsBackToTheFirstCookableStep() {
        let session = ChefSessionState()
        #expect(navigator.currentStep(in: session)?.id == 1)
        #expect(navigator.progressLabel(in: session) == "Step 1 of 4")
        #expect(navigator.sectionHeading(in: session) == "For the Dough")
        #expect(!navigator.canGoToPreviousStep(in: session))
        #expect(navigator.canAdvance(in: session))
    }

    @Test func aStaleCurrentStepIdFallsBackToo() {
        // An id that's a heading (or out of range) is never current.
        var session = ChefSessionState()
        session.currentStepId = 3
        #expect(navigator.currentStep(in: session)?.id == 1)
        session.currentStepId = 99
        #expect(navigator.currentStep(in: session)?.id == 1)
    }

    @Test func advancingCompletesAndSkipsAnInteriorHeading() {
        var session = ChefSessionState()
        session.currentStepId = 2

        let next = navigator.advancing(session)

        #expect(next.currentStepId == 4)
        #expect(next.completedStepIds == [2])
        #expect(navigator.sectionHeading(in: next) == "To Bake")
        #expect(navigator.progressLabel(in: next) == "Step 3 of 4")
    }

    @Test func advancingOnTheLastStepFinishesWithoutMoving() {
        var session = ChefSessionState()
        session.currentStepId = 5
        session.completedStepIds = [1, 2, 4]

        let finished = navigator.advancing(session)

        #expect(finished.currentStepId == 5)
        #expect(navigator.isFinished(finished))
        #expect(!navigator.canAdvance(in: finished))
        #expect(navigator.completedStepCount(in: finished) == 4)
        // Previous still works from the finished state.
        #expect(navigator.canGoToPreviousStep(in: finished))
    }

    @Test func goingBackUncompletesBothSteps() {
        var session = ChefSessionState()
        session.currentStepId = 4
        session.completedStepIds = [1, 2, 4]

        let back = navigator.goingBack(session)

        #expect(back.currentStepId == 2)
        #expect(back.completedStepIds == [1])
    }

    @Test func goingBackOnTheFirstStepChangesNothing() {
        let session = ChefSessionState()
        #expect(navigator.goingBack(session) == session)
    }

    @Test func movesLeaveIngredientChecksAndTheStampAlone() {
        var session = ChefSessionState()
        session.checkedIngredientIds = [0, 2]
        let stamp = Date(timeIntervalSince1970: 1_000)
        session.recipeLastModifiedDate = stamp

        let next = navigator.advancing(session)
        let back = navigator.goingBack(next)

        #expect(next.checkedIngredientIds == [0, 2])
        #expect(back.checkedIngredientIds == [0, 2])
        #expect(back.recipeLastModifiedDate == stamp)
    }

    // MARK: - Live Activity buttons

    @Test func nextButtonAdvances() {
        let moved = navigator.moving(.next, from: ChefSessionState())
        #expect(moved.currentStepId == 2)
        #expect(moved.completedStepIds == [1])
    }

    @Test func nextButtonDoesNothingOnceFinished() {
        var finished = ChefSessionState()
        finished.currentStepId = 5
        finished.completedStepIds = [1, 2, 4, 5]
        #expect(navigator.moving(.next, from: finished) == finished)
    }

    @Test func previousButtonGoesBackAndDoesNothingOnTheFirstStep() {
        var session = ChefSessionState()
        session.currentStepId = 4
        session.completedStepIds = [1, 2]
        #expect(navigator.moving(.previous, from: session).currentStepId == 2)

        let first = ChefSessionState()
        #expect(navigator.moving(.previous, from: first) == first)
    }

    @Test func aRecipeWithNoStepsHasNothingToDo() {
        let empty = ChefStepNavigator(steps: [])
        let session = ChefSessionState()
        #expect(empty.currentStep(in: session) == nil)
        #expect(empty.progressLabel(in: session) == nil)
        #expect(!empty.canAdvance(in: session))
        #expect(!empty.isFinished(session))
        #expect(empty.advancing(session) == session)
    }
}
