//
//  ChefActivityContentTests.swift
//  SaltyTests
//
//  What the Chef View Live Activity shows, the text clipping that keeps it inside ActivityKit's
//  budget, and reading progress back out of it after a relaunch.
//

import Testing
import Foundation
@testable import Salty
import SaltyCore

struct ChefActivityContentTests {

    private let navigator = ChefStepNavigator(directions: [
        Direction(id: "d0", isHeading: true, text: "For the Dough"),
        Direction(id: "d1", text: "Mix the flour and water."),
        Direction(id: "d2", text: "Knead for ten minutes."),
        Direction(id: "d3", isHeading: true, text: "To Bake"),
        Direction(id: "d4", text: "Shape the loaf."),
    ])

    // MARK: - Clipping

    @Test func shortTextIsUntouched() {
        #expect(ChefActivityText.clipped("  Knead well.  ", to: 140) == "Knead well.")
    }

    @Test func longTextIsCutOnAWordBoundary() {
        let clipped = ChefActivityText.clipped("Fold the butter into the dough gently", to: 20)
        #expect(clipped == "Fold the butter…")
        #expect(clipped.count <= 20)
    }

    @Test func trailingPunctuationIsDroppedBeforeTheEllipsis() {
        #expect(ChefActivityText.clipped("Preheat the oven, then grease a tin", to: 18) == "Preheat the oven…")
    }

    @Test func aSingleHugeWordIsCutMidWord() {
        let clipped = ChefActivityText.clipped(String(repeating: "a", count: 50), to: 10)
        #expect(clipped == String(repeating: "a", count: 9) + "…")
    }

    @Test func clippedTextNeverExceedsTheLimit() {
        let long = String(repeating: "word ", count: 100)
        #expect(ChefActivityText.clipped(long, to: ChefActivityText.stepLimit).count <= ChefActivityText.stepLimit)
    }

    // MARK: - Content

    @Test func pristineSessionShowsTheFirstStep() {
        let state = ChefActivityContent.state(recipeName: "Loaf", navigator: navigator, session: ChefSessionState())
        #expect(state.recipeName == "Loaf")
        #expect(state.progressLabel == "Step 1 of 3")
        #expect(state.currentStepNumber == 1)
        #expect(state.sectionHeading == "For the Dough")
        #expect(state.stepText == "Mix the flour and water.")
        #expect(state.completedStepCount == 0)
        #expect(state.totalStepCount == 3)
        #expect(!state.isFinished)
        #expect(!state.canGoToPreviousStep)
        #expect(state.canAdvance)
        #expect(state.currentStepId == nil)
    }

    @Test func finishedSessionShowsDone() {
        var session = ChefSessionState()
        session.currentStepId = 4
        session.completedStepIds = [4, 1, 2]
        let state = ChefActivityContent.state(recipeName: "Loaf", navigator: navigator, session: session)
        #expect(state.isFinished)
        #expect(!state.canAdvance)
        #expect(state.canGoToPreviousStep)
        #expect(state.completedStepIds == [1, 2, 4])
    }

    @Test func longStepAndNameAreClipped() {
        let longStep = ChefStepNavigator(directions: [
            Direction(id: "d0", text: String(repeating: "stir and ", count: 40)),
        ])
        let state = ChefActivityContent.state(
            recipeName: String(repeating: "Very Long Name ", count: 20),
            navigator: longStep,
            session: ChefSessionState()
        )
        #expect((state.stepText?.count ?? 0) <= ChefActivityText.stepLimit)
        #expect(state.recipeName.count <= ChefActivityText.headingLimit)
    }

    @Test func contentStaysWellInsideActivityKitsBudget() throws {
        // A worst case: every field at its limit and a big session.
        // "語" is three bytes in UTF-8, so this is the most bytes the character limits allow.
        let longStep = ChefStepNavigator(directions: (0..<80).map {
            Direction(id: "d\($0)", isHeading: $0 % 10 == 0, text: String(repeating: "語 ", count: 500))
        })
        var session = ChefSessionState()
        session.completedStepIds = Set(0..<80)
        session.checkedIngredientIds = Set(0..<80)
        session.currentStepId = 79
        let state = ChefActivityContent.state(
            recipeName: String(repeating: "語", count: 500), navigator: longStep, session: session
        )
        let bytes = try JSONEncoder().encode(state).count
        // ActivityKit's limit is 4KB; keep a margin for its own overhead.
        #expect(bytes < 3_072)
    }

    // MARK: - Widget extras

    @Test func nextStepSkipsHeadingsAndEndsOnTheLastStep() {
        var session = ChefSessionState()
        #expect(ChefActivityContent.nextStepText(navigator: navigator, session: session) == "Knead for ten minutes.")
        session.currentStepId = 2
        #expect(ChefActivityContent.nextStepText(navigator: navigator, session: session) == "Shape the loaf.")
        session.currentStepId = 4
        #expect(ChefActivityContent.nextStepText(navigator: navigator, session: session) == nil)
    }

    @Test func finishedRecipeHasNoNextStep() {
        var session = ChefSessionState()
        session.currentStepId = 1
        session.completedStepIds = [1, 2, 4]
        #expect(ChefActivityContent.nextStepText(navigator: navigator, session: session) == nil)
    }

    @Test func widgetStepTextKeepsMoreThanTheActivity() {
        let longText = String(repeating: "stir gently ", count: 60)
        let longStep = ChefStepNavigator(directions: [Direction(id: "d1", text: longText)])
        let state = ChefActivityContent.state(recipeName: "Loaf", navigator: longStep, session: ChefSessionState())
        let widgetText = ChefActivityContent.widgetStepText(navigator: longStep, session: ChefSessionState())

        #expect((state.stepText?.count ?? 0) <= ChefActivityText.stepLimit)
        #expect((widgetText?.count ?? 0) > ChefActivityText.stepLimit)
        #expect((widgetText?.count ?? 0) <= ChefActivityText.widgetStepLimit)
    }

    // MARK: - Restoring

    @Test func sessionRoundTripsThroughTheContent() {
        var session = ChefSessionState()
        session.currentStepId = 2
        session.completedStepIds = [1]
        session.checkedIngredientIds = [0, 3]
        let stamp = Date(timeIntervalSince1970: 1_700_000_000.123)
        session.recipeLastModifiedDate = stamp

        let state = ChefActivityContent.state(recipeName: "Loaf", navigator: navigator, session: session)
        let restored = ChefActivityContent.session(from: state, recipeLastModifiedDate: stamp)

        #expect(restored == session)
    }

    @Test func sameInstantToleratesSubMillisecondNoise() {
        let date = Date(timeIntervalSince1970: 1_700_000_000.123)
        #expect(ChefActivityContent.isSameInstant(date, date.addingTimeInterval(0.0004)))
        #expect(!ChefActivityContent.isSameInstant(date, date.addingTimeInterval(0.01)))
        #expect(ChefActivityContent.isSameInstant(nil, nil))
        #expect(!ChefActivityContent.isSameInstant(date, nil))
    }
}
