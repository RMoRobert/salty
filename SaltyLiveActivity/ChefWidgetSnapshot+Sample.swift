//
//  ChefWidgetSnapshot+Sample.swift
//  SaltyLiveActivity
//
//  Made-up content for the Now Cooking widget's placeholder and its preview in the widget gallery.
//

import Foundation

extension ChefWidgetSnapshot {
    static let sample = ChefWidgetSnapshot(
        cooking: Cooking(
            recipeId: "sample",
            openLink: URL(string: "salty://recipe/sample?chef=1")!,
            state: .init(
                recipeName: "Weeknight Tomato Soup",
                progressLabel: "Step 2 of 5",
                currentStepNumber: 2,
                sectionHeading: nil,
                stepText: "Add the onion and a pinch of salt, and cook until soft, about 8 minutes.",
                completedStepCount: 1,
                totalStepCount: 5,
                isFinished: false,
                canGoToPreviousStep: true,
                canAdvance: true,
                currentStepId: nil,
                completedStepIds: [],
                checkedIngredientIds: []
            ),
            freshUntil: .distantFuture,
            nextStepText: "Stir in the tomatoes and stock, bring to a simmer, and cook for 20 minutes."
        ),
        recentRecipes: []
    )
}
