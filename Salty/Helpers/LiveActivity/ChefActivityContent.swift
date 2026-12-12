//
//  ChefActivityContent.swift
//  Salty
//
//  Builds what the Chef View Live Activity shows from a recipe's steps and the cooking session, and
//  reads the session back out of it. Pure, so the Live Activity's text and the restore after a
//  relaunch can be tested without ActivityKit.
//

import Foundation

enum ChefActivityContent {
    /// The content for `session`, as the activity should show it now.
    static func state(
        recipeName: String,
        navigator: ChefStepNavigator,
        session: ChefSessionState
    ) -> ChefActivityAttributes.ContentState {
        let step = navigator.currentStep(in: session)
        return ChefActivityAttributes.ContentState(
            recipeName: ChefActivityText.clipped(recipeName, to: ChefActivityText.headingLimit),
            progressLabel: navigator.progressLabel(in: session),
            currentStepNumber: step?.number,
            sectionHeading: navigator.sectionHeading(in: session)
                .map { ChefActivityText.clipped($0, to: ChefActivityText.headingLimit) },
            stepText: step.map { ChefActivityText.clipped($0.text, to: ChefActivityText.stepLimit) },
            completedStepCount: navigator.completedStepCount(in: session),
            totalStepCount: navigator.cookableSteps.count,
            isFinished: navigator.isFinished(session),
            canGoToPreviousStep: navigator.canGoToPreviousStep(in: session),
            canAdvance: navigator.canAdvance(in: session),
            currentStepId: session.currentStepId,
            completedStepIds: session.completedStepIds.sorted(),
            checkedIngredientIds: session.checkedIngredientIds.sorted()
        )
    }

    /// The current step for the Now Cooking widget, clipped to the widget's larger budget. Nil when the
    /// recipe has no steps.
    static func widgetStepText(navigator: ChefStepNavigator, session: ChefSessionState) -> String? {
        navigator.currentStep(in: session).map { ChefActivityText.clipped($0.text, to: ChefActivityText.widgetStepLimit) }
    }

    /// The step after the current one, for the widget's "Up Next" line. Nil on the last step and once
    /// the recipe is finished.
    static func nextStepText(navigator: ChefStepNavigator, session: ChefSessionState) -> String? {
        guard !navigator.isFinished(session), let next = navigator.nextStep(in: session) else { return nil }
        return ChefActivityText.clipped(next.text, to: ChefActivityText.stepLimit)
    }

    /// The cooking session an activity was showing, for rebuilding progress after the app was killed.
    static func session(
        from state: ChefActivityAttributes.ContentState,
        recipeLastModifiedDate: Date
    ) -> ChefSessionState {
        ChefSessionState(
            currentStepId: state.currentStepId,
            completedStepIds: Set(state.completedStepIds),
            checkedIngredientIds: Set(state.checkedIngredientIds),
            recipeLastModifiedDate: recipeLastModifiedDate
        )
    }

    /// Whether two stored dates are the same instant. The database keeps milliseconds, and two decoders
    /// of the same column can disagree below that.
    static func isSameInstant(_ lhs: Date?, _ rhs: Date?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): true
        case let (lhs?, rhs?): abs(lhs.timeIntervalSince(rhs)) < 0.001
        default: false
        }
    }
}
