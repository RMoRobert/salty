//
//  ChefWidgetSnapshotTests.swift
//  SaltyTests
//
//  The Now Cooking widget's snapshot: the recent-recipe list, and when the cooking step stops showing.
//

import Testing
import Foundation
@testable import Salty

struct ChefWidgetSnapshotTests {

    private func recipe(_ id: String, name: String? = nil) -> ChefWidgetSnapshot.RecentRecipe {
        .init(id: id, name: name ?? "Recipe \(id)", openLink: URL(string: "salty://recipe/\(id)?chef=1")!)
    }

    private func cooking(freshUntil: Date) -> ChefWidgetSnapshot.Cooking {
        .init(
            recipeId: "a",
            openLink: URL(string: "salty://recipe/a?chef=1")!,
            state: .init(
                recipeName: "Soup", progressLabel: "Step 1 of 2", currentStepNumber: 1, sectionHeading: nil,
                stepText: "Chop.", completedStepCount: 0, totalStepCount: 2, isFinished: false,
                canGoToPreviousStep: false, canAdvance: true, currentStepId: 0, completedStepIds: [],
                checkedIngredientIds: []
            ),
            freshUntil: freshUntil
        )
    }

    // MARK: - Recent recipes

    @Test func newestRecipeComesFirst() {
        let snapshot = ChefWidgetSnapshot().recording(recipe("a")).recording(recipe("b"))
        #expect(snapshot.recentRecipes.map(\.id) == ["b", "a"])
    }

    @Test func reopeningMovesARecipeUpAndTakesItsNewName() {
        let snapshot = ChefWidgetSnapshot()
            .recording(recipe("a"))
            .recording(recipe("b"))
            .recording(recipe("a", name: "Renamed"))
        #expect(snapshot.recentRecipes.map(\.id) == ["a", "b"])
        #expect(snapshot.recentRecipes.first?.name == "Renamed")
    }

    @Test func theOldestDropsOffPastTheLimit() {
        let ids = (0...ChefWidgetSnapshot.recentLimit).map { "r\($0)" }
        var snapshot = ChefWidgetSnapshot()
        for id in ids {
            snapshot = snapshot.recording(recipe(id))
        }
        // Newest first, and the very first one recorded is the one that fell off.
        #expect(snapshot.recentRecipes.map(\.id) == Array(ids.dropFirst().reversed()))
        #expect(snapshot.recentRecipes.count == ChefWidgetSnapshot.recentLimit)
    }

    @Test func recordingLeavesTheStepAlone() {
        let step = cooking(freshUntil: .now.addingTimeInterval(60))
        let snapshot = ChefWidgetSnapshot(cooking: step).recording(recipe("b"))
        #expect(snapshot.cooking == step)
    }

    // MARK: - Staleness

    @Test func theStepShowsUntilItGoesStale() {
        let now = Date.now
        let snapshot = ChefWidgetSnapshot(cooking: cooking(freshUntil: now.addingTimeInterval(60)))
        #expect(snapshot.cooking(at: now) != nil)
        #expect(snapshot.cooking(at: now.addingTimeInterval(60)) == nil)
    }

    @Test func theWidgetRedrawsWhenTheStepGoesStale() {
        let now = Date.now
        let staleDate = now.addingTimeInterval(60)
        #expect(ChefWidgetSnapshot(cooking: cooking(freshUntil: staleDate)).nextRefresh(after: now) == staleDate)
        #expect(ChefWidgetSnapshot(cooking: cooking(freshUntil: now)).nextRefresh(after: now) == nil)
        #expect(ChefWidgetSnapshot().nextRefresh(after: now) == nil)
    }
}
