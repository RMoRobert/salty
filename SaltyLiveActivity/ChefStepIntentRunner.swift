//
//  ChefStepIntentRunner.swift
//  SaltyLiveActivity
//
//  The extension's half of the Live Activity buttons: nothing. A LiveActivityIntent runs in the app's
//  process, so the system never calls `perform()` here; this exists only so the shared intents
//  (ChefStepIntents) compile in this target. The app's version does the work.
//

enum ChefStepIntentRunner {
    @MainActor
    static func step(_ direction: ChefStepDirection, recipeId: String) async {}
}
