//
//  ChefStepIntentRunner.swift
//  Salty
//
//  The app's half of the Live Activity buttons (see ChefStepIntents): moves the step for real.
//  SaltyLiveActivity has a same-named no-op, so the shared intents compile there too.
//

#if os(iOS)
enum ChefStepIntentRunner {
    @MainActor
    static func step(_ direction: ChefStepDirection, recipeId: String) async {
        await ChefLiveActivityCoordinator.shared.step(direction, recipeId: recipeId)
    }
}
#endif
